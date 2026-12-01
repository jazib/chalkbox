# Design notes

The original build brief for Chalkbox: scope, data model, architecture, pitfalls, milestones and the
decisions made along the way. The user-facing overview is in the [README](../README.md).

---

## Scope

### In (MVP)
1. **Accessibility permission onboarding.** Detect `AXIsProcessTrusted()`. If it is false, prompt
   and show the status in the menu bar menu.
2. **Box editor.** A full-screen translucent overlay on the chosen display with a grid. Drag to draw
   a box. Click to select it. Drag its edges or corners to resize, drag its body to move, and press
   Delete to remove it. Every edit snaps to the grid.
3. **Apply a box** to the focused window from:
   - a global shortcut per box
   - a **picker overlay**: one hotkey shows every box on the focused window's screen, numbered;
     click one or press its number. Esc cancels.
4. **Persistence.** Boxes live in a JSON file. Import/export means copying that file.
5. **Multi-monitor.** Each box belongs to a display, or to "any display" (applied to the screen the
   window is on).

### Stretch (only after the MVP is in daily use)
- ~~Drag-to-snap~~: built as M6, see D14–D17.
- ~~Restore previous size, presets, import/export, first-run checklist, app icon~~: built, see D19–D24.
- Move/resize the window under the cursor with modifier + mouse (Lasso's "modifier keys" feature).
- ~~Box sets~~: built, see D25–D28.
- ~~Launch at login~~: built, see D18.

### Out
iCloud sync, licensing, Sentry/Firebase, Rectangle/Magnet import, localisation, App Store
sandboxing. The Accessibility API does not work in the sandbox, which is why Lasso isn't on the
App Store either.

---

## Data model

```swift
struct Box: Codable, Identifiable {
    var id: UUID
    var name: String
    var rect: UnitRect        // fractions 0...1 of the screen's visibleFrame, origin TOP-LEFT
    var display: DisplayRef   // JSON: "any", or the display UUID string to pin it to one monitor
    var shortcut: KeyCombo?   // Carbon keyCode + modifiers; KeyboardShortcuts name is "box-<uuid>"
    var set: UUID?            // box set it belongs to; nil = every set (D25)
}

struct UnitRect: Codable { var x, y, w, h: Double }

struct BoxesConfig: Codable {
    var version: Int = 1
    var gridColumns: Int = 12
    var gridRows: Int = 12
    var gap: Double = 0       // points between window edge and box edge
    var pickerShortcut: KeyCombo?
    var editorShortcut: KeyCombo?
    var boxes: [Box]
}
```

- Store fractions, not points. A box then survives resolution changes and works on any display.
- `DisplayRef.specific` should key on something stable, such as
  `CGDisplayCreateUUIDFromDisplayID`, not `CGDirectDisplayID`. Display IDs can change across
  reboots and when monitors are reconnected.
- File location: `~/Library/Application Support/Chalkbox/boxes.json`. Write it atomically.

---

## Architecture

```
Package.swift                 Swift 6.2, macOS 14+, SPM only (no .xcodeproj)
Sources/
  ChalkboxCore/                  pure logic, no AppKit window APIs, fully unit-tested
    Box.swift                 model + Codable
    Geometry.swift            UnitRect <-> screen rect, grid snapping, AX <-> Cocoa coordinate flip
    BoxStore.swift            load/save JSON, migrations by `version`
  Chalkbox/                      the app
    ChalkboxApp.swift            @main, NSApplication with an LSUIElement menu bar item
    Accessibility.swift       trust check/prompt, focused-window lookup
    WindowMover.swift         set a window's frame via AXUIElement
    EditorOverlay/            borderless NSPanel per screen + SwiftUI/AppKit drawing
    PickerOverlay/            numbered boxes overlay
    Settings/                 box list, rename, shortcut recorder, grid size
Tests/ChalkboxCoreTests/         Swift Testing
scripts/
  build-app.sh                xcodebuild (on Package.swift) → assemble Chalkbox.app → codesign → install
```

Dependency: [`sindresorhus/KeyboardShortcuts`](https://github.com/sindresorhus/KeyboardShortcuts)
(MIT). It handles global hotkeys, the recorder UI, and dynamic names
(`KeyboardShortcuts.Name("box-\(id)")`), and it needs no extra permissions. Avoid any other
dependencies.

---

## Known pitfalls (read before writing code)

| Pitfall | What to do |
|---|---|
| **Coordinate systems.** AX uses a top-left origin on the *primary* screen. `NSScreen.frame` uses a bottom-left origin. | Convert with `axY = NSScreen.screens[0].frame.maxY - cocoaRect.maxY`. Put this in `Geometry.swift` and unit-test it with multi-screen layouts, including a monitor *above* or *left of* the primary. |
| **Window resize ordering.** Moving to a different-sized display can clamp the size. | Set size → position → size, the same approach Rectangle uses. |
| **`AXEnhancedUserInterface`.** Some apps (Chromium/Electron when VoiceOver-style AX is on) animate or ignore resizes. | Set it to false on the app element before moving, then restore it. |
| **Use `visibleFrame`, not `frame`.** | Boxes must respect the menu bar and Dock. |
| **Accessibility grant resets on rebuild.** With ad-hoc signing the code hash changes on every build, so TCC forgets the grant. | Create a self-signed code-signing certificate once (Keychain Access → Certificate Assistant → Create a Certificate → type "Code Signing", name `Chalkbox Dev`) and have `build-app.sh` run `codesign --force --deep -s "Chalkbox Dev"`. If it gets stuck: `tccutil reset Accessibility io.github.jazib.chalkbox`. |
| **The overlay must not steal focus from the target window.** | Capture the focused `AXUIElement` *before* showing any overlay. Use a non-activating `NSPanel` (`.nonactivatingPanel`, `level = .screenSaver`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`). |
| **Swift 6 strict concurrency.** | Mark AppKit-facing types `@MainActor`. Keep `ChalkboxCore` free of global mutable state. |
| **App bundle from SPM.** | `Info.plist` needs `CFBundleIdentifier=io.github.jazib.chalkbox`, `LSUIElement=true`, `NSAccessibilityUsageDescription`. Copy it in `build-app.sh`. Install to `~/Applications/Chalkbox.app`. |

---

## Milestones

Each one ends with something runnable and a manual check.

| # | Build | Done when |
|---|---|---|
| M0 | SPM skeleton, `build-app.sh`, signing, menu-bar icon, Accessibility status/prompt | App launches from `~/Applications`, shows trusted status, and keeps the grant across two rebuilds |
| M1 | `Geometry` + `WindowMover`; menu item "Left half (test)" | Focused window snaps to the left half on **each** connected display; `swift test` passes the geometry tests |
| M2 | `BoxStore` + model; seed two boxes in JSON by hand; menu lists boxes, clicking applies | Editing the JSON and restarting changes behaviour |
| M3 | **Box editor overlay**: grid, draw, select, move, resize, delete, rename; saves to store | Draw three boxes on the main display and one on the second; they survive restart. **This is the core milestone. Spend the polish here.** |
| M4 | Settings window: box list + `KeyboardShortcuts.Recorder` per box + grid size | Assigned shortcuts move the focused window into the right box from any app |
| M5 | Picker overlay (global hotkey, numbered boxes, click/number/Esc) | Picker opens over a full-screen-space app, and picking a box moves the *original* window |
| M6+ | Stretch items, one at a time | — |

---

## Decisions (2026-11-06)

| # | Decision |
|---|---|
| D1 | Shortcuts live in `boxes.json` (`Box.shortcut`, `pickerShortcut`, `editorShortcut`) and are mirrored into KeyboardShortcuts on load, so copying the file carries them. |
| D2 | The editor opens on every connected screen at once. Esc (with nothing selected), ⌘W or Done closes it. |
| D3 | A newly drawn box is pinned to the display it was drawn on. The editor toolbar switches it to "Any display". |
| D4 | Rename: double-click a box, or select it and press Return, to get an inline field. |
| D5 | Boxes may overlap. A click selects the smallest box under the cursor. |
| D6 | Picker: keys 1–9, then 0, pick the first ten boxes. Beyond that, use click or arrows + Return. The picker shows tiles (a mini screen per box) because full-size overlapping boxes are unreadable. The picker hotkey starts unset. |
| D7 | `gap` insets every side of the window. |
| D8 | Changing the grid doesn't move existing boxes; they snap on their next edit. |
| D9 | Boxes pinned to a disconnected display are hidden from the menu and picker but kept in the file. |
| D10 | If `boxes.json` fails to parse, the app shows the error and stops saving until it is fixed and reloaded. A typo never gets overwritten. |
| D11 | The `.app` is built with `xcodebuild -scheme Chalkbox` on the package, not `swift build`. The SwiftPM CLI resource accessor looks for `KeyboardShortcuts_KeyboardShortcuts.bundle` at the `.app` root, which codesign rejects. Use `swift build` / `swift test` for day-to-day work. |
| D12 | The seed layout targets an ultrawide main display: thirds, two-thirds and a centred half, all on "any display". |
| D14 | **Drag-to-snap (M6).** Hold ⇧ Shift while dragging a window. The boxes on the screen under the cursor appear, and the target box highlights. Let go to snap the window into it. Release ⇧ before letting go, or press Esc, to cancel and keep a normal move. On by default; toggle in Settings (`dragSnapEnabled`). |
| D15 | Drag-to-snap target: of the boxes containing the cursor, the one whose centre is nearest the cursor (measured in points), so every overlapping box is reachable. If there's no box under the cursor, nothing snaps. |
| D16 | A drag counts as a window drag only once the window under the cursor actually changes position. Text selection, file drags and window resizes never trigger it. Detection uses a passive global event monitor (no event tap), covered by the existing Accessibility grant. |
| D17 | macOS's own tiling (System Settings → Desktop & Dock → Windows) is left as the user configures it. Chalkbox doesn't change system settings. |
| D18 | **Launch at login.** Chalkbox registers itself as a login item (`SMAppService.mainApp`) the first time it runs, and starts silently in the menu bar at login. Toggle in Settings → Startup, or in System Settings → General → Login Items. macOS owns the state; it is not stored in `boxes.json`. |

## Decisions (2026-12-01)

| # | Decision |
|---|---|
| D19 | **Restore previous size.** Chalkbox remembers the frame a window had before it was first moved into a box, and "Restore Previous Size" (menu item, optional global shortcut `restoreShortcut`) puts it back. Moving box → box keeps the frame from before the first box. If the window was moved by hand in between, the hand-placed frame becomes the one to restore. History is in memory only (up to 256 windows) and is empty after a relaunch. Full-screen frames are not recorded. |
| D20 | **Presets.** Settings → Boxes → Add Preset appends halves, thirds, two-thirds, quarters, full screen or a centred half as "any display" boxes. A preset box is skipped when an "any display" box with the same rectangle already exists. |
| D21 | **Seed layout depends on the display.** Supersedes D12. On first launch, a main display with width / height ≥ 2 gets thirds, two-thirds and a centred half; any other display gets halves, full screen and quarters. |
| D22 | **Getting-started checklist.** A first launch (one that creates `boxes.json`) opens Settings with a checklist: grant Accessibility, try drag-to-snap, open the editor, set shortcuts. It stays until hidden. The hidden flag is a macOS preference, not part of `boxes.json`. Installs that already had a layout never see it. |
| D23 | **Import / export.** Settings → Storage. Export writes the current config as JSON. Import validates the file, asks for confirmation, backs up the current file next to it, then replaces the whole config (boxes, sets, shortcuts, grid). The backup is `boxes.json.bak`, or `boxes.unreadable-<timestamp>.json` when the current file failed to load, so a hand edit is never lost to a second import. If the backup fails, nothing is replaced. Export is refused while the current file is unreadable, and never writes over the live file. It warns when imported boxes are pinned to displays this Mac doesn't have. |
| D24 | **App icon** is generated by `scripts/make-icon.swift` into `Resources/AppIcon.icns`, which is committed. |
| D25 | **Box sets.** `sets` is a list of `{id, name}`; each box has an optional `set` id; `activeSet` is the set in use. A box with no `set` belongs to every set. With no sets defined, every box is active, so existing files behave as before. All three fields are optional in the JSON and `version` stays 1. |
| D26 | Only active boxes appear in the menu, picker, drag-to-snap and editor. A box drawn in the editor, or added from a preset, joins the active set. Shortcuts of inactive boxes stay registered but do nothing, so two sets can use the same keys for different boxes. |
| D27 | Creating the first set moves the existing boxes into a set named "Default", so the new set starts empty. Deleting a set keeps its boxes and makes them part of every set. |
| D29 | When several active boxes hold the same shortcut (possible after deleting a set or moving a box to every set), only the first one in the list responds. |
| D30 | Switching sets while the editor is open clears the selection and the undo history, since both refer to boxes that are no longer shown. |
| D31 | Restore keeps the window where it is and only restores the size when the original position is no longer on any connected display. |
| D28 | Switch sets from the menu (Box Set), Settings, the editor toolbar, or the `nextSetShortcut`, which cycles and shows the new set's name on screen for about a second. The editor toolbar uses a segmented control because a pop-up menu would open underneath the full-screen panel. |

Editor keys: drag empty space = draw · drag a box = move · drag an edge/corner = resize ·
arrows = move one cell · ⇧ arrows = resize · Tab = next box · ⌫ = delete · ⌘Z / ⇧⌘Z = undo/redo ·
H = hide toolbar.


## Security and privacy

- The Accessibility permission lets this app read and move every window, so the app makes **no
  network requests at all**: no analytics, no update checks, no crash reporting.
- `boxes.json` holds only geometry, names and shortcuts.
- No Apple Developer account is needed to build and run it; self-signed local signing is enough.
