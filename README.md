# ClaudeBar-mini

A colorful macOS menu bar gauge for Claude Code's 5-hour usage block.

Built in a single Swift file. No Xcode project, no dependencies beyond Apple's toolchain and [ccusage](https://github.com/ryoppippi/ccusage).

![menu bar gauge](screenshots/menubar.png)

![card popover](screenshots/card.png)

## Features

- Live progress gauge in the menu bar: `▰▰▰▱▱▱▱▱▱▱ 32% / 3h 24m`
- Click to open a card popover with:
  - 5-hour block progress (color shifts: green → orange → red)
  - Cost / Tokens / Burn rate / Block end time
- Settings (gear icon): toggle gauge / percent / remaining-time / icon-only
- Auto-refresh every 60 seconds; persists preferences via `UserDefaults`

## Requirements

- macOS 14 (Sonoma) or later
- Swift 5.9+ (ships with Xcode 15+ or [Swift toolchain](https://swift.org/install/macos/))
- Node.js (for `npx ccusage`)

## Download

Pre-built `.app` is available from the [Releases page](https://github.com/from5302-lab/ClaudeBar-mini/releases/latest) — **Apple Silicon only**.

1. Download `ClaudeBar-mini-v*.zip` from the latest release and double-click to unzip.
2. Drag `ClaudeBar-mini.app` into `/Applications`.
3. First launch: right-click the app → **Open** → confirm in the dialog (Gatekeeper warns because the binary is ad-hoc signed, not Apple-notarized). Or remove the quarantine flag:

   ```bash
   xattr -dr com.apple.quarantine /Applications/ClaudeBar-mini.app
   ```

Intel Macs need to [build from source](#build--run).

## Build & Run

```bash
git clone https://github.com/from5302-lab/ClaudeBar-mini.git
cd ClaudeBar-mini
./build.sh
open ClaudeBar-mini.app
```

The build script compiles `ClaudeBar.swift`, assembles a minimal `.app` bundle, and ad-hoc signs it. First launch may require right-click → Open due to Gatekeeper (no Apple Developer signing).

## Project layout

```
ClaudeBar.swift   single-file SwiftUI MenuBarExtra app
Info.plist        bundle metadata (LSUIElement = true: no Dock icon)
build.sh          swiftc + .app bundle + ad-hoc codesign
```

## How it works

The app shells out to `npx -y ccusage@latest blocks --active --json` once a minute, parses the active 5-hour block, and renders it as a SwiftUI card. `ccusage` reads from `~/.claude/projects/*.jsonl` — the local logs Claude Code writes — so no network calls go out from this app itself.

## Acknowledgments

Inspired by [tddworks/ClaudeBar](https://github.com/tddworks/ClaudeBar) — when its `/usage` parser broke against a newer Claude Code release, this minimal rewrite was born. None of the original ClaudeBar source was referenced; this is an independent implementation built around `ccusage`'s JSON output.

Data source: [ryoppippi/ccusage](https://github.com/ryoppippi/ccusage).

## License

MIT — see [LICENSE](LICENSE).
