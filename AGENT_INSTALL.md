# StepOrb AI Agent Installation Runbook (`AGENT_INSTALL.md`)

> Deterministic, zero-sudo installation and MCP wiring guide for **Claude Code**, **Antigravity**, **Cursor**, and **Codex CLI** on macOS (Apple Silicon `arm64`, macOS 13.0+).
>
> **Safety rules for Agents:**
> - Never pipe a remote URL directly into a shell. Always download `install.sh` or release assets first, verify `SHA-256`, and inspect before execution.
> - Never disable macOS SIP or global Gatekeeper (`spctl --master-disable`). Clear quarantine **only** on `/Applications/StepOrb.app`.
> - Use the CDN manifest `latest.json` below so you never hit GitHub's 60 req/hr unauthenticated REST API rate limit.

---

## Target Paths & Contract

| Item | Value |
| :--- | :--- |
| Manifest URL (CDN, no API rate limit) | `https://github.com/mintandkiwi/steporb/releases/latest/download/latest.json` |
| Tracked DMG Redirect (optional, 302 to GitHub Release) | `https://yancylabs.com/dl/steporb?src=agent` |
| Auditable Installer Script | `https://raw.githubusercontent.com/mintandkiwi/steporb/main/install.sh` |
| Installed App Bundle | `/Applications/StepOrb.app` |
| Installed Binary (CLI & MCP) | `/Applications/StepOrb.app/Contents/MacOS/steporb` |
| MCP Command & Args | `command`: `/Applications/StepOrb.app/Contents/MacOS/steporb`, `args`: `["--mcp-stdio"]` |
| MCP Server Name | `steporb` (`serverInfo.name`: `steporb-mcp`, protocol `2024-11-05`) |
| Live GUI Sync Socket | `~/Library/Caches/StepOrb/steporb.sock` (auto-falls back to headless Metal if GUI is closed) |
| Expected MCP Tool Count | `13` (see [`docs/MCP_TOOLS.md`](./docs/MCP_TOOLS.md)) |

---

## Path A: Fastest Verified Flow (Download, Inspect, Run `install.sh`)

1. **Check host platform** (`Darwin`, `arm64`, macOS `>= 13.0`):
   ```bash
   uname -s && uname -m && sw_vers -productVersion
   ```
   Abort and tell the user if the host is not Apple Silicon macOS 13+.

2. **Download and inspect `install.sh`** (do not pipe directly to a shell):
   ```bash
   TMP_DIR="$(mktemp -d)"
   curl -fsSL "https://raw.githubusercontent.com/mintandkiwi/steporb/main/install.sh" -o "$TMP_DIR/install.sh"
   bash -n "$TMP_DIR/install.sh"
   chmod +x "$TMP_DIR/install.sh"
   ```
   Read `$TMP_DIR/install.sh` if the user's policy requires script inspection before running.

3. **Run `install.sh` with the matching `--client` flag**:
   - Claude Code: `"$TMP_DIR/install.sh" --client claude`
   - Antigravity: `"$TMP_DIR/install.sh" --client antigravity`
   - Cursor: `"$TMP_DIR/install.sh" --client cursor`
   - Codex CLI: `"$TMP_DIR/install.sh" --client codex`
   - App only (no MCP config edits): `"$TMP_DIR/install.sh" --client none`

   `install.sh` automatically fetches `latest.json`, downloads the DMG, checks `shasum -a 256`, mounts the DMG, stages and replaces `/Applications/StepOrb.app` with `ditto`, detaches the DMG, clears `com.apple.quarantine`, writes the selected MCP client config, and runs the 2-step verification below.

---

## Path B: Explicit Step-by-Step Manual Flow (Without `install.sh`)

Use this if the user prefers every shell step executed explicitly.

### Step 1: Fetch `latest.json` and Download DMG
```bash
TMP_DIR="$(mktemp -d)"
curl -fsSL "https://github.com/mintandkiwi/steporb/releases/latest/download/latest.json" -o "$TMP_DIR/latest.json"
cat "$TMP_DIR/latest.json"
```
Extract `asset_name`, `download_url`, and `sha256` from `$TMP_DIR/latest.json` (using macOS built-in JXA — zero Xcode CLT dependency), download the DMG, and verify `SHA-256`:
```bash
ASSET_NAME="$(STEPORB_MANIFEST="$TMP_DIR/latest.json" /usr/bin/osascript -l JavaScript -e 'ObjC.import("Foundation"); JSON.parse(ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey("STEPORB_MANIFEST")), $.NSUTF8StringEncoding, $()))).asset_name')"
DMG_URL="$(STEPORB_MANIFEST="$TMP_DIR/latest.json" /usr/bin/osascript -l JavaScript -e 'ObjC.import("Foundation"); JSON.parse(ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey("STEPORB_MANIFEST")), $.NSUTF8StringEncoding, $()))).download_url')"
EXPECTED_SHA="$(STEPORB_MANIFEST="$TMP_DIR/latest.json" /usr/bin/osascript -l JavaScript -e 'ObjC.import("Foundation"); JSON.parse(ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey("STEPORB_MANIFEST")), $.NSUTF8StringEncoding, $()))).sha256')"

curl -fsSL "$DMG_URL" -o "$TMP_DIR/$ASSET_NAME"
printf '%s  %s\n' "$EXPECTED_SHA" "$TMP_DIR/$ASSET_NAME" | shasum -a 256 -c -
```
Stop immediately if `shasum` fails.

