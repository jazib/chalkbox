import AppKit
import ChalkboxCore
import Observation
import SwiftUI

@Observable
@MainActor
final class PickerState {
    let screen: ScreenInfo
    let boxes: [Box]
    let appName: String?
    var highlighted: Int?

    init(screen: ScreenInfo, boxes: [Box], appName: String?) {
        self.screen = screen
        self.boxes = boxes
        self.appName = appName
    }
}

/// Numbered overlay of the boxes on the focused window's screen. Picking one moves the window
/// that was focused when the picker opened.
@MainActor
final class PickerController {
    private let model: AppModel
    private var panel: OverlayPanel?
    private var state: PickerState?
    private var target: AXUIElement?

    init(model: AppModel) {
        self.model = model
    }

    var isVisible: Bool { panel != nil }

    func toggle() { isVisible ? hide() : show(for: nil) }

    func show(for window: AXUIElement?) {
        hide()
        guard Accessibility.isTrusted else { return NSSound.beep() }
        // Capture the target before our panel exists.
        guard let target = window ?? Accessibility.focusedWindow() else { return NSSound.beep() }
        let screen = target.axFrame.flatMap(NSScreen.bestScreen(forAX:)) ?? NSScreen.underMouse
        guard let screen else { return NSSound.beep() }

        let appName = target.pid.flatMap { NSRunningApplication(processIdentifier: $0)?.localizedName }
        let state = PickerState(screen: ScreenInfo(screen), boxes: model.boxes(on: screen), appName: appName)
        state.highlighted = state.boxes.isEmpty ? nil : 0
        let panel = OverlayPanel(screen: screen)
        let view = PickerView(
            state: state,
            onPick: { [weak self] index in self?.pick(index) },
            onCancel: { [weak self] in self?.hide() }
        )
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: screen.frame.size)
        panel.contentView = host
        panel.keyHandler = { [weak self] event in self?.handleKey(event) ?? false }
        panel.onResignKey = { [weak self] in
            Task { @MainActor in self?.hide() }
        }

        self.target = target
        self.state = state
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        guard let panel else { return }
        panel.onResignKey = nil
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
        state = nil
        target = nil
    }

    private func pick(_ index: Int) {
        guard let state, state.boxes.indices.contains(index), let target else { return NSSound.beep() }
        let box = state.boxes[index]
        hide()
        model.apply(box, to: target)
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard let state else { return false }
        let count = state.boxes.count
        if let char = event.charactersIgnoringModifiers, let digit = Int(char), char.count == 1 {
            let index = digit == 0 ? 9 : digit - 1
            if index < count { pick(index) } else { NSSound.beep() }
            return true
        }
        switch event.keyCode {
        case 53: // Esc
            hide()
        case 36, 76: // Return
            if let i = state.highlighted { pick(i) }
        case 123, 126: // ← ↑
            if count > 0 { state.highlighted = ((state.highlighted ?? 0) - 1 + count) % count }
        case 124, 125, 48: // → ↓ Tab
            if count > 0 { state.highlighted = ((state.highlighted ?? -1) + 1) % count }
        default:
            return false
        }
        return true
    }
}
