# Halo for Mac

A small macOS menu bar app that turns a regular mouse into a productivity tool: remap the extra buttons, pop up an **Actions Ring** of eight shortcuts around the pointer, and keep a searchable **clipboard history**. One native app replaces three separate utilities (a button remapper, a pie-menu launcher and a clipboard manager).

<p align="center">
  <img src="docs/images/ring-light.png" width="360" alt="Actions Ring, light mode, Ask AI highlighted">
  <img src="docs/images/ring-dark.png" width="360" alt="Actions Ring, dark mode, Ask AI highlighted">
</p>
<p align="center">
  <img src="docs/images/clipboard-light.png" width="420" alt="Clipboard history, light mode">
  <img src="docs/images/clipboard-dark.png" width="420" alt="Clipboard history, dark mode">
</p>

## What it does

- **Mouse buttons.** Give the back, forward and wheel buttons any action. Out of the box: back copies, forward pastes, wheel click opens the ring.
- **Actions Ring.** Hold the wheel button, flick toward a bubble, let go. Or tap the button and click. Let go on the **×** to cancel. The look follows the Actions Ring in Logitech's Logi Options+: eight black bubbles, optional name cards, a coral highlight.
- **Clipboard history.** Remembers text, images and copied files. Open it from the ring or with **Ctrl+Cmd+V**, type to search, press Return to paste. Anything a password manager marks as secret is skipped.
- **AI shortcuts.** Select text anywhere and choose *Ask AI*, *Summarise*, *Explain*, *Improve Writing* or *Translate*: Halo opens ChatGPT, Claude or Perplexity with the prompt and your text already filled in. No API key needed.
- **Customize Ring window.** Click a bubble to give it a media key, a system action, an AI shortcut, any app (shown with its own icon), a web page or a keyboard shortcut.

## Key features

- Native Swift and AppKit, no dependencies, a ~1 MB app.
- System-wide mouse and keyboard hooks through a Core Graphics event tap; overlays never steal focus from the app you're working in.
- Marking-menu input: direction picks the action, so you don't have to hit the bubble exactly.
- Light and dark mode throughout.
- Everything is a readable JSON settings file; a self-test checks that every action in it can actually run.
- Signs itself with a local certificate so macOS keeps its Accessibility permission across rebuilds.

## Tech

Swift 5 language mode, AppKit, Core Graphics event taps, `NSPasteboard`, `ServiceManagement` (open at login), CryptoKit (image de-duplication). Built with `swiftc` from the Xcode Command Line Tools; no Xcode project needed.

## Repo layout

```
Sources/
  main.swift            entry point; --selftest and --snapshot modes
  App.swift             app controller: event routing, actions, menu bar
  EventTap.swift        system-wide mouse/keyboard hook
  Keys.swift            shortcut parsing, synthetic key and media-key presses
  ActionsRing.swift     the ring overlay and its drawing
  RingEditor.swift      the Customize Ring window
  Clipboard.swift       clipboard history store
  ClipboardPicker.swift clipboard history overlay
  Config.swift          settings model, ready-made actions, defaults
  Overlay.swift         shared panel and drawing helpers
  Checks.swift          self-test and preview renderer
examples/
  config.example.json   a fictional setup (Northwind Studio) showing every action type
  config.template.json  a blank eight-slot ring to start from
scripts/
  make-signing-cert.sh  creates the local signing certificate
  scan-secrets.sh       checks the repo for emails, paths, keys and IDs before sharing
docs/
  how-it-works.md       step-by-step walkthrough of the internals
  images/               screenshots used in this README
build.sh                build, test and install
Info.plist              app bundle metadata
```

## Setup

Requirements: macOS 14 or later on Apple silicon, and the Xcode Command Line Tools (`xcode-select --install`).

1. Clone the repo and open a terminal in it.
2. Optional but recommended, so permission survives rebuilds:
   ```bash
   ./scripts/make-signing-cert.sh
   ```
3. Build, test and install:
   ```bash
   ./build.sh --test
   ./build.sh --install
   ```
   This copies `Halo.app` to `/Applications` and starts it. A ◎ icon appears in the menu bar.
4. When macOS asks, allow Halo in **System Settings → Privacy & Security → Accessibility**. Halo picks the permission up within a couple of seconds.
5. If another tool already remaps your mouse buttons, turn those mappings off so the two don't compete.

## How to change it

- **From the menu bar:** ◎ → **Customize Ring…** for the eight bubbles, the AI site and the name cards.
- **The settings file:** ◎ → **Edit Settings File…**, then **Reload Settings**. It lives at `~/.config/halo/config.json` (or the folder in `HALO_CONFIG_DIR`). Start from [`examples/config.template.json`](examples/config.template.json) or [`examples/config.example.json`](examples/config.example.json).

| Setting | What it does |
|---|---|
| `buttons` | Mouse button number (2 = wheel, 3 = back, 4 = forward) → action |
| `keys` | Keyboard shortcut such as `"ctrl+cmd+v"` → action |
| `ring` | Eight bubbles, clockwise from the top: `name`, `icon` (any SF Symbol; leave out for an app to use its own icon), `action` |
| `showLabels` | Name cards around the ring, `true` or `false` |
| `ai` | Where AI actions go: `chatgpt`, `claude` or `perplexity` |
| `clipboard` | `maxItems` to keep, and `pasteOnSelect` |

Action types: `hotkey` (`"cmd+shift+4"`), `media` (`play`, `next`, `previous`, `volumeUp`, `volumeDown`, `mute`), `open` (an app name, an app path or a folder), `url`, `command` (a shell command), `ask` (prompt + selected text to your AI site), `clipboard`, `ring`, `none`.

- **In code:** the ready-made actions offered in Customize Ring are the `Presets` list in `Sources/Config.swift`; new action types go in `AppController.run` in `Sources/App.swift`. See [docs/how-it-works.md](docs/how-it-works.md).

## Testing

```bash
./build.sh --test                                              # self-test with both example files
build/Halo.app/Contents/MacOS/Halo --selftest --config ~/.config/halo/config.json   # check your own settings
build/Halo.app/Contents/MacOS/Halo --snapshot snapshots        # render preview images
```

The self-test covers shortcut parsing, ring geometry, settings compatibility, every ready-made action, the clipboard store (on a private pasteboard) and, with `--config`, every action in a settings file.

## Privacy

- Clipboard history stays on your Mac in `~/Library/Application Support/Halo` (readable only by you). Items marked concealed or transient by password managers are never stored. Clear it from the menu bar.
- AI actions send the selected text to the AI site you chose, only when you pick one of them.
- Nothing else leaves your Mac. The log is `~/Library/Logs/Halo.log`.

## Before you share a copy

- Run `./scripts/scan-secrets.sh`: it flags emails, home-folder paths, API keys, document IDs, webhooks and long IDs.
- Keep your own `config.json` out of the repo (it is in `.gitignore`); share a cleaned copy based on the example instead.
- Never commit the signing certificate or its key; the script keeps them in your keychain only.

## Uninstall

Quit Halo from its menu, then delete `/Applications/Halo.app`, `~/.config/halo` and `~/Library/Application Support/Halo`. Remove the certificate in Keychain Access → login → My Certificates → *Halo Local Signing*.

## Licence

MIT, see [LICENSE](LICENSE).
