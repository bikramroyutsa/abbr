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
- **Works in every app.** It's system-wide. Start typing an abbreviation and a small floating bar
  pops up next to your cursor so you can pick what to insert.
- **Menu bar app.** No Dock icon. Pause it, edit snippets, or quit from the ⌨︎ icon.

## Install

Requires macOS 13+ and the Swift toolchain (Xcode or just `xcode-select --install`).

```bash
scripts/setup-signing.sh        # once: creates a local signing certificate (see below)
scripts/build-app.sh --install
```

This builds `QuickType.app` (in `build.noindex/`, hidden from Spotlight), copies it to `~/Applications`, and launches it.

### Grant Accessibility permission (one time)

QuickType needs to see keystrokes so it can spot abbreviations, and to send keystrokes so it
can replace them. macOS controls both with one permission:

**System Settings → Privacy & Security → Accessibility → turn on QuickType.**

The menu bar icon stays greyed out until access is granted. It starts working within ~2
seconds of you enabling it, with no restart needed.

> **Why `setup-signing.sh`?** macOS ties the Accessibility permission to the app's code
> signature. Without a certificate, the app is signed ad-hoc and every rebuild looks like a
> new app, so you'd have to re-grant the permission each time. The script creates a
> self-signed certificate called "QuickType Local Signing" in your login keychain (its key is
> made on your Mac and never leaves it). Builds signed with it keep the permission.
> To remove it, delete "QuickType Local Signing" (certificate and key) in Keychain Access.

## Use

1. Click the menu bar icon → **Edit Snippets…** (it also opens on first launch).
2. Press **⌘N**, type an abbreviation (e.g. `pmail`) and the text it should expand to.
   Changes save automatically.
3. In any other app, start typing `pm` and a list pops up next to the cursor:

```
 ┌─────────────────────────────────────┐
 │ 🐾 pm·ail    you@example.com        │  ← highlighted
 │    pm·ailw   you@work.com           │
 │ ⇥ expand   ↑↓ choose   ↑ keep “pm”  │
 └─────────────────────────────────────┘
```

| Key (while the list is showing) | What it does |
| --- | --- |
| **Tab** | Expand the highlighted snippet |
| **↓ / ↑** (or ← / →) | Move through snippets that share the prefix |
| **↑ on the first row** (where it starts), or **Esc** | Hide the list and keep exactly what you typed (until the next word) |
| **Space, punctuation, Return** | Expand too, but only when you've typed the whole abbreviation or picked one with the arrows, and the character you typed is kept |
| anything else | Goes to your app as normal; the list just updates or disappears |

So `pmail` + Space gives `you@example.com `, and `pmail` + ↑ + Space gives a literal `pmail `.
Typing a word that only *starts* like an abbreviation (e.g. `pm` then Space) never expands.
If you've moved down the list, ↑ moves back up; once you're on the first row, ↑ keeps your text.

Rules:

- Suggestions start at the beginning of a word, from the 2nd character (or the 1st for
  abbreviations starting with a symbol, like `;sig`). `xpmail` never suggests `pmail`.
- Clicking, switching apps, Home/End, or any ⌘/⌃ shortcut hides the bar.
- The bar appears at the text cursor in apps that report it through Accessibility (most native
  apps, Safari, Chrome). Otherwise it appears by the mouse pointer.
- Suggestions are paused while the QuickType editor itself is focused.
- Password fields are never seen: macOS blocks all keystroke monitoring there (Secure Input).

### Look

The bar is styled after Proyash: the Proyash cat peeks over its top edge and holds it with its
paws, like the logo where it holds a tablet. It uses the mascot's greens on a cream "screen"
in light mode and the Proyash app's dark palette in dark mode. The cat images in `Resources/`
are generated from the Proyash artwork by `scripts/make-mascot-assets.py`.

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

- `KeyboardMonitor` installs a `CGEventTap` and feeds keys to `SuggestionEngine` (pure,
  unit-tested logic). Keys only get swallowed while the bar is open, and only the
  bar's own keys (arrows, Tab, Esc, and the trigger key on expansion).
- `SuggestionPanel` is a non-activating floating window, so your app never loses focus. It
  finds the caret with the Accessibility API.
- On expansion, `Expander` sends one Delete per typed character, puts the value on the
  clipboard (marked transient so clipboard managers skip it), sends ⌘V, then restores
  whatever was on your clipboard before.
- Events QuickType sends are tagged so it never reacts to its own typing.

## Develop

```bash
swift build            # debug build
scripts/test.sh        # unit tests (suggestion engine + storage)
scripts/build-app.sh   # release .app in ./build.noindex
```

Code layout:

- `Sources/QuickTypeCore`: snippet model, JSON store and the suggestion engine (no UI, unit tested)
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
