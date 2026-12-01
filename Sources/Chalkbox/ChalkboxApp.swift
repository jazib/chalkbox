import AppKit
import ChalkboxCore
import KeyboardShortcuts

@main
enum ChalkboxMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AppModel()
    private var statusItem: NSStatusItem!
    private var shortcuts: ShortcutManager!
    private lazy var editor = EditorController(model: model)
    private lazy var picker = PickerController(model: model)
    private lazy var settings = SettingsWindowController(model: model, editor: editor)
    private lazy var dragSnap = DragSnapController(model: model)
    private var trustTimer: Timer?
    /// Captured when the menu opens, before any of our UI could take focus.
    private var menuTargetWindow: AXUIElement?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "ChalkboxStatusItem"
        statusItem.isVisible = true
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        shortcuts = ShortcutManager(
            model: model,
            onPicker: { [weak self] in self?.picker.toggle() },
            onEditor: { [weak self] in self?.editor.toggle() }
        )
        model.onChange = { [weak self] in self?.shortcuts.sync() }
        shortcuts.sync()
        dragSnap.start()
        LaunchAtLogin.applyDefaultOnce()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.editor.screensChanged() }
        }

        refreshTrust()
        GettingStarted.applyDefault(firstRun: model.didSeed)
        if !model.isTrusted || model.didSeed {
            settings.show()
        }
        if !model.isTrusted {
            Accessibility.prompt()
            watchForTrust()
        }
    }

    /// Opening the app while it is already running (Finder, Spotlight, `open`) shows Settings,
    /// since a menu-bar-only app otherwise gives no visible response.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return true
    }

    // MARK: Accessibility

    private func refreshTrust() {
        model.isTrusted = Accessibility.isTrusted
        let symbol = model.isTrusted ? "rectangle.split.3x1" : "exclamationmark.triangle"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Chalkbox")
        image?.isTemplate = true
        statusItem.button?.image = image
    }

    private func watchForTrust() {
        trustTimer?.invalidate()
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshTrust()
                if self.model.isTrusted {
                    self.trustTimer?.invalidate()
                    self.trustTimer = nil
                }
            }
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshTrust()
        menuTargetWindow = Accessibility.focusedWindow()
        menu.removeAllItems()

        if model.isTrusted {
            menu.addItem(disabled: "Accessibility: granted")
        } else {
            menu.addItem(disabled: "Accessibility: NOT granted")
            menu.addItem(action("Grant Accessibility Access…", #selector(grantAccess)))
        }
        if let error = model.storeError {
            menu.addItem(disabled: "⚠️ \(error)")
        }
        menu.addItem(.separator())

        let windowScreen = menuTargetWindow?.axFrame.flatMap(NSScreen.bestScreen(forAX:))
        let boxes = model.config.activeBoxes.filter { $0.display.isConnected }
        if boxes.isEmpty {
            menu.addItem(disabled: "No boxes yet — use Edit Boxes…")
        } else {
            menu.addItem(disabled: "Move window to")
            for box in boxes {
                var title = box.name
                if case .specific = box.display,
                   let screen = box.display.targetScreen(windowScreen: windowScreen),
                   screen != windowScreen
                {
                    title += " (\(screen.localizedName))"
                }
                let item = action(title, #selector(applyBox(_:)))
                item.representedObject = box.id
                item.indentationLevel = 1
                item.setShortcut(box.shortcut?.shortcut)
                item.isEnabled = model.isTrusted
                menu.addItem(item)
            }
        }
        let restore = action("Restore Previous Size", #selector(restoreWindow))
        restore.setShortcut(model.config.restoreShortcut?.shortcut)
        restore.isEnabled = model.isTrusted && model.canRestore(menuTargetWindow)
        menu.addItem(restore)
        menu.addItem(.separator())

        if !model.config.sets.isEmpty {
            let sets = NSMenuItem(title: "Box Set", action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            for set in model.config.sets {
                let item = action(set.name, #selector(activateSet(_:)))
                item.representedObject = set.id
                item.state = set.id == model.config.activeSetID ? .on : .off
                submenu.addItem(item)
            }
            if model.config.sets.count > 1 {
                submenu.addItem(.separator())
                let next = action("Next Set", #selector(nextSet))
                next.setShortcut(model.config.nextSetShortcut?.shortcut)
                submenu.addItem(next)
            }
            sets.submenu = submenu
            menu.addItem(sets)
        }
        let edit = action("Edit Boxes…", #selector(openEditor))
        edit.setShortcut(model.config.editorShortcut?.shortcut)
        menu.addItem(edit)
        let pick = action("Show Picker", #selector(openPicker))
        pick.setShortcut(model.config.pickerShortcut?.shortcut)
        pick.isEnabled = model.isTrusted
        menu.addItem(pick)
        menu.addItem(action("Settings…", #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(action("Reload boxes.json", #selector(reload)))
        menu.addItem(action("Show boxes.json in Finder", #selector(revealStore)))
        menu.addItem(.separator())
        menu.addItem(action("Quit Chalkbox", #selector(quit), key: "q"))
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func grantAccess() {
        Accessibility.prompt()
        Accessibility.openSystemSettings()
        watchForTrust()
    }

    @objc private func applyBox(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let box = model.box(id) else { return }
        model.apply(box, to: menuTargetWindow)
    }

    @objc private func restoreWindow() { model.restore(menuTargetWindow) }
    @objc private func activateSet(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.activateSet(id)
    }

    @objc private func nextSet() { model.activateNextSet() }
    @objc private func openEditor() { editor.show() }
    @objc private func openPicker() { picker.show(for: menuTargetWindow) }
    @objc private func openSettings() { settings.show() }
    @objc private func reload() { model.reload() }

    @objc private func revealStore() {
        NSWorkspace.shared.activateFileViewerSelecting([model.store.url])
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

private extension NSMenu {
    func addItem(disabled title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        addItem(item)
    }
}
