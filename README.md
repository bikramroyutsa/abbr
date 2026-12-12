# QuickType

A tiny, private text expander for macOS. Define short abbreviations, type them anywhere,
and they're replaced with the full text.

```
pmail  →  you@example.com
addr   →  221B Baker Street
          London NW1 6XE
;sig   →  Best regards,
          Your Name
```

- **Local only.** No network code, no accounts, no telemetry. Snippets live in one JSON file
  on your Mac.
- **Offline.** Nothing it does needs an internet connection.
- **Works in every app.** It's system-wide and replaces the abbreviation the moment you finish typing it.
- **Menu bar app.** No Dock icon. Pause it, edit snippets, or quit from the ⌨︎ icon.

## Install

Requires macOS 13+ and the Swift toolchain (Xcode or just `xcode-select --install`).

```bash
scripts/build-app.sh --install
```

This builds `QuickType.app`, copies it to `~/Applications`, and launches it.

### Grant Accessibility permission (one time)

QuickType needs to see keystrokes so it can spot abbreviations, and to send keystrokes so it
can replace them. macOS controls both with one permission:

**System Settings → Privacy & Security → Accessibility → turn on QuickType.**

The menu bar icon stays greyed out until access is granted. It starts working within ~2
seconds of you enabling it, with no restart needed.

> Because the app is signed locally (ad-hoc), macOS treats every rebuild as a new app.
> After running `build-app.sh` again, remove QuickType from the Accessibility list with
> the – button and add it back (or toggle it off and on).

## Use

1. Click the menu bar icon → **Edit Snippets…** (it also opens on first launch).
2. Press **⌘N**, type an abbreviation (e.g. `pmail`) and the text it should expand to.
   Changes save automatically.
3. In any other app, type `pmail` and it becomes your email.

Rules:

- An abbreviation only expands at the start of a word: `pmail` expands, `xpmail` doesn't.
- It expands as soon as the last character is typed. To avoid surprises with real words,
  start abbreviations with a symbol, like `;mail` or `/addr`.
- Typos fixed with Delete still count. Clicking, arrow keys, Return, Tab, Esc or any
  ⌘/⌃ shortcut resets what QuickType has "heard".
- Expansion is paused while the QuickType editor itself is focused.
- Password fields are never seen: macOS blocks all keystroke monitoring there (Secure Input).

## Where data lives

| What | Where |
| --- | --- |
| Snippets | `~/Library/Application Support/QuickType/snippets.json` (permissions `0600`) |
| On/off setting | `~/Library/Preferences/local.quicktype.QuickType.plist` |
| Start at Login (if enabled) | `~/Library/LaunchAgents/local.quicktype.QuickType.plist` |

Keystrokes are only ever held in memory: a rolling buffer of the last ~64 characters,
cleared on every expansion, click or navigation key. They're never logged or saved.

The snippets file is plain JSON, so you can back it up, sync it yourself, or edit it by hand
(then choose **Reload Snippets from Disk**):

```json
[
  { "abbreviation": "pmail", "value": "you@example.com" },
  { "abbreviation": ";sig", "value": "Best regards,\nYour Name", "enabled": true }
]
```

## How it works

- `KeyboardMonitor` installs a `CGEventTap` that passes every event through untouched and
  feeds typed characters to `ExpansionMatcher`.
- On a match, `Expander` sends one Delete per abbreviation character, puts the value on the
  clipboard (marked transient so clipboard managers skip it), sends ⌘V, then restores
  whatever was on your clipboard before.
- Events QuickType sends are tagged so it never reacts to its own typing.

## Develop

```bash
swift build            # debug build
scripts/test.sh        # unit tests (matcher + storage)
scripts/build-app.sh   # release .app in ./build
```

Code layout:

- `Sources/QuickTypeCore`: snippet model, JSON store and the matching logic (no UI, unit tested)
- `Sources/QuickType`: the menu bar app, event tap, expander and SwiftUI editor

## Uninstall

```bash
pkill QuickType; rm -rf ~/Applications/QuickType.app \
  ~/Library/LaunchAgents/local.quicktype.QuickType.plist \
  ~/Library/Preferences/local.quicktype.QuickType.plist
# and, if you also want to delete your snippets:
rm -rf ~/Library/Application\ Support/QuickType
```

Then remove QuickType from System Settings → Privacy & Security → Accessibility.

## Limitations

- ⌘V is sent as the physical V key. On non-QWERTY layouts where ⌘V is a different key,
  pasting may not work.
- A few apps (some terminals and remote desktops) handle synthetic paste their own way.
