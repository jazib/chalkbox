import ChalkboxCore
import KeyboardShortcuts
import SwiftUI

/// Floating toolbar at the bottom of each editor screen.
struct EditorHUD: View {
    let controller: EditorController
    let screen: ScreenInfo

    private var model: AppModel { controller.model }
    private var state: EditorState { controller.state }

    private var selectedBox: Box? {
        guard let id = state.selection, let box = model.box(id), screen.shows(box) else { return nil }
        return box
    }

    var body: some View {
        HStack(spacing: 16) {
            if let box = selectedBox {
                selectionControls(box)
            } else {
                Text("Drag to draw a box  ·  Double-click or ↩ to rename  ·  ⌫ delete  ·  arrows move, ⇧ arrows resize  ·  ⌘Z undo  ·  H hide")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Divider().frame(height: 22)
            if !model.config.sets.isEmpty {
                setControls
                Divider().frame(height: 22)
            }
            gridControls
            Button("Done") { controller.hide() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.15)))
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }

    @ViewBuilder
    private func selectionControls(_ box: Box) -> some View {
        Text(box.name)
            .font(.headline)
            .lineLimit(1)
            .frame(maxWidth: 180)
        Picker("Display", selection: Binding(
            get: { box.display == .any },
            set: { any in
                controller.setDisplay(box.id, any ? .any : screen.uuid.map(DisplayRef.specific) ?? .any)
            }
        )) {
            Text("This display").tag(false)
            Text("Any display").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("“Any display” applies the box to whichever screen the window is on.")

        HStack(spacing: 6) {
            Text("Shortcut").foregroundStyle(.secondary)
            KeyboardShortcuts.Recorder(for: .box(box)) { shortcut in
                controller.setShortcut(box.id, shortcut.map(KeyCombo.init))
            }
            .id(box.id)
        }

        Button(role: .destructive) {
            controller.deleteSelected()
        } label: {
            Image(systemName: "trash")
        }
        .help("Delete box (⌫)")
    }

    /// Segmented, not a pop-up menu: a menu would open underneath the full-screen editor panel.
    private var setControls: some View {
        HStack(spacing: 6) {
            Text("Set").foregroundStyle(.secondary)
            Picker("Set", selection: Binding(
                get: { model.config.activeSetID },
                set: { id in if let id { controller.setActiveSet(id) } }
            )) {
                ForEach(model.config.sets) { set in
                    Text(set.name).tag(Optional(set.id))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("New boxes are added to the selected set.")
        }
    }

    private var gridControls: some View {
        HStack(spacing: 6) {
            Text("Grid").foregroundStyle(.secondary)
            Stepper(
                "\(model.config.gridColumns)",
                value: Binding(
                    get: { model.config.gridColumns },
                    set: { controller.setGrid(columns: $0, rows: model.config.gridRows) }
                ),
                in: 1...48
            )
            .monospacedDigit()
            Text("×").foregroundStyle(.secondary)
            Stepper(
                "\(model.config.gridRows)",
                value: Binding(
                    get: { model.config.gridRows },
                    set: { controller.setGrid(columns: model.config.gridColumns, rows: $0) }
                ),
                in: 1...48
            )
            .monospacedDigit()
        }
    }
}
