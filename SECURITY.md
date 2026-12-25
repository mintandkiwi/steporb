# Security Policy

## Local-First & Offline Architecture

StepOrb is engineered for confidential mechanical and hardware engineering workflows:

- **100% Local Processing:** All STEP (`.step` / `.stp`) B-Rep parsing, OpenCASCADE tessellation, Metal GPU rendering, measurements, and MCP tool calls run locally on your Mac. StepOrb never uploads your CAD geometry, assembly trees, or screenshots to external servers.
- **No Telemetry in the App:** StepOrb contains no analytics SDKs, no account login, and no background network phone-home.
- **Local-Only IPC:** Live GUI ↔ MCP synchronization uses a per-user local Unix domain socket (`~/Library/Caches/StepOrb/steporb.sock`) — no TCP ports are exposed on localhost or LAN.

## Verifying Downloads (SHA-256)

Every official release on GitHub Releases ships a matching `.sha256` file and `latest.json` manifest. Always verify integrity before mounting the DMG:

```bash
shasum -a 256 -c StepOrb-0.1.0-arm64.dmg.sha256
```

Do not blindly pipe remote installer URLs into a shell. Download `install.sh`, inspect its contents, and run it locally.

## Unsigned Early Pilot Builds & macOS Gatekeeper

During the Early Pilot phase (permanent free Pro for pilot downloaders, no expiry or future fee), `StepOrb.app` is ad-hoc signed (not yet notarized with an Apple Developer ID). Once you have verified the DMG SHA-256 checksum:

- **Recommended (Terminal):**
  ```bash
  xattr -dr com.apple.quarantine /Applications/StepOrb.app && open -a StepOrb
  ```
- **macOS 15+ System Settings:** Open `StepOrb.app` once, dismiss the prompt, then open **System Settings → Privacy & Security** and click **Open Anyway** at the bottom.

Never disable macOS System Integrity Protection (SIP) or global Gatekeeper (`spctl --master-disable`).

## Reporting a Vulnerability

If you discover a security issue (for example, malformed STEP parser crash, IPC boundary issue, or installer bug), please report it responsibly without posting public exploit details first:

- **Email:** `yancychern@gmail.com` (see also https://yancylabs.com/support/)
- **GitHub Private Security Advisory:** Open a private report under the **Security → Advisories** tab on `mintandkiwi/steporb` (once enabled).

Please include macOS version, StepOrb version (`steporb --bench-cold-start`), minimal reproduction steps, and any sanitized sample file if applicable. We aim to acknowledge reports within 48 hours.
