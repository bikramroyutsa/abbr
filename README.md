# abbr

A tiny, private, offline text expander for macOS. Define short abbreviations, type them anywhere, and expand them from a floating bar next to your cursor.

<p align="center">
  <img src="docs/suggestion-bar.png" alt="abbr suggestion bar in light and dark mode" width="420" />
</p>

## Why abbr?

- **Local only & offline.** No network code, no accounts, no telemetry. Snippets live in one JSON file (`0600`) on your Mac.
- **Works in every app.** Start typing an abbreviation at the beginning of a word and pick from the popup next to your cursor.
- **Menu bar app.** No Dock icon. Pause, reload, or edit snippets from the `⌨︎` menu bar icon.

<p align="center">
  <img src="docs/editor.png" alt="abbr snippet editor" width="640" />
</p>

## Install

### Option 1: Download `.dmg`

Download `abbr-1.0.0.dmg` from [Releases](https://github.com/bikramroyutsa/abbr/releases), open it, and drag **abbr.app** into **Applications**.

> **Note:** The prebuilt `.dmg` is not Apple-notarized, so macOS may show an "unidentified developer" warning on first launch. Open it via **System Settings → Privacy & Security → Open Anyway** (or `xattr -cr /Applications/abbr.app`).

### Option 2: Build from source

Requires macOS 13+ and Swift (`xcode-select --install` or Xcode).

```bash
git clone https://github.com/bikramroyutsa/abbr.git
cd abbr
scripts/setup-signing.sh        # once: creates a local signing cert so permissions survive rebuilds
scripts/build-app.sh --install  # builds abbr.app, installs to ~/Applications, and launches it
```

Then grant Accessibility permission once:

**System Settings → Privacy & Security → Accessibility → turn on `abbr`.**

## Usage

1. Click the `⌨︎` menu bar icon → **Edit Snippets…** (press **⌘N** to add one).
2. In any app, start typing an abbreviation (e.g. `pmail` or `;sig`):
   - **Tab** — expand the highlighted snippet
   - **↓ / ↑** (or **← / →**) — choose between matching snippets
   - **Space, punctuation, Return** — expand once you've typed the full abbreviation or picked one
   - **Esc** (or **↑** on the first row) — dismiss and keep what you typed literally

## Data & Uninstall

- Snippets: `~/Library/Application Support/abbr/snippets.json`
- Preferences: `~/Library/Preferences/local.abbr.abbr.plist`
- LaunchAgent (if Start at Login is enabled): `~/Library/LaunchAgents/local.abbr.abbr.plist`

To uninstall:

```bash
pkill abbr; rm -rf ~/Applications/abbr.app \
  ~/Library/LaunchAgents/local.abbr.abbr.plist \
  ~/Library/Preferences/local.abbr.abbr.plist \
  ~/Library/Application\ Support/abbr
```

## Develop

```bash
swift build            # debug build
scripts/test.sh        # unit tests
scripts/build-app.sh   # release .app in ./build.noindex
scripts/build-dmg.sh   # release .dmg in ./build.noindex
```

## License

[MIT](LICENSE)
