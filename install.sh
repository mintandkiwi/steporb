#!/usr/bin/env bash
# StepOrb macOS (Apple Silicon arm64) Auditable Installer & MCP Configurator
# Repo:    https://github.com/mintandkiwi/steporb
# Website: https://yancylabs.com/en/steporb/
#
# Safety & design guarantees:
#   - No sudo required.
#   - Never pipes remote URLs into a shell.
#   - Verifies DMG SHA-256 strictly via `shasum -a 256` before mounting.
#   - Uses macOS built-in tools + JXA (`/usr/bin/osascript -l JavaScript`) so
#     clean Macs without Xcode Command Line Tools will not trigger CLT popups.
#   - Atomic staging & backup-swap into /Applications/StepOrb.app with rollback.

set -euo pipefail

MANIFEST_URL="https://github.com/mintandkiwi/steporb/releases/latest/download/latest.json"
REDIRECT_DMG_URL="https://yancylabs.com/dl/steporb?src=agent"
APP_DIR="/Applications"
CLIENT="none"
LOCAL_DMG=""
EXPECTED_SHA256=""
DIRECT_DOWNLOAD=0
INSTALL_CLI=1
SKIP_VERIFY=0
DRY_RUN=0

WORK_DIR=""
MOUNT_DIR=""
STAGE_APP=""
BACKUP_APP=""

log()  { printf '[steporb-install] %s\n' "$*"; }
warn() { printf '[steporb-install] WARN: %s\n' "$*" >&2; }
die()  { printf '[steporb-install] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
StepOrb Installer for macOS (Apple Silicon arm64, macOS 13.0+)

USAGE:
  ./install.sh [OPTIONS]

OPTIONS:
  --client <name>        Configure MCP server for: claude | antigravity | cursor | codex | none
                         (default: none)
  --local-dmg <path>     Install from a local .dmg file instead of downloading
  --sha256 <hex>         Expected SHA-256 checksum (optional; auto-read from latest.json
                         or <local-dmg>.sha256 when available)
  --app-dir <dir>        Target Applications directory (default: /Applications)
  --manifest-url <url>   Override latest.json URL
  --direct               Download DMG directly from latest.json download_url
                         (skip https://yancylabs.com/dl/steporb?src=agent redirect)
  --no-cli               Do not create ~/.local/bin/steporb wrapper
  --skip-verify          Skip post-install --bench-cold-start and MCP tools/list check
  --dry-run              Print planned actions and check host prerequisites without changes
  -h, --help             Show this help message

EXAMPLES:
  ./install.sh --client claude
  ./install.sh --client antigravity
  ./install.sh --dry-run --client cursor
  ./install.sh --local-dmg ./StepOrb-0.1.0-arm64.dmg --client codex
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --client)
        [[ $# -ge 2 ]] || die "--client requires a value"
        CLIENT="$2"
        shift 2
        ;;
      --local-dmg)
        [[ $# -ge 2 ]] || die "--local-dmg requires a path"
        LOCAL_DMG="$2"
        shift 2
        ;;
      --sha256)
        [[ $# -ge 2 ]] || die "--sha256 requires a hex digest"
        EXPECTED_SHA256="$2"
        shift 2
        ;;
      --app-dir)
        [[ $# -ge 2 ]] || die "--app-dir requires a directory path"
        APP_DIR="$2"
        shift 2
        ;;
      --manifest-url)
        [[ $# -ge 2 ]] || die "--manifest-url requires a URL"
        MANIFEST_URL="$2"
        shift 2
        ;;
      --direct)
        DIRECT_DOWNLOAD=1
        shift
        ;;
      --no-cli)
        INSTALL_CLI=0
        shift
        ;;
      --skip-verify)
        SKIP_VERIFY=1
        shift
        ;;
      --dry-run)
        DRY_RUN=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "Unknown option: $1 (run --help for usage)"
        ;;
    esac
  done

  case "$CLIENT" in
    claude|antigravity|cursor|codex|none) ;;
    *) die "Unsupported --client '$CLIENT' (expected: claude|antigravity|cursor|codex|none)" ;;
  esac
}

