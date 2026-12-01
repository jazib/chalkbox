import AppKit
import ChalkboxCore
import SwiftUI

/// Draws the grid and boxes for one screen and handles draw / select / move / resize / rename.
/// Works in flipped view coordinates; box rects are converted through `screen.visibleRect`.
@MainActor
final class EditorCanvasView: NSView, NSTextFieldDelegate {
    let screen: ScreenInfo
    private weak var controller: EditorController?
    private var hud: NSHostingView<EditorHUD>!
    private var renameField: NSTextField?

    private enum Drag {
        case drawing(start: CGPoint)
        case moving(id: UUID, original: UnitRect, start: CGPoint)
        case resizing(id: UUID, handle: Handle, original: UnitRect)
    }

    private var drag: Drag?
    private var mouseDownPoint: CGPoint = .zero
    /// Live geometry while dragging: the box being edited (or nil for a new box) and its rect.
    private var draft: (id: UUID?, rect: UnitRect)?
    private var hover: EditorHit = .empty

    init(screen: ScreenInfo, controller: EditorController) {
        self.screen = screen
        self.controller = controller
        super.init(frame: .zero)
        wantsLayer = true
        hud = NSHostingView(rootView: EditorHUD(controller: controller, screen: screen))
        hud.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hud)
        NSLayoutConstraint.activate([
            hud.centerXAnchor.constraint(equalTo: leftAnchor, constant: screen.visibleRect.midX),
            hud.bottomAnchor.constraint(equalTo: topAnchor, constant: screen.visibleRect.maxY - 24),
        ])
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate],
            owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var model: AppModel? { controller?.model }
    private var state: EditorState? { controller?.state }
    private var grid: BoxGrid { model?.grid ?? BoxGrid(columns: 12, rows: 12) }
    private var usableRect: CGRect { screen.visibleRect }

    private var boxes: [Box] {
        (model?.config.activeBoxes ?? []).filter(screen.shows)
    }

    private func viewRect(_ unit: UnitRect) -> CGRect {
        Geometry.viewRect(for: unit, in: usableRect)
    }

    private func unitPoint(_ event: NSEvent) -> CGPoint {
        Geometry.unitPoint(for: convert(event.locationInWindow, from: nil), in: usableRect)
    }

    func refresh() {
        let hidden = (state?.hudHidden ?? false)
        hud.isHidden = hidden
        hud.alphaValue = (state?.isDragging ?? false) ? 0.15 : 1
        if let renaming = state?.renaming, !boxes.contains(where: { $0.id == renaming }) {
            endRename(commit: false)
        }
        needsDisplay = true
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let state else { return }
        // Dim everything, darker outside the usable area (menu bar, Dock).
        OverlayStyle.dimOutsideVisible.setFill()
        bounds.fill()
        NSGraphicsContext.current?.compositingOperation = .copy
        OverlayStyle.dim.setFill()
        usableRect.fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver

        drawGrid()

        let selected = state.selection
        var shown = boxes.map { box -> (Box, UnitRect) in
            if let draft, draft.id == box.id { return (box, draft.rect) }
            return (box, box.rect)
        }
        // Larger first so smaller boxes stay visible on top; selection last.
        shown.sort { a, b in
            if a.0.id == selected { return false }
            if b.0.id == selected { return true }
            return a.1.w * a.1.h > b.1.w * b.1.h
        }
        for (box, rect) in shown {
            drawBox(box, rect: rect, selected: box.id == selected)
        }
        if let draft, draft.id == nil {
            drawNewBox(draft.rect)
        }
        if let draft {
            drawReadout(draft.rect)
        }
        drawScreenTag()
    }

    private func drawGrid() {
        let cols = grid.columns
        let rows = grid.rows
        let path = NSBezierPath()
        let strong = NSBezierPath()
        func isStrong(_ i: Int, _ n: Int) -> Bool {
            // Halves, thirds and quarters stand out.
            [2, 3, 4].contains { n % $0 == 0 && i % (n / $0) == 0 }
        }
        for i in 0...cols {
            let x = (usableRect.minX + CGFloat(i) / CGFloat(cols) * usableRect.width).rounded() + 0.5
            let target = isStrong(i, cols) ? strong : path
            target.move(to: CGPoint(x: x, y: usableRect.minY))
            target.line(to: CGPoint(x: x, y: usableRect.maxY))
        }
        for i in 0...rows {
            let y = (usableRect.minY + CGFloat(i) / CGFloat(rows) * usableRect.height).rounded() + 0.5
            let target = isStrong(i, rows) ? strong : path
            target.move(to: CGPoint(x: usableRect.minX, y: y))
            target.line(to: CGPoint(x: usableRect.maxX, y: y))
        }
        path.lineWidth = 1
        NSColor.white.withAlphaComponent(0.10).setStroke()
        path.stroke()
        strong.lineWidth = 1
        NSColor.white.withAlphaComponent(0.22).setStroke()
        strong.stroke()
    }

    private func drawBox(_ box: Box, rect unit: UnitRect, selected: Bool) {
        let r = viewRect(unit).insetBy(dx: 2, dy: 2)
        let hovered: Bool = switch hover {
        case .body(let id), .handle(let id, _): id == box.id
        case .empty: false
        }
        let accent = OverlayStyle.accent
        let path = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        accent.withAlphaComponent(selected ? 0.38 : hovered ? 0.26 : 0.18).setFill()
        path.fill()
        path.lineWidth = selected ? 3 : 1.5
        (selected ? NSColor.white : accent.withAlphaComponent(0.9)).setStroke()
        path.stroke()

        if selected { drawHandles(r) }
        if state?.renaming != box.id { drawLabel(for: box, unit: unit, in: r) }
    }

    private func drawHandles(_ r: CGRect) {
        let points = [
            CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
            CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.maxX, y: r.midY),
            CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY),
        ]
        for p in points {
            let h = NSBezierPath(ovalIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
            NSColor.white.setFill()
            h.fill()
            OverlayStyle.accent.setStroke()
            h.lineWidth = 2
            h.stroke()
        }
    }

    private func drawLabel(for box: Box, unit: UnitRect, in r: CGRect) {
        let cells = grid.cells(unit)
        var details = ["\(cells.columns) × \(cells.rows)"]
        if let combo = box.shortcut { details.append(combo.shortcut.description) }
        if box.display == .any { details.append("any display") }

        let title = OverlayStyle.label(box.name, size: r.width < 160 ? 13 : 17)
        let sub = OverlayStyle.label(details.joined(separator: "  ·  "), size: 12, weight: .medium, alpha: 0.8)
        let titleSize = title.size()
        let subSize = sub.size()
        let total = titleSize.height + 4 + subSize.height
        guard r.height > total + 8 else {
            title.draw(at: CGPoint(x: r.midX - titleSize.width / 2, y: r.midY - titleSize.height / 2))
            return
        }
        let top = r.midY - total / 2
        title.draw(in: CGRect(
            x: max(r.minX + 6, r.midX - titleSize.width / 2), y: top,
            width: min(titleSize.width, r.width - 12), height: titleSize.height
        ))
        sub.draw(in: CGRect(
            x: max(r.minX + 6, r.midX - subSize.width / 2), y: top + titleSize.height + 4,
            width: min(subSize.width, r.width - 12), height: subSize.height
        ))
    }

    private func drawNewBox(_ unit: UnitRect) {
        let r = viewRect(unit).insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        NSColor.white.withAlphaComponent(0.18).setFill()
        path.fill()
        path.lineWidth = 2
        path.setLineDash([8, 5], count: 2, phase: 0)
        NSColor.white.setStroke()
        path.stroke()
    }

    /// Big size/position readout while dragging.
    private func drawReadout(_ unit: UnitRect) {
        let cells = grid.cells(unit)
        let col = Int((unit.x * Double(grid.columns)).rounded())
        let row = Int((unit.y * Double(grid.rows)).rounded())
        let pixels = Geometry.cocoaRect(for: unit, in: screen.visibleFrame)
        let text = OverlayStyle.label(
            "\(cells.columns) × \(cells.rows) cells at (\(col), \(row))  —  \(Int(pixels.width)) × \(Int(pixels.height)) pt",
            size: 15
        )
        let size = text.size()
        let r = viewRect(unit)
        let y = r.minY - size.height - 10 > usableRect.minY ? r.minY - size.height - 10 : r.maxY + 10
        let x = min(max(r.midX - size.width / 2, usableRect.minX + 8), usableRect.maxX - size.width - 8)
        let bg = CGRect(x: x - 10, y: y - 4, width: size.width + 20, height: size.height + 8)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 6, yRadius: 6).fill()
        text.draw(at: CGPoint(x: x, y: y))
    }

    private func drawScreenTag() {
        guard NSScreen.screens.count > 1 else { return }
        let text = OverlayStyle.label(screen.name, size: 13, weight: .medium, alpha: 0.7)
        text.draw(at: CGPoint(x: usableRect.minX + 12, y: usableRect.minY + 10))
    }

    // MARK: Mouse

    private func hitTest(at viewPoint: CGPoint) -> EditorHit {
        let entries = boxes.map { (id: $0.id, rect: viewRect($0.rect)) }
        return HitTesting.hit(viewPoint, rects: entries, selected: state?.selection, tolerance: 7)
    }

    override func mouseDown(with event: NSEvent) {
        guard let controller, let state else { return }
        window?.makeKey()
        window?.makeFirstResponder(self)
        endRename(commit: true)
        let viewPoint = convert(event.locationInWindow, from: nil)
        let point = Geometry.unitPoint(for: viewPoint, in: usableRect)
        mouseDownPoint = viewPoint
        let hit = hitTest(at: viewPoint)

        if event.clickCount == 2 {
            if case .body(let id) = hit { beginRename(id) } else if case .handle(let id, _) = hit { beginRename(id) }
            return
        }

        switch hit {
        case .handle(let id, let handle):
            state.selection = id
            if let box = controller.model.box(id) {
                drag = .resizing(id: id, handle: handle, original: box.rect)
            }
        case .body(let id):
            state.selection = id
            if let box = controller.model.box(id) {
                drag = .moving(id: id, original: box.rect, start: point)
            }
        case .empty:
            drag = .drawing(start: point)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag, let state else { return }
        let viewPoint = convert(event.locationInWindow, from: nil)
        // Ignore jitter so a plain click doesn't create or move anything.
        if draft == nil, hypot(viewPoint.x - mouseDownPoint.x, viewPoint.y - mouseDownPoint.y) < 4 { return }
        let point = Geometry.unitPoint(for: viewPoint, in: usableRect)
        switch drag {
        case .drawing(let start):
            draft = (nil, grid.cellCover(from: start, to: point))
        case .moving(let id, let original, let start):
            draft = (id, grid.moved(original, dx: point.x - start.x, dy: point.y - start.y))
        case .resizing(let id, let handle, let original):
            draft = (id, grid.resized(original, handle: handle, to: point))
        }
        if !state.isDragging { state.isDragging = true }
        updateCursor(for: event)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            drag = nil
            draft = nil
            state?.isDragging = false
            needsDisplay = true
        }
        guard let controller, let drag else { return }
        guard let draft else {
            if case .drawing = drag { state?.selection = nil }
            return
        }
        switch drag {
        case .drawing:
            controller.addBox(rect: draft.rect, on: screen)
        case .moving(let id, _, _), .resizing(let id, _, _):
            controller.setRect(id, draft.rect)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let previous = hover
        hover = hitTest(at: convert(event.locationInWindow, from: nil))
        if hover != previous { needsDisplay = true }
        updateCursor(for: event)
    }

    override func cursorUpdate(with event: NSEvent) {
        updateCursor(for: event)
    }

    private func updateCursor(for event: NSEvent) {
        if let drag {
            switch drag {
            case .drawing: NSCursor.crosshair.set()
            case .moving: NSCursor.closedHand.set()
            case .resizing(_, let handle, _): Self.cursor(for: handle).set()
            }
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        if !hud.isHidden, hud.frame.contains(point) {
            NSCursor.arrow.set()
            return
        }
        switch hitTest(at: point) {
        case .handle(_, let handle): Self.cursor(for: handle).set()
        case .body: NSCursor.openHand.set()
        case .empty: NSCursor.crosshair.set()
        }
    }

    private static func cursor(for handle: Handle) -> NSCursor {
        if #available(macOS 15, *) {
            let position: NSCursor.FrameResizePosition = switch handle {
            case .top: .top
            case .bottom: .bottom
            case .left: .left
            case .right: .right
            case .topLeft: .topLeft
            case .topRight: .topRight
            case .bottomLeft: .bottomLeft
            case .bottomRight: .bottomRight
            }
            return NSCursor.frameResize(position: position, directions: .all)
        }
        switch handle {
        case .left, .right: return .resizeLeftRight
        case .top, .bottom: return .resizeUpDown
        default: return .crosshair
        }
    }

    // MARK: Selection & rename

    func cycleSelection(backwards: Bool) {
        guard let state else { return }
        let ordered = boxes.sorted { ($0.rect.y, $0.rect.x) < ($1.rect.y, $1.rect.x) }
        guard !ordered.isEmpty else { return }
        let current = ordered.firstIndex { $0.id == state.selection }
        let next: Int = switch current {
        case nil: backwards ? ordered.count - 1 : 0
        case let i?: (i + (backwards ? -1 : 1) + ordered.count) % ordered.count
        }
        state.selection = ordered[next].id
    }

    func beginRename(_ id: UUID) {
        guard let state, let box = boxes.first(where: { $0.id == id }) else { return }
        endRename(commit: true)
        state.selection = id
        state.renaming = id
        let r = viewRect(box.rect)
        let width = min(max(r.width - 24, 120), 360)
        let field = NSTextField(string: box.name)
        field.font = .systemFont(ofSize: 17, weight: .semibold)
        field.alignment = .center
        field.focusRingType = .none
        field.bezelStyle = .roundedBezel
        field.delegate = self
        field.frame = CGRect(x: r.midX - width / 2, y: r.midY - 15, width: width, height: 30)
        addSubview(field)
        renameField = field
        window?.makeKey()
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
        needsDisplay = true
    }

    func endRename(commit: Bool) {
        guard let field = renameField else { return }
        renameField = nil
        if commit, let id = state?.renaming {
            controller?.rename(id, to: field.stringValue)
        }
        state?.renaming = nil
        field.delegate = nil
        field.removeFromSuperview()
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            endRename(commit: true)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            endRename(commit: false)
            return true
        default:
            return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        endRename(commit: true)
    }
}
