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
                config = .seed
                try store.save(config)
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

    /// Boxes that show on `screen`: those for any display plus those pinned to it.
    func boxes(on screen: NSScreen) -> [Box] {
        config.boxes.filter { $0.display.matches(screen) }
    }

    func nextBoxName() -> String {
        let names = Set(config.boxes.map(\.name))
        var n = config.boxes.count + 1
        while names.contains("Box \(n)") { n += 1 }
        return "Box \(n)"
    }

    // MARK: Applying

    func apply(_ box: Box, to window: AXUIElement? = nil) {
        guard let window = window ?? Accessibility.focusedWindow() else {
            NSSound.beep()
            return
        }
        if case .failure(let failure) = WindowMover.apply(box, to: window, gap: config.gap) {
            log.error("apply \(box.name, privacy: .public) failed: \(failure.description, privacy: .public)")
            NSSound.beep()
        }
    }
}