# Remove only verified installer-owned temp/staging/backup paths via macOS NSFileManager.
safe_remove_path() {
  local target="$1"
  [[ -n "$target" ]] || return 0
  [[ -e "$target" || -L "$target" ]] || return 0
  case "$target" in
    "/"|"$HOME"|"/Applications"|"/tmp"|"/var"|"/Users")
      die "Refusing unsafe removal target: $target"
      ;;
  esac
  STEPORB_RM_TARGET="$target" /usr/bin/osascript -l JavaScript <<'JXA' >/dev/null 2>&1 || true
ObjC.import('Foundation');
var p = ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey('STEPORB_RM_TARGET'));
if (p && p.length > 5) {
  $.NSFileManager.defaultManager.removeItemAtPathError(p, $());
}
JXA
}

cleanup() {
  if [[ -n "$MOUNT_DIR" ]] && mount | grep -Fq " on $MOUNT_DIR "; then
    hdiutil detach "$MOUNT_DIR" -quiet 2>/dev/null || hdiutil detach "$MOUNT_DIR" -force -quiet 2>/dev/null || true
  fi
  if [[ -n "$STAGE_APP" && -e "$STAGE_APP" ]]; then
    safe_remove_path "$STAGE_APP"
  fi
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then
    safe_remove_path "$WORK_DIR"
  fi
}
trap cleanup EXIT

check_host() {
  local os_name arch macos_ver major
  os_name="$(uname -s)"
  arch="$(uname -m)"
  [[ "$os_name" == "Darwin" ]] || die "StepOrb requires macOS (detected: $os_name)"
  [[ "$arch" == "arm64" ]] || die "StepOrb requires Apple Silicon arm64 (detected: $arch)"
  macos_ver="$(sw_vers -productVersion)"
  major="${macos_ver%%.*}"
  if [[ ! "$major" =~ ^[0-9]+$ ]] || (( major < 13 )); then
    die "StepOrb requires macOS 13.0 or newer (detected: $macos_ver)"
  fi
  log "Host OK: macOS $macos_ver ($arch)"
}

compute_sha256() {
  local file_path="$1"
  shasum -a 256 "$file_path" | awk '{print tolower($1)}'
}

verify_sha256() {
  local file_path="$1"
  local expected
  expected="$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || die "Invalid expected SHA-256 digest: '$expected'"
  local actual
  actual="$(compute_sha256 "$file_path")"
  if [[ "$actual" != "$expected" ]]; then
    die "SHA-256 mismatch for $(basename "$file_path")! expected=$expected actual=$actual"
  fi
  log "SHA-256 verified: $actual"
}

parse_manifest_field() {
  local manifest_file="$1"
  local field="$2"
  STEPORB_MANIFEST="$manifest_file" STEPORB_FIELD="$field" /usr/bin/osascript -l JavaScript <<'JXA'
ObjC.import('Foundation');
var env = $.NSProcessInfo.processInfo.environment;
var file = ObjC.unwrap(env.objectForKey('STEPORB_MANIFEST'));
var field = ObjC.unwrap(env.objectForKey('STEPORB_FIELD'));
var raw = $.NSString.stringWithContentsOfFileEncodingError(file, $.NSUTF8StringEncoding, $());
if (!raw || raw.isNil()) { throw new Error('Failed to read manifest: ' + file); }
var data = JSON.parse(ObjC.unwrap(raw));
var val = data[field];
(val === undefined || val === null) ? '' : String(val);
JXA
}

