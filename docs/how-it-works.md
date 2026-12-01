# How Halo works

A step-by-step walk through what happens from launch to a finished action. File names point into `Sources/`.

## 1. Launch

`main.swift` starts an `NSApplication` with the *accessory* activation policy: no Dock icon, just a menu bar item. Two extra modes skip the app entirely: `--selftest` runs the checks in `Checks.swift`, and `--snapshot <folder>` renders the ring and clipboard list to PNG files.

`AppController` (`App.swift`) then:

1. loads the settings file (`ConfigStore` in `Config.swift`), writing the defaults on first run;
2. opens the clipboard store and starts watching the clipboard;
3. adds the ◎ menu bar item;
4. asks for Accessibility permission and, once granted, starts the event tap.

## 2. Listening to the mouse and keyboard

`EventTap.swift` installs a Core Graphics *session event tap* at the head of the queue. It sees every button press, release and key press system-wide before apps do, and can swallow an event by returning `nil`.

Events Halo sends itself carry a marker in `eventSourceUserData`, so the tap lets them through untouched. If macOS disables the tap (for example after a slow callback), the tap turns itself back on.

## 3. Deciding what an event means

`AppController.handle` routes each event in this order:

1. **Releases** of buttons Halo swallowed are swallowed too, so apps never see half a click. A release of the button that opened the ring tells the ring the button was let go.
2. **If the clipboard list is open**, it gets the event: clicks pick or close, keys search and navigate.
3. **If the ring is open**, it gets the event: a click selects, Esc or right-click closes.
4. **Otherwise** the button number or shortcut is looked up in the settings, and the matching action runs on the next turn of the main loop.

## 4. The Actions Ring

`ActionsRing.swift` shows a borderless, non-activating panel centred on the pointer (moved inward near screen edges). Because the panel never becomes key, the app you were using keeps focus and receives any shortcut the ring sends.

While the ring is open, a 90 Hz timer reads the pointer position:

- inside the small centre circle → the **×** is highlighted and nothing is selected;
- anywhere else → the **direction** from the centre picks the nearest of the eight slots (`RingView.index(forAngle:)`), so distance doesn't matter.

Releasing the trigger button after 0.2 s selects the highlighted bubble (or cancels on the ×). A quicker tap leaves the ring open for an ordinary click.

`RingView` draws everything itself: eight bubbles on a circle, an SF Symbol or the app's own icon, optional name cards placed just outside each bubble along its direction, and the cancel button. Colours follow light or dark mode.

## 5. Running an action

`AppController.run` turns an `Action` into work:

| Type | What happens |
|---|---|
| `hotkey` | `Keys.parse` turns `"ctrl+cmd+shift+4"` into a key code and modifier flags; `Keys.post` sends key-down and key-up events |
| `media` | a system-defined media-key event (play, next, volume…) |
| `open` | an app by name or path, or a folder, through `NSWorkspace` |
| `url` | opens in the default browser |
| `command` | runs through `/bin/zsh -c` |
| `ask` | sends Cmd+C, waits 0.3 s, reads the clipboard if it changed, and opens the AI site with the prompt and text URL-encoded |
| `clipboard` | opens the clipboard list |
| `ring` | opens the ring |

## 6. Clipboard history

`ClipboardStore` (`Clipboard.swift`) checks the pasteboard's change counter twice a second. When it changes:

1. anything marked concealed, transient or auto-generated (the nspasteboard.org conventions password managers use) is ignored;
2. copied files are stored as paths, text as text, images as PNG files named by their SHA-256 hash;
3. a repeat of an existing item moves it to the top instead of adding a copy;
4. the list is trimmed to `maxItems` and saved as JSON with owner-only permissions.

`ClipboardPicker` shows the list in a non-activating panel at the pointer. The event tap feeds it keys (typing filters, arrows move, Return pastes, Cmd+Backspace removes), and a timer selects the row under the pointer. Picking an item puts it back on the clipboard and sends Cmd+V to the app underneath.

## 7. Customize Ring

`RingEditor.swift` opens an ordinary window with the same `RingView`. Clicking a bubble shows a menu built from `Presets.all`, plus *Choose Another App…*, *Web Page…* and *Keyboard Shortcut…*. Every change is written straight to the settings file and reloaded.

## 8. Signing and permission

macOS remembers Accessibility permission per code signature. An ad-hoc signature changes with every build, so the permission would be lost each time. `scripts/make-signing-cert.sh` creates a self-signed certificate in the login keychain; `build.sh` signs with it when present, which gives every build the same designated requirement.

## 9. Self-test

`--selftest` checks shortcut parsing, ring geometry, settings compatibility (older files without newer keys still load), every ready-made action's icon, app and shortcut, and the clipboard store on a private pasteboard in a temporary folder. With `--config <file>` it also checks that every action in that settings file can run on this Mac.