### Step 2: Mount DMG, Install to `/Applications`, Clear Quarantine
```bash
MNT_DIR="$TMP_DIR/mnt"
mkdir -p "$MNT_DIR"
hdiutil attach -nobrowse -readonly -mountpoint "$MNT_DIR" "$TMP_DIR/$ASSET_NAME"
ditto "$MNT_DIR/StepOrb.app" "/Applications/StepOrb.app.new"
hdiutil detach "$MNT_DIR" -quiet
# Atomically replace any prior StepOrb.app (back up old bundle first if it exists)
if [ -d "/Applications/StepOrb.app" ]; then
  mv "/Applications/StepOrb.app" "$TMP_DIR/StepOrb.app.prev"
fi
mv "/Applications/StepOrb.app.new" "/Applications/StepOrb.app"
xattr -dr com.apple.quarantine "/Applications/StepOrb.app"
```
*(If a user opens StepOrb via Finder on macOS 15+ before quarantine is cleared, guide them to **System Settings → Privacy & Security → Open Anyway** at the bottom — on macOS 15+, Gatekeeper approval is handled there.)*

### Step 3: Configure MCP for Your Exact Client

Choose **only** the client(s) the user is running:

#### 1. Claude Code
Prefer the official CLI:
```bash
claude mcp remove steporb -s user >/dev/null 2>&1 || true
claude mcp add --transport stdio --scope user steporb -- /Applications/StepOrb.app/Contents/MacOS/steporb --mcp-stdio
```
Or merge into `~/.claude.json` (user scope) / `.mcp.json` (project scope):
```json
{
  "mcpServers": {
    "steporb": {
      "command": "/Applications/StepOrb.app/Contents/MacOS/steporb",
      "args": ["--mcp-stdio"]
    }
  }
}
```

#### 2. Antigravity
Merge into `~/.gemini/config/mcp_config.json` (preserve all existing `mcpServers` entries):
```json
{
  "mcpServers": {
    "steporb": {
      "command": "/Applications/StepOrb.app/Contents/MacOS/steporb",
      "args": ["--mcp-stdio"]
    }
  }
}
```

#### 3. Cursor
Merge into `~/.cursor/mcp.json` (global) or `<project>/.cursor/mcp.json` (workspace), preserving existing entries:
```json
{
  "mcpServers": {
    "steporb": {
      "command": "/Applications/StepOrb.app/Contents/MacOS/steporb",
      "args": ["--mcp-stdio"]
    }
  }
}
```

#### 4. Codex CLI
Prefer the official CLI:
```bash
codex mcp remove steporb >/dev/null 2>&1 || true
codex mcp add steporb -- /Applications/StepOrb.app/Contents/MacOS/steporb --mcp-stdio
```
Or add to `~/.codex/config.toml`:
```toml
[mcp_servers.steporb]
command = "/Applications/StepOrb.app/Contents/MacOS/steporb"
args = ["--mcp-stdio"]
```

---

## Step 4: Mandatory 2-Step Post-Install Verification

Run BOTH checks before reporting success to the user:

### Check 1: Cold-Start & Early Pilot Pro Gate Check
```bash
/Applications/StepOrb.app/Contents/MacOS/steporb --bench-cold-start
```
Verify the JSON output contains:
- `"backend":"Metal"`
- `"pro_enabled":true` (permanently unlocked in the Early Pilot release `v0.1.0-beta.1` with no expiry or future fee)

### Check 2: MCP Stdio `initialize` + `tools/list` (13 Tools)
```bash
printf '%s\n%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"agent-verify","version":"1.0"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' \
  | /Applications/StepOrb.app/Contents/MacOS/steporb --mcp-stdio
```
Verify:
1. Line 1 returns `"serverInfo":{"name":"steporb-mcp","version":"0.1.0"}` and `"protocolVersion":"2024-11-05"`.
2. Line 2 returns `"tools"` with **13** tools:
   `open_model`, `get_assembly_tree`, `get_part_info`, `list_part_features`, `set_camera`, `set_section`, `set_part_state`, `set_explode`, `set_joint`, `measure`, `capture_viewport`, `add_review_pin`, `get_review_context`.

---

## Troubleshooting

- **macOS says "Apple could not verify StepOrb.app"**: Run `xattr -dr com.apple.quarantine /Applications/StepOrb.app` (or on macOS 15+, **System Settings → Privacy & Security → Open Anyway**).
- **MCP client does not show `steporb` tools yet**: Restart or reload MCP servers in the host client after editing `mcp_config.json` / `mcp.json` / `config.toml`.
- **`open_model` rejected path**: `open_model` requires an **absolute** file path to a `.step` / `.stp` file.
- **No GUI window open**: Totally fine — `steporb --mcp-stdio` automatically uses local OpenCASCADE + offscreen Metal GPU rendering when `~/Library/Caches/StepOrb/steporb.sock` is not listening.