merge_mcp_json() {
  local config_path="$1"
  local bin_path="$2"
  local tmp_path="${config_path}.steporb-tmp.$$"
  mkdir -p "$(dirname "$config_path")"
  STEPORB_CFG="$config_path" STEPORB_TMP="$tmp_path" STEPORB_BIN="$bin_path" /usr/bin/osascript -l JavaScript <<'JXA'
ObjC.import('Foundation');
var env = $.NSProcessInfo.processInfo.environment;
var cfgPath = ObjC.unwrap(env.objectForKey('STEPORB_CFG'));
var tmpPath = ObjC.unwrap(env.objectForKey('STEPORB_TMP'));
var binPath = ObjC.unwrap(env.objectForKey('STEPORB_BIN'));
var fm = $.NSFileManager.defaultManager;
var obj = {};
if (fm.fileExistsAtPath(cfgPath)) {
  var existing = $.NSString.stringWithContentsOfFileEncodingError(cfgPath, $.NSUTF8StringEncoding, $());
  if (existing && !existing.isNil()) {
    var trimmed = ObjC.unwrap(existing).trim();
    if (trimmed.length > 0) {
      obj = JSON.parse(trimmed);
      if (typeof obj !== 'object' || obj === null || Array.isArray(obj)) {
        throw new Error('Existing MCP config is not a JSON object: ' + cfgPath);
      }
    }
  }
}
if (typeof obj.mcpServers !== 'object' || obj.mcpServers === null || Array.isArray(obj.mcpServers)) {
  obj.mcpServers = {};
}
obj.mcpServers.steporb = {
  command: binPath,
  args: ['--mcp-stdio']
};
var out = JSON.stringify(obj, null, 2) + '\n';
var nsOut = $(out);
if (!nsOut.writeToFileAtomicallyEncodingError(tmpPath, true, $.NSUTF8StringEncoding, $())) {
  throw new Error('Failed to write temporary MCP config: ' + tmpPath);
}
'ok';
JXA
  mv "$tmp_path" "$config_path"
}

merge_codex_toml() {
  local toml_path="$1"
  local bin_path="$2"
  local tmp_path="${toml_path}.steporb-tmp.$$"
  mkdir -p "$(dirname "$toml_path")"
  STEPORB_TOML="$toml_path" STEPORB_TMP="$tmp_path" STEPORB_BIN="$bin_path" /usr/bin/osascript -l JavaScript <<'JXA'
ObjC.import('Foundation');
var env = $.NSProcessInfo.processInfo.environment;
var tomlPath = ObjC.unwrap(env.objectForKey('STEPORB_TOML'));
var tmpPath = ObjC.unwrap(env.objectForKey('STEPORB_TMP'));
var binPath = ObjC.unwrap(env.objectForKey('STEPORB_BIN'));
var fm = $.NSFileManager.defaultManager;
var content = '';
if (fm.fileExistsAtPath(tomlPath)) {
  var existing = $.NSString.stringWithContentsOfFileEncodingError(tomlPath, $.NSUTF8StringEncoding, $());
  if (existing && !existing.isNil()) {
    content = ObjC.unwrap(existing);
  }
}
var lines = content.length > 0 ? content.split(/\r?\n/) : [];
var out = [];
var skipping = false;
for (var i = 0; i < lines.length; i++) {
  var trimmed = lines[i].trim();
  if (/^\[mcp_servers\.steporb(\..+)?\]$/.test(trimmed)) {
    skipping = true;
    continue;
  }
  if (skipping && /^\[/.test(trimmed)) {
    skipping = false;
  }
  if (!skipping) {
    out.push(lines[i]);
  }
}
while (out.length > 0 && out[out.length - 1].trim() === '') {
  out.pop();
}
if (out.length > 0) {
  out.push('');
}
out.push('[mcp_servers.steporb]');
out.push('command = ' + JSON.stringify(binPath));
out.push('args = ["--mcp-stdio"]');
var finalText = out.join('\n') + '\n';
var nsOut = $(finalText);
if (!nsOut.writeToFileAtomicallyEncodingError(tmpPath, true, $.NSUTF8StringEncoding, $())) {
  throw new Error('Failed to write Codex config: ' + tmpPath);
}
'ok';
JXA
  mv "$tmp_path" "$toml_path"
}

configure_client() {
  local bin_path="$1"
  case "$CLIENT" in
    none)
      log "Skipping MCP client registration (--client none)."
      ;;
    claude)
      if command -v claude >/dev/null 2>&1; then
        log "Registering StepOrb MCP in Claude Code via CLI (user scope)..."
        claude mcp remove steporb -s user >/dev/null 2>&1 || true
        claude mcp add --transport stdio --scope user steporb -- "$bin_path" --mcp-stdio
      else
        log "Claude CLI not found in PATH; updating ~/.claude.json..."
        merge_mcp_json "$HOME/.claude.json" "$bin_path" >/dev/null
      fi
      log "Claude Code MCP configured."
      ;;
    antigravity)
      log "Updating Antigravity MCP config (~/.gemini/config/mcp_config.json)..."
      merge_mcp_json "$HOME/.gemini/config/mcp_config.json" "$bin_path" >/dev/null
      log "Antigravity MCP configured."
      ;;
    cursor)
      log "Updating Cursor global MCP config (~/.cursor/mcp.json)..."
      merge_mcp_json "$HOME/.cursor/mcp.json" "$bin_path" >/dev/null
      log "Cursor MCP configured."
      ;;
    codex)
      if command -v codex >/dev/null 2>&1; then
        log "Registering StepOrb MCP in Codex CLI..."
        codex mcp remove steporb >/dev/null 2>&1 || true
        codex mcp add steporb -- "$bin_path" --mcp-stdio
      else
        log "Codex CLI not found in PATH; updating ~/.codex/config.toml..."
        merge_codex_toml "$HOME/.codex/config.toml" "$bin_path" >/dev/null
      fi
      log "Codex MCP configured."
      ;;
  esac
}

