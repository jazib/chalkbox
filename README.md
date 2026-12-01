# Chalkbox

A menu-bar window manager for macOS where the layout is yours: draw rectangles ("boxes") on a
screen, give each one a shortcut, and send the focused window into a box with one keystroke, a
click, or a drag.

Chalkbox makes no network requests. There is no telemetry, no update check and no account.

## Features

- **Box editor.** A full-screen overlay with a grid on every connected display. Drag to draw a
  box, drag its body to move it, drag an edge or corner to resize it. Every edit snaps to the grid.
- **A shortcut per box.** Assign a global shortcut to any box in Settings.
- **Picker.** One hotkey shows every box for the current screen, numbered. Press the number or
  click a tile.
- **Drag to snap.** Hold ⇧ Shift while dragging a window; the boxes appear and the one under the
  cursor highlights. Let go to snap. Release ⇧ first, or press Esc, to cancel.
- **Restore previous size.** One shortcut or menu item puts a window back where it was before
  Chalkbox moved it.
- **Presets.** Add halves, thirds, two-thirds, quarters, full screen or a centred half from
  Settings without drawing them. A first launch starts with a set that fits your display.
- **Box sets.** Keep separate layouts, such as "Coding" and "Meeting", and switch between them
  from the menu or with a shortcut. Two sets can reuse the same shortcuts.
- **Multi-monitor.** A box belongs to one display or to "any display".
- **Launch at login.** On by default; toggle it in Settings → Startup.
- **Plain JSON config** at `~/Library/Application Support/Chalkbox/boxes.json`. Boxes are stored as
  fractions of the screen, so they survive resolution changes. Settings → Storage has Export and
  Import for moving a layout to another Mac or sharing it.

## Requirements

- macOS 14 or later
- Xcode with Swift 6.2 or later (to build)

## Build and install

There is no prebuilt download. Build it from source:

```sh
git clone https://github.com/jazib/chalkbox.git
cd chalkbox
scripts/build-app.sh
```

The script builds a release `Chalkbox.app`, signs it, installs it to `~/Applications` and launches
it. On first launch macOS asks for the Accessibility permission, which Chalkbox needs to move
windows.

### Keep the Accessibility grant across rebuilds

By default the script signs ad-hoc, and macOS then forgets the Accessibility grant every time you
rebuild. To avoid that, create a self-signed code-signing certificate once:

1. Keychain Access → Certificate Assistant → Create a Certificate…
2. Name: `Chalkbox Dev`, Certificate Type: Code Signing.

The script uses that identity when it exists. Set `CHALKBOX_SIGN_IDENTITY` to use a different one.
If the grant gets stuck: `tccutil reset Accessibility io.github.jazib.chalkbox`.

## Editor keys

| Action | Key |
|---|---|
| Draw a box | drag on empty space |
| Move / resize | drag the body / an edge or corner |
| Move one cell | arrows |
| Resize one cell | ⇧ arrows |
| Rename | double-click, or Return |
| Next box | Tab |
| Delete | ⌫ |
| Undo / redo | ⌘Z / ⇧⌘Z |
| Hide toolbar | H |
| Close | Esc, ⌘W or Done |

## Security and privacy

Chalkbox needs the Accessibility permission, which lets an app read and move every window. For that
reason it has no network code at all, and the only data it stores is `boxes.json` (box geometry,
names and shortcuts) and its own macOS preferences. It cannot be distributed through the Mac App Store, because
the Accessibility API does not work in the App Store sandbox.

## Development

```sh
swift build
swift test
swift scripts/make-icon.swift   # regenerate Resources/AppIcon.icns after changing the artwork
```

The pure layout logic lives in `ChalkboxCore` and is unit-tested; the AppKit app is in `Chalkbox`.
Design notes, known macOS pitfalls and the decision log are in [docs/DESIGN.md](docs/DESIGN.md).

## Acknowledgements

- Inspired by [Lasso](https://www.thelasso.app/). Chalkbox is an independent implementation and
  shares no code or assets with it.
- Global shortcuts and the recorder UI come from
  [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) (MIT).

## License

[MIT](LICENSE)
