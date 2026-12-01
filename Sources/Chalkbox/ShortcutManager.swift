import AppKit
import ChalkboxCore
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let picker = Self("picker")
    static let editor = Self("editor")
    static let restore = Self("restore")
    static let nextSet = Self("next-set")

    static func box(_ box: Box) -> Self { Self(box.shortcutName) }
}

extension KeyCombo {
    init(_ shortcut: KeyboardShortcuts.Shortcut) {
        self.init(keyCode: shortcut.carbonKeyCode, modifiers: shortcut.carbonModifiers)
    }

    var shortcut: KeyboardShortcuts.Shortcut {
        KeyboardShortcuts.Shortcut(carbonKeyCode: keyCode, carbonModifiers: modifiers)
    }
}

/// boxes.json is the source of truth for shortcuts. This mirrors it into KeyboardShortcuts
/// (which keeps its own copy in UserDefaults) and registers the global handlers.
@MainActor
final class ShortcutManager {
    private let model: AppModel
    private let onPicker: () -> Void
    private let onEditor: () -> Void
    private var lastSignature: [String: KeyCombo?]?

    init(model: AppModel, onPicker: @escaping () -> Void, onEditor: @escaping () -> Void) {
        self.model = model
        self.onPicker = onPicker
        self.onEditor = onEditor
    }

    func sync() {
        let config = model.config
        var signature: [String: KeyCombo?] = [
            KeyboardShortcuts.Name.picker.rawValue: config.pickerShortcut,
            KeyboardShortcuts.Name.editor.rawValue: config.editorShortcut,
            KeyboardShortcuts.Name.restore.rawValue: config.restoreShortcut,
            KeyboardShortcuts.Name.nextSet.rawValue: config.nextSetShortcut,
        ]
        for box in config.boxes { signature[box.shortcutName] = box.shortcut }
        guard signature != lastSignature else { return }
        lastSignature = signature

        KeyboardShortcuts.removeAllHandlers()
        for name in KeyboardShortcuts.storedNames where signature[name.rawValue] == nil {
            KeyboardShortcuts.setShortcut(nil, for: name)
        }
        for (raw, combo) in signature {
            let name = KeyboardShortcuts.Name(raw)
            if KeyboardShortcuts.getShortcut(for: name) != combo?.shortcut {
                KeyboardShortcuts.setShortcut(combo?.shortcut, for: name)
            }
        }

        KeyboardShortcuts.onKeyDown(for: .picker) { [onPicker] in onPicker() }
        KeyboardShortcuts.onKeyDown(for: .editor) { [onEditor] in onEditor() }
        KeyboardShortcuts.onKeyDown(for: .restore) { [weak model] in model?.restore() }
        KeyboardShortcuts.onKeyDown(for: .nextSet) { [weak model] in model?.activateNextSet() }
        for box in config.boxes where box.shortcut != nil {
            let id = box.id
            KeyboardShortcuts.onKeyDown(for: .box(box)) { [weak model] in
                // Boxes in other sets keep their shortcut registered, so two sets can use the
                // same keys. Every box holding the pressed shortcut gets this callback; only the
                // first active one in the list responds.
                guard let model, let box = model.box(id),
                      model.config.activeBoxes.first(where: { $0.shortcut == box.shortcut })?.id == id
                else { return }
                model.apply(box)
            }
        }
    }
}