install_cli_wrapper() {
  local bin_path="$1"
  local wrapper_dir="$HOME/.local/bin"
  local wrapper_path="$wrapper_dir/steporb"
  mkdir -p "$wrapper_dir"
  cat > "$wrapper_path" <<EOF
#!/usr/bin/env bash
exec "$bin_path" "\$@"
EOF
  chmod 0755 "$wrapper_path"
  log "Installed CLI wrapper: $wrapper_path"
}

verify_installation() {
  local bin_path="$1"
  log "Running post-install verification..."

  local bench_out
  bench_out="$("$bin_path" --bench-cold-start)"
  STEPORB_BENCH="$bench_out" /usr/bin/osascript -l JavaScript <<'JXA'
ObjC.import('Foundation');
var raw = ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey('STEPORB_BENCH'));
var data = JSON.parse(raw);
if (data.backend !== 'Metal') {
  throw new Error('Expected Metal backend, got: ' + data.backend);
}
if (data.pro_enabled !== true) {
  throw new Error('Expected pro_enabled=true (Early Pilot / licensed Pro), got: ' + data.pro_enabled);
}
'cold_start_ms=' + Number(data.cold_start_ms).toFixed(1) + ' backend=' + data.backend + ' tier=' + data.tier + ' pro_enabled=' + data.pro_enabled;
JXA

  local mcp_out
  mcp_out="$(printf '%s\n%s\n' \
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"steporb-installer","version":"0.1.0"}}}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' \
    | "$bin_path" --mcp-stdio)"

  STEPORB_MCP="$mcp_out" /usr/bin/osascript -l JavaScript <<'JXA'
ObjC.import('Foundation');
var raw = ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey('STEPORB_MCP'));
var lines = raw.split(/\r?\n/).filter(function (l) { return l.trim().length > 0; });
if (lines.length < 2) { throw new Error('Expected 2 JSON-RPC responses from --mcp-stdio, got ' + lines.length); }
var initRes = JSON.parse(lines[0]);
var listRes = JSON.parse(lines[1]);
if (!initRes.result || !initRes.result.serverInfo || initRes.result.serverInfo.name !== 'steporb-mcp') {
  throw new Error('Unexpected MCP serverInfo: ' + JSON.stringify(initRes));
}
var tools = (listRes.result && listRes.result.tools) ? listRes.result.tools : [];
var expected = [
  'open_model', 'get_assembly_tree', 'get_part_info', 'list_part_features',
  'set_camera', 'set_section', 'set_part_state', 'set_explode', 'set_joint',
  'measure', 'capture_viewport', 'add_review_pin', 'get_review_context'
];
var names = tools.map(function (t) { return t.name; });
if (names.length !== expected.length) {
  throw new Error('Expected ' + expected.length + ' MCP tools, got ' + names.length);
}
for (var i = 0; i < expected.length; i++) {
  if (names.indexOf(expected[i]) === -1) {
    throw new Error('Missing expected MCP tool: ' + expected[i]);
  }
}
'mcp_server=' + initRes.result.serverInfo.name + ' protocol=' + initRes.result.protocolVersion + ' tools=' + names.length;
JXA

  log "Verification passed: Metal cold-start OK, Pro enabled, all 13 MCP tools ready."
}

