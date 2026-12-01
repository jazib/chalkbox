import AppKit
import ChalkboxCore
import Observation
import SwiftUI

@Observable
@MainActor
final class EditorState {
    var selection: UUID?
    var renaming: UUID?
    var isDragging = false
    var hudHidden = false
    @ObservationIgnored var undoStack: [[Box]] = []
    @ObservationIgnored var redoStack: [[Box]] = []
}

/// Full-screen box editor: one overlay panel per connected screen.
@MainActor
final class EditorController {
    let model: AppModel
    let state = EditorState()
    private var panels: [OverlayPanel] = []
    private var canvases: [EditorCanvasView] = []
    /// The set the undo history and selection belong to.
    private var shownSet: UUID?

    init(model: AppModel) {
        self.model = model
    }

    var isVisible: Bool { !panels.isEmpty }

    func toggle() { isVisible ? hide() : show() }

    func show() {
        if !isVisible {
            shownSet = model.config.activeSetID
            build()
        }
        focusPanelUnderMouse()
    }

    func hide() {
        canvases.forEach { $0.endRename(commit: true) }
        for panel in panels {
            panel.onResignKey = nil
            panel.orderOut(nil)
            panel.close()
        }
        panels = []
        canvases = []
        state.selection = nil
        state.renaming = nil
        state.undoStack = []
        state.redoStack = []
    }

    func screensChanged() {
        guard isVisible else { return }
        hide()
        show()
    }

    private func build() {
        for screen in NSScreen.screens {
            let info = ScreenInfo(screen)
            let panel = OverlayPanel(screen: screen)
            let canvas = EditorCanvasView(screen: info, controller: self)
            canvas.frame = CGRect(origin: .zero, size: screen.frame.size)
            panel.contentView = canvas
            panel.initialFirstResponder = canvas
            panel.keyHandler = { [weak self, weak panel, weak canvas] event in
                guard let self, let panel, let canvas else { return false }
                if panel.firstResponder is NSText { return false }
                return self.handleKey(event, canvas: canvas)
            }
            panel.orderFrontRegardless()
            panels.append(panel)
            canvases.append(canvas)
        }
        observe()
    }

    private func focusPanelUnderMouse() {
        let target = NSScreen.underMouse
        let index = panels.firstIndex { $0.screen == target } ?? 0
        guard panels.indices.contains(index) else { return }
        panels[index].makeKeyAndOrderFront(nil)
        panels[index].makeFirstResponder(canvases[index])
    }

    /// Redraw every canvas whenever the config or the selection changes.
    private func observe() {
        withObservationTracking {
            _ = model.config
            _ = state.selection
            _ = state.isDragging
            _ = state.hudHidden
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isVisible else { return }
                self.activeSetMayHaveChanged()
                self.canvases.forEach { $0.refresh() }
                self.observe()
            }
        }
    }

    // MARK: Edits (all undoable)

    func commit(_ mutate: (inout [Box]) -> Void) {
        let before = model.config.boxes
        var after = before
        mutate(&after)
        guard after != before else { return }
        state.undoStack.append(before)
        state.redoStack.removeAll()
        model.update { $0.boxes = after }
    }

    func setRect(_ id: UUID, _ rect: UnitRect) {
        commit { boxes in
            if let i = boxes.firstIndex(where: { $0.id == id }) { boxes[i].rect = rect }
        }
    }

    func addBox(rect: UnitRect, on screen: ScreenInfo) {
        let box = Box(
            name: model.nextBoxName(),
            rect: rect,
            display: screen.uuid.map(DisplayRef.specific) ?? .any,
            set: model.config.activeSetID
        )
        commit { $0.append(box) }
        state.selection = box.id
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        commit { boxes in
            if let i = boxes.firstIndex(where: { $0.id == id }) { boxes[i].name = trimmed }
        }
    }

    func setDisplay(_ id: UUID, _ display: DisplayRef) {
        commit { boxes in
            if let i = boxes.firstIndex(where: { $0.id == id }) { boxes[i].display = display }
        }
    }

    func setShortcut(_ id: UUID, _ combo: KeyCombo?) {
        commit { boxes in
            if let i = boxes.firstIndex(where: { $0.id == id }) { boxes[i].shortcut = combo }
        }
    }

    func deleteSelected() {
        guard let id = state.selection else { return }
        commit { $0.removeAll { $0.id == id } }
        state.selection = nil
    }

    func undo() {
        guard let previous = state.undoStack.popLast() else { return NSSound.beep() }
        state.redoStack.append(model.config.boxes)
        model.update { $0.boxes = previous }
        if let s = state.selection, !previous.contains(where: { $0.id == s }) { state.selection = nil }
    }

    func redo() {
        guard let next = state.redoStack.popLast() else { return NSSound.beep() }
        state.undoStack.append(model.config.boxes)
        model.update { $0.boxes = next }
        if let s = state.selection, !next.contains(where: { $0.id == s }) { state.selection = nil }
    }

    /// Switches which set the editor (and the rest of the app) shows.
    func setActiveSet(_ id: UUID) {
        canvases.forEach { $0.endRename(commit: true) }
        model.update { $0.activeSet = id }
        activeSetMayHaveChanged()
    }

    /// After a set switch from anywhere (toolbar, menu, shortcut), the selection and undo history
    /// refer to boxes that are no longer on screen, so both are dropped.
    private func activeSetMayHaveChanged() {
        guard model.config.activeSetID != shownSet else { return }
        shownSet = model.config.activeSetID
        canvases.forEach { $0.endRename(commit: false) }
        state.selection = nil
        state.renaming = nil
        state.undoStack = []
        state.redoStack = []
    }

    func setGrid(columns: Int, rows: Int) {
        model.update {
            $0.gridColumns = min(max(columns, 1), 48)
            $0.gridRows = min(max(rows, 1), 48)
        }
    }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent, canvas: EditorCanvasView) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if mods.contains(.command) {
            switch chars {
            case "z":
                mods.contains(.shift) ? redo() : undo()
                return true
            case "w":
                hide()
                return true
            default:
                return false
            }
        }

        switch event.keyCode {
        case 53: // Esc
            if state.selection != nil { state.selection = nil } else { hide() }
            return true
        case 51, 117: // Delete, Forward Delete
            deleteSelected()
            return true
        case 36, 76: // Return, Enter
            if let id = state.selection { canvas.beginRename(id) }
            return true
        case 48: // Tab
            canvas.cycleSelection(backwards: mods.contains(.shift))
            return true
        case 123, 124, 125, 126: // ← → ↓ ↑
            nudge(keyCode: event.keyCode, resize: mods.contains(.shift))
            return true
        default:
            break
        }
        if chars == "h" {
            state.hudHidden.toggle()
            return true
        }
        return false
    }

    private func nudge(keyCode: UInt16, resize: Bool) {
        guard let id = state.selection, let box = model.box(id) else { return }
        let grid = model.grid
        let (dx, dy): (Double, Double) = switch keyCode {
        case 123: (-grid.cellWidth, 0)
        case 124: (grid.cellWidth, 0)
        case 125: (0, grid.cellHeight)
        default: (0, -grid.cellHeight)
        }
        let r = grid.snapped(box.rect)
        let next = if resize {
            dx != 0
                ? grid.resized(r, handle: .right, to: CGPoint(x: r.maxX + dx, y: 0))
                : grid.resized(r, handle: .bottom, to: CGPoint(x: 0, y: r.maxY + dy))
        } else {
            grid.moved(r, dx: dx, dy: dy)
        }
        setRect(id, next)
    }
}
