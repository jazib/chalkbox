import AppKit
import ChalkboxCore
import Observation
import os

let log = Logger(subsystem: "io.github.jazib.chalkbox", category: "app")

/// Single owner of the config. Every change goes through `update`, which saves and re-registers
/// shortcuts.
@Observable
@MainActor
final class AppModel {
    private(set) var config: BoxesConfig
    /// Set when boxes.json can't be read or written. While a load error is set, saving is
    /// disabled so a hand-edited file with a typo is never overwritten.
    private(set) var storeError: String?
    private var loadFailed = false
    /// True when this launch created boxes.json, i.e. it is the first run on this Mac.
    private(set) var didSeed = false
    @ObservationIgnored private var history = SnapHistory<AXUIElement>()
    var isTrusted = Accessibility.isTrusted

    let store: BoxStore
    @ObservationIgnored var onChange: (() -> Void)?

    init(store: BoxStore = BoxStore(url: BoxStore.defaultURL)) {
        self.store = store
        self.config = BoxesConfig()
        reload()
    }

    var grid: BoxGrid { BoxGrid(columns: config.gridColumns, rows: config.gridRows) }

    func reload() {
        do {
            if let loaded = try store.load() {
                config = loaded
            } else {
                config = .seed(aspectRatio: Self.mainAspectRatio)
                try store.save(config)
                didSeed = true
            }
            storeError = nil
            loadFailed = false
        } catch {
            storeError = String(describing: error)
            loadFailed = true
            log.error("load failed: \(String(describing: error), privacy: .public)")
        }
        onChange?()
    }

    func update(_ mutate: (inout BoxesConfig) -> Void) {
        var next = config
        mutate(&next)
        guard next != config else { return }
        config = next
        save()
        onChange?()
    }

    /// Width / height of the display with the menu bar.
    private static var mainAspectRatio: Double {
        guard let frame = NSScreen.primary?.frame, frame.height > 0 else { return 1.6 }
        return frame.width / frame.height
    }

    // MARK: Import / export

    func exportConfig(to url: URL) throws {
        try BoxStore(url: url).save(config)
    }

    /// Reads and validates a layout file without applying it.
    func readConfig(at url: URL) throws -> BoxesConfig {
        guard let imported = try BoxStore(url: url).load() else {
            throw CocoaError(.fileNoSuchFile)
        }
        return imported
    }

    /// Replaces the whole config. The file being replaced is kept next to it as `boxes.json.bak`.
    func replaceConfig(with imported: BoxesConfig) {
        let backup = store.url.appendingPathExtension("bak")
        if store.exists {
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: store.url, to: backup)
        }
        config = imported
        loadFailed = false
        save()
        onChange?()
    }

    private func save() {
        guard !loadFailed else { return }
        do {
            try store.save(config)
            storeError = nil
        } catch {
            storeError = "Could not save boxes.json: \(error.localizedDescription)"
        }
    }

    // MARK: Box helpers

    func box(_ id: UUID) -> Box? { config.boxes.first { $0.id == id } }

    func updateBox(_ id: UUID, _ mutate: (inout Box) -> Void) {
        update { config in
            guard let i = config.boxes.firstIndex(where: { $0.id == id }) else { return }
            mutate(&config.boxes[i])
        }
    }

    func deleteBox(_ id: UUID) {
        update { $0.boxes.removeAll { $0.id == id } }
    }

    /// Boxes that show on `screen`: active ones for any display plus active ones pinned to it.
    func boxes(on screen: NSScreen) -> [Box] {
        config.activeBoxes.filter { $0.display.matches(screen) }
    }

    func nextBoxName() -> String {
        let names = Set(config.boxes.map(\.name))
        var n = config.boxes.count + 1
        while names.contains("Box \(n)") { n += 1 }
        return "Box \(n)"
    }

    // MARK: Box sets

    func activateSet(_ id: UUID) {
        guard config.activeSetID != id else { return }
        update { $0.activeSet = id }
        announceActiveSet()
    }

    func activateNextSet() {
        var switched = false
        update { switched = $0.activateNextSet() != nil }
        if switched { announceActiveSet() } else { NSSound.beep() }
    }

    private func announceActiveSet() {
        if let name = config.activeSetName { Toast.show(name, symbol: "rectangle.3.group") }
    }

    // MARK: Applying

    /// `origin` is where the window was before the user started moving it, when the caller knows
    /// better than the window's current frame (drag-to-snap). It is what a later restore returns to.
    func apply(_ box: Box, to window: AXUIElement? = nil, from origin: CGRect? = nil) {
        guard let window = window ?? Accessibility.focusedWindow() else {
            NSSound.beep()
            return
        }
        let before = origin ?? window.axFrame
        let wasFullScreen = WindowMover.isFullScreen(window)
        switch WindowMover.apply(box, to: window, gap: config.gap) {
        case .success(let target):
            // A full-screen frame is not worth restoring to, so it is not recorded.
            if let before, !wasFullScreen {
                // Read the frame back: apps may clamp or round the size they were asked for.
                history.recordSnap(window, from: before, to: window.axFrame ?? target)
            }
        case .failure(let failure):
            log.error("apply \(box.name, privacy: .public) failed: \(failure.description, privacy: .public)")
            NSSound.beep()
        }
    }

    // MARK: Restoring

    /// Whether `window` was moved into a box by Chalkbox and can be put back.
    func canRestore(_ window: AXUIElement?) -> Bool {
        guard let window else { return false }
        return history.original(for: window) != nil
    }

    /// Puts the window back to the frame it had before it was first moved into a box.
    func restore(_ window: AXUIElement? = nil) {
        guard Accessibility.isTrusted,
              let window = window ?? Accessibility.focusedWindow(),
              let frame = history.takeOriginal(for: window)
        else {
            NSSound.beep()
            return
        }
        WindowMover.place(window, at: frame)
    }
}