run_dry_run() {
  local target_app="$APP_DIR/StepOrb.app"
  local target_bin="$target_app/Contents/MacOS/steporb"
  log "DRY-RUN mode: no files will be downloaded or modified."
  if [[ ! -d "$APP_DIR" ]]; then
    warn "Target directory does not exist yet: $APP_DIR"
  elif [[ ! -w "$APP_DIR" ]]; then
    warn "Target directory is not writable by current user: $APP_DIR (consider --app-dir \"\$HOME/Applications\")"
  else
    log "Target directory writable: $APP_DIR"
  fi
  if [[ -n "$LOCAL_DMG" ]]; then
    [[ -f "$LOCAL_DMG" ]] || die "Local DMG not found: $LOCAL_DMG"
    log "[plan 1/6] Use local DMG: $LOCAL_DMG"
    if [[ -n "$EXPECTED_SHA256" ]]; then
      verify_sha256 "$LOCAL_DMG" "$EXPECTED_SHA256"
    elif [[ -f "${LOCAL_DMG}.sha256" ]]; then
      local sidecar_sha
      sidecar_sha="$(awk '{print $1}' "${LOCAL_DMG}.sha256")"
      verify_sha256 "$LOCAL_DMG" "$sidecar_sha"
    else
      log "[plan 1/6] No --sha256 or ${LOCAL_DMG}.sha256 sidecar found (would skip checksum only for local DMG without sidecar)."
    fi
  else
    log "[plan 1/6] Fetch manifest: $MANIFEST_URL"
    if [[ "$DIRECT_DOWNLOAD" -eq 1 ]]; then
      log "[plan 2/6] Download DMG directly from manifest download_url and verify SHA-256 via shasum -a 256"
    else
      log "[plan 2/6] Download DMG via $REDIRECT_DMG_URL (fallback to manifest download_url) and verify SHA-256 via shasum -a 256"
    fi
  fi
  log "[plan 3/6] Mount DMG read-only via hdiutil, stage with ditto, atomically install to $target_app, detach DMG"
  log "[plan 4/6] Clear quarantine attribute: xattr -dr com.apple.quarantine \"$target_app\""
  if [[ "$INSTALL_CLI" -eq 1 ]]; then
    log "[plan 5/6] Write CLI wrapper: $HOME/.local/bin/steporb -> $target_bin"
  else
    log "[plan 5/6] Skip CLI wrapper (--no-cli)"
  fi
  log "[plan 6/6] Configure MCP client '$CLIENT' with command=\"$target_bin\" args=[\"--mcp-stdio\"]"
  if [[ "$SKIP_VERIFY" -eq 0 ]]; then
    log "[plan verify] Run \"$target_bin\" --bench-cold-start and MCP initialize + tools/list (13 tools)"
  fi
  log "Dry-run complete."
}

