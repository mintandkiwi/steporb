# Changelog

All notable releases of **StepOrb** are documented in this file.

## [v0.1.0-beta.1] — 2026-12-25

Initial public **Free Pro Open Beta** release for macOS 13.0+ (Apple Silicon `arm64`). All Pro and MCP capabilities are unlocked free through **`2027-03-31 23:59:59 UTC+8`**.

### Highlights
- **Native Rust + Metal Engine:** ~13 ms cold start, ~22.1 MB standalone DMG with bundled OpenCASCADE 8.0.2, oneTBB, FreeType, libpng, and Brotli (zero Homebrew runtime dependency).
- **3D Assembly Inspection:** Shaded-with-edges / Shaded / Wireframe / X-Ray rendering, 360° FreeArcball + native macOS 3-finger trackpad gestures, ViewCube snap presets, part dragging with Undo, explode slider, revolute & slider joints, Dark & Light themes, English & Simplified Chinese UI.
- **Solid-Capped Sectioning:** Planar (`X/Y/Z`) and cylindrical axial wedge (`start_angle_deg` / `sweep_angle_deg`) hatched solid section cuts with per-part exclusion.
- **Exact B-Rep Measurement:** Face/edge/vertex/part inspection, exact analytic volume/area/centroid, entity-to-entity minimum distance, center distance, and angle pinning.
- **Pro & Local MCP (`steporb --mcp-stdio`):** 13 validated MCP `2024-11-05` tools with live GUI Unix-socket sync (`~/Library/Caches/StepOrb/steporb.sock`) and automatic headless Metal GPU fallback, A/B baseline comparison, and 3D review pins.
- **AI Agent Distribution Kit:** Added `AGENT_INSTALL.md`, auditable `install.sh` (with `--client`, `--dry-run`, `--local-dmg`), `docs/MCP_TOOLS.md`, `llms.txt`, and `latest.json` release manifest.

### Packaging & Signing Note
- This Open Beta DMG is ad-hoc signed (prior to Apple Developer ID notarization). Verify the published `.sha256` checksum and clear quarantine via `xattr -dr com.apple.quarantine /Applications/StepOrb.app && open -a StepOrb` (or on macOS 15+, **System Settings → Privacy & Security → Open Anyway**).
