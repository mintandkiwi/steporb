# StepOrb — Native macOS STEP Viewer & Local MCP CAD Inspector

[![Platform: macOS 13+ Apple Silicon](https://img.shields.io/badge/macOS-13%2B%20Apple%20Silicon-0E1217?logo=apple)](https://yancylabs.com/en/steporb/)
[![Release: Early Pilot Free Pro Forever](https://img.shields.io/badge/Early%20Pilot-Free%20Pro%20Forever-B56827)](https://github.com/mintandkiwi/steporb/releases/latest)
[![MCP: 13 Local Tools](https://img.shields.io/badge/MCP-13%20CAD%20Tools%20(stdio)-215393)](./docs/MCP_TOOLS.md)
[![Offline: Zero Cloud Upload](https://img.shields.io/badge/Privacy-100%25%20Local%20Offline-2E7D5B)](./SECURITY.md)

**StepOrb** is a lightweight native **STEP viewer for macOS** (`.step` / `.stp`, ISO 10303-21) built in **Rust, Metal (`wgpu`), and bundled OpenCASCADE 8.0.2**, paired with a built-in **13-tool local MCP server** (`steporb --mcp-stdio`) for AI coding & engineering agents.

Open complex mechanical assemblies in **~13 ms**, slice models with solid-capped planar and axial wedge sectioning, run exact B-Rep measurements, and connect **Claude Code, Antigravity, Cursor, or Codex** directly to your live 3D viewport — with **zero cloud uploads** and **zero Homebrew dependencies** (~22.15 MB standalone `.dmg`).

- **Website (EN):** https://yancylabs.com/en/steporb/
- **官网（中文）：** https://yancylabs.com/steporb/
- **Direct Download (Early Pilot · Free Pro Forever):**
  - [Download StepOrb for macOS Apple Silicon (.dmg)](https://yancylabs.com/dl/steporb?src=github)
  - [GitHub Releases (Latest + SHA-256)](https://github.com/mintandkiwi/steporb/releases/latest)

> **Early Pilot Gift (Permanent Free Pro):** Everyone who downloads this pilot release (`v0.1.0-beta.1`) keeps **full StepOrb Pro + all 13 MCP tools permanently at $0**, with **no expiry and no future fee** (no account or license key required). Paid licensing will only apply to future releases after the pilot, while the Open-Core 3D STEP viewer remains free forever.

---

## Hand This Repo to Your AI Agent

Paste either prompt below into **Claude Code**, **Antigravity**, **Cursor**, or **Codex CLI**. Your agent will read [`AGENT_INSTALL.md`](./AGENT_INSTALL.md), download the latest DMG, verify SHA-256, install `StepOrb.app` to `/Applications`, clear macOS quarantine, configure MCP, and verify all 13 tools automatically.

### English Prompt
```text
Read https://github.com/mintandkiwi/steporb/blob/main/AGENT_INSTALL.md and install StepOrb + configure its local MCP server on my Apple Silicon Mac:
1) Download the latest DMG from GitHub Releases and verify its SHA-256 checksum;
2) Install StepOrb.app to /Applications/ and clear macOS quarantine (`xattr -dr com.apple.quarantine /Applications/StepOrb.app`);
3) Register `/Applications/StepOrb.app/Contents/MacOS/steporb` with `["--mcp-stdio"]` as the `steporb` stdio MCP server for your current client (Claude Code, Antigravity, Cursor, or Codex);
4) Run `--bench-cold-start` and an MCP `tools/list` check to verify `pro_enabled: true` and all 13 tools before reporting done.
```

### 中文提示词
```text
请读取 https://github.com/mintandkiwi/steporb/blob/main/AGENT_INSTALL.md，按其中步骤在我的 macOS（Apple Silicon）上完成 StepOrb 安装与 MCP 接入：
1）从最新 GitHub Release 下载 DMG 并严格核对 SHA-256；
2）将 StepOrb.app 安装到 /Applications/ 并执行 `xattr -dr com.apple.quarantine /Applications/StepOrb.app`；
3）把 `/Applications/StepOrb.app/Contents/MacOS/steporb --mcp-stdio` 配置为你当前客户端（Claude Code / Antigravity / Cursor / Codex）的 `steporb` MCP Server；
4）运行 `--bench-cold-start` 和 MCP `tools/list` 验证 `pro_enabled: true` 与全部 13 个工具可用后再汇报完成。
```

---

## Manual Quick Install (Auditable, No `sudo`)

Download and inspect [`install.sh`](./install.sh) before running:

```bash
curl -fsSLO https://raw.githubusercontent.com/mintandkiwi/steporb/main/install.sh
less install.sh
chmod +x install.sh
./install.sh --client claude    # supports: claude | antigravity | cursor | codex | none
```

### First Launch on Unsigned Early Pilot Builds (macOS 13–27)

Early Pilot builds are ad-hoc signed while we validate demand before purchasing Apple Developer ID notarization ($99/yr). Every release publishes a `SHA-256` checksum. If macOS Gatekeeper blocks the first launch:

- **Option A — Terminal (3 seconds, recommended):**
  ```bash
  xattr -dr com.apple.quarantine /Applications/StepOrb.app && open -a StepOrb
  ```
  This removes only the browser download quarantine flag on `StepOrb.app` without weakening macOS SIP or global Gatekeeper.
- **Option B — System Settings (macOS 15 Sequoia+):**
  1. Drag `StepOrb.app` into `/Applications` and double-click it once (dismiss the warning dialog).
  2. Open **System Settings → Privacy & Security**.
  3. Scroll to the Security section at the bottom and click **Open Anyway**, then confirm with Touch ID or password.

---

## Core Viewer & Pro MCP Capabilities

### Native macOS STEP Assembly Viewer
- **~13 ms Cold Start:** Native Rust + Metal (`wgpu`) renderer, zero Electron/WebView overhead, ~22.15 MB DMG with bundled OpenCASCADE 8.0.2, oneTBB, FreeType, libpng, and Brotli.
- **360° FreeArcball & Native Trackpad:** Smooth macOS 3-finger trackpad gestures, ViewCube snap presets, shaded-with-edges / shaded / wireframe / X-Ray modes, Dark & Light themes, English & Simplified Chinese UI.
- **Solid-Capped Planar & Axial Wedge Sectioning:** Real-time hatched solid cross-sections (planar `X/Y/Z` or cylindrical axial wedge `start_angle_deg` / `sweep_angle_deg`) with per-part exclusion (keep shafts/fasteners uncut).
- **Exact B-Rep Inspection:** Query true analytic faces (plane, cylinder, cone, sphere, torus, B-spline), exact volume, surface area, centroid, entity-to-entity distance/angle measurement, part dragging + Undo, explode slider, and revolute/slider joints.

### Built-in 13-Tool Local MCP Server (`Pro`, Permanently Unlocked in Early Pilot)
Connect any MCP `2024-11-05` stdio client to `/Applications/StepOrb.app/Contents/MacOS/steporb --mcp-stdio`:

- **Live GUI Sync + Headless Metal Fallback:** When the StepOrb GUI window is open, MCP tool calls sync live over `~/Library/Caches/StepOrb/steporb.sock`. When no GUI window is running, StepOrb seamlessly executes via local OpenCASCADE + offscreen Metal GPU rendering.
- **13 Verified Tools** (full JSON schemas in [`docs/MCP_TOOLS.md`](./docs/MCP_TOOLS.md)):
  `open_model` · `get_assembly_tree` · `get_part_info` · `list_part_features` · `set_camera` · `set_section` · `set_part_state` · `set_explode` · `set_joint` · `measure` · `capture_viewport` · `add_review_pin` · `get_review_context`

---

## 中文简介（macOS 轻量化 STEP 查看器 / 装配体 3D 审阅与 MCP）

**StepOrb** 是专为 Apple Silicon Mac 打造的轻量化 **STEP 查看器**（`.step` / `.stp` 装配体查看器）：

- **原生极速与零上传**：Rust + Metal 原生渲染，冷启动约 **13 ms**；22.15 MB 独立 DMG 内置 OpenCASCADE 8.0.2，无需安装 Homebrew 或重型 CAD，模型 100% 本地离线处理。
- **工程级剖切与精确测量**：支持平面与轴向楔形实心封口剖切（可排除轴类/紧固件）、B-Rep 真实曲面距离/夹角/体积测量、爆炸图、旋转/滑移运动副、A/B 版本叠影对比与 3D 审阅批注。
- **AI Agent 双向 MCP 协议**：内置 13 项本地 stdio MCP 工具，支持 Claude Code / Antigravity / Cursor / Codex 直接驱动当前打开的 3D 窗口，或在无窗状态下离线 Metal 出图。
- **早鸟试点全量赠送**：现在下载的当前试点版（`v0.1.0-beta.1`）**永久保留全部 Pro 与 13 项 MCP 功能，无到期日，试点结束后不追加任何付费**（无需账号或激活码；未来正式版开启收款仅面向后续新版）。
- **未签名首次放行（macOS 13–27）**：终端执行 `xattr -dr com.apple.quarantine /Applications/StepOrb.app && open -a StepOrb`；或在 macOS 15+ 双击提示后前往 **系统设置 → 隐私与安全性 → 底部点击「仍要打开」**。

---

## Documentation & Policies

- [AI Agent Installation Runbook (`AGENT_INSTALL.md`)](./AGENT_INSTALL.md)
- [MCP 13-Tool Schema & Examples (`docs/MCP_TOOLS.md`)](./docs/MCP_TOOLS.md)
- [LLM & AI Discovery Index (`llms.txt`)](./llms.txt)
- [Changelog (`CHANGELOG.md`)](./CHANGELOG.md)
- [Security & Local-First Policy (`SECURITY.md`)](./SECURITY.md)
- [Third-Party Open-Source Notices (`THIRD_PARTY_LICENSES.txt`)](./THIRD_PARTY_LICENSES.txt)

---

*Built by [Yancy Labs](https://yancylabs.com/) · Issues & feedback welcome in GitHub Issues.*