main() {
  parse_args "$@"
  check_host

  if [[ "$DRY_RUN" -eq 1 ]]; then
    run_dry_run
    exit 0
  fi

  mkdir -p "$APP_DIR"
  [[ -w "$APP_DIR" ]] || die "Cannot write to $APP_DIR without sudo. Re-run with --app-dir \"\$HOME/Applications\" or check permissions."

  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/steporb-install.XXXXXX")"
  local dmg_path=""

  if [[ -n "$LOCAL_DMG" ]]; then
    [[ -f "$LOCAL_DMG" ]] || die "Local DMG not found: $LOCAL_DMG"
    dmg_path="$LOCAL_DMG"
    if [[ -n "$EXPECTED_SHA256" ]]; then
      verify_sha256 "$dmg_path" "$EXPECTED_SHA256"
    elif [[ -f "${LOCAL_DMG}.sha256" ]]; then
      local sidecar_sha
      sidecar_sha="$(awk '{print $1}' "${LOCAL_DMG}.sha256")"
      verify_sha256 "$dmg_path" "$sidecar_sha"
    else
      warn "Installing local DMG without SHA-256 sidecar: $dmg_path"
    fi
  else
    local manifest_file="$WORK_DIR/latest.json"
    log "Fetching release manifest from $MANIFEST_URL..."
    curl -fsSL --retry 2 --connect-timeout 15 "$MANIFEST_URL" -o "$manifest_file"

    local version asset_name download_url manifest_sha pilot_mode
    version="$(parse_manifest_field "$manifest_file" version)"
    asset_name="$(parse_manifest_field "$manifest_file" asset_name)"
    download_url="$(parse_manifest_field "$manifest_file" download_url)"
    manifest_sha="$(parse_manifest_field "$manifest_file" sha256)"
    pilot_mode="$(parse_manifest_field "$manifest_file" pilot_mode)"

    [[ -n "$asset_name" && -n "$download_url" && -n "$manifest_sha" ]] || die "Malformed latest.json manifest"
    local target_sha="${EXPECTED_SHA256:-$manifest_sha}"
    dmg_path="$WORK_DIR/$asset_name"

    if [[ -n "$pilot_mode" ]]; then
      log "Latest release: StepOrb v${version} (${asset_name}, pilot_mode=${pilot_mode})"
    else
      log "Latest release: StepOrb v${version} (${asset_name})"
    fi
    local fetched=0
    if [[ "$DIRECT_DOWNLOAD" -eq 0 ]]; then
      log "Downloading via $REDIRECT_DMG_URL..."
      if curl -fsSL --retry 2 --connect-timeout 15 "$REDIRECT_DMG_URL" -o "$dmg_path"; then
        local got_sha
        got_sha="$(compute_sha256 "$dmg_path")"
        if [[ "$got_sha" == "$(printf '%s' "$target_sha" | tr '[:upper:]' '[:lower:]')" ]]; then
          fetched=1
          log "SHA-256 verified: $got_sha"
        else
          warn "Redirect asset checksum differed from latest.json; falling back to direct GitHub Release URL."
        fi
      else
        warn "Redirect download unavailable; falling back to direct GitHub Release URL."
      fi
    fi

    if [[ "$fetched" -eq 0 ]]; then
      log "Downloading directly from $download_url..."
      curl -fsSL --retry 2 --connect-timeout 15 "$download_url" -o "$dmg_path"
      verify_sha256 "$dmg_path" "$target_sha"
    fi
  fi

  MOUNT_DIR="$WORK_DIR/mnt"
  mkdir -p "$MOUNT_DIR"
  log "Mounting DMG..."
  hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT_DIR" "$dmg_path" >/dev/null
  [[ -d "$MOUNT_DIR/StepOrb.app" ]] || die "Mounted DMG does not contain StepOrb.app"

  local target_app="$APP_DIR/StepOrb.app"
  STAGE_APP="$APP_DIR/.StepOrb.app.staging.$$"
  BACKUP_APP="$APP_DIR/.StepOrb.app.backup.$$"

  log "Staging StepOrb.app into $APP_DIR..."
  ditto "$MOUNT_DIR/StepOrb.app" "$STAGE_APP"
  hdiutil detach "$MOUNT_DIR" -quiet >/dev/null || hdiutil detach "$MOUNT_DIR" -force -quiet >/dev/null || true

  if [[ -d "$target_app" ]]; then
    mv "$target_app" "$BACKUP_APP"
  fi
  if mv "$STAGE_APP" "$target_app"; then
    STAGE_APP=""
    if [[ -d "$BACKUP_APP" ]]; then
      safe_remove_path "$BACKUP_APP"
    fi
  else
    if [[ -d "$BACKUP_APP" && ! -e "$target_app" ]]; then
      mv "$BACKUP_APP" "$target_app"
    fi
    die "Failed to move staged StepOrb.app into $target_app"
  fi

  log "Clearing macOS quarantine flag on $target_app..."
  xattr -dr com.apple.quarantine "$target_app" 2>/dev/null || true

  local bin_path="$target_app/Contents/MacOS/steporb"
  [[ -x "$bin_path" ]] || die "Expected executable not found: $bin_path"

  if [[ "$INSTALL_CLI" -eq 1 ]]; then
    install_cli_wrapper "$bin_path"
  fi

  configure_client "$bin_path"

  if [[ "$SKIP_VERIFY" -eq 0 ]]; then
    verify_installation "$bin_path"
  fi

  log "Done! Launch GUI with: open -a \"$target_app\""
}

main "$@"
