import AppKit
import ChalkboxCore
import KeyboardShortcuts
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let model: AppModel
    private let editor: EditorController
    private var window: NSWindow?

    init(model: AppModel, editor: EditorController) {
        self.model = model
        self.editor = editor
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(model: model, editor: editor))
            let window = NSWindow(contentViewController: host)
            window.title = "Chalkbox Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 820, height: 560))
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    let model: AppModel
    let editor: EditorController

    var body: some View {
        Form {
            Section {
                Label(
                    "Chalkbox lives in the menu bar (the three-rectangle icon). Open the app again to bring back this window.",
                    systemImage: "menubar.rectangle"
                )
                .foregroundStyle(.secondary)
            }
            if let error = model.storeError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }
            Section("Boxes") {
                if model.config.boxes.isEmpty {
                    Text("No boxes yet.").foregroundStyle(.secondary)
                }
                ForEach(model.config.boxes) { box in
                    BoxRow(model: model, box: box)
                }
                HStack {
                    Button("Open Box Editor…") { editor.show() }
                    Spacer()
                }
            }
            Section("Shortcuts") {
                LabeledContent("Show picker") {
                    KeyboardShortcuts.Recorder(for: .picker) { shortcut in
                        model.update { $0.pickerShortcut = shortcut.map(KeyCombo.init) }
                    }
                }
                LabeledContent("Open box editor") {
                    KeyboardShortcuts.Recorder(for: .editor) { shortcut in
                        model.update { $0.editorShortcut = shortcut.map(KeyCombo.init) }
                    }
                }
            }
            Section("Drag to snap") {
                Toggle(
                    "Hold ⇧ Shift while dragging a window to snap it into a box",
                    isOn: binding(\.dragSnapEnabled)
                )
                Text("Release ⇧ or press Esc before letting go to cancel. If macOS tiling gets in the way, turn it off in System Settings → Desktop & Dock → Windows.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            StartupSection()
            Section("Grid & spacing") {
                Stepper(
                    "Columns: \(model.config.gridColumns)",
                    value: binding(\.gridColumns),
                    in: 1...48
                )
                Stepper("Rows: \(model.config.gridRows)", value: binding(\.gridRows), in: 1...48)
                Stepper(
                    "Gap around windows: \(Int(model.config.gap)) pt",
                    value: binding(\.gap),
                    in: 0...64,
                    step: 2
                )
            }
            Section("Storage") {
                LabeledContent("File") {
                    Text(model.store.url.path(percentEncoded: false))
                        .textSelection(.enabled)
                        .font(.callout.monospaced())
                }
                HStack {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.store.url])
                    }
                    Button("Reload from disk") { model.reload() }
                }
            }
            Section("Accessibility") {
                if model.isTrusted {
                    Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    HStack {
                        Label("Not granted", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                        Spacer()
                        Button("Open System Settings") {
                            Accessibility.prompt()
                            Accessibility.openSystemSettings()
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 720, minHeight: 420)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<BoxesConfig, T>) -> Binding<T> {
        Binding(
            get: { model.config[keyPath: keyPath] },
            set: { value in model.update { $0[keyPath: keyPath] = value } }
        )
    }
}

private struct StartupSection: View {
    @State private var enabled = false
    @State private var failure: String?

    var body: some View {
        Section("Startup") {
            Toggle("Launch Chalkbox at login", isOn: Binding(
                get: { enabled },
                set: { value in
                    do {
                        try LaunchAtLogin.setEnabled(value)
                        failure = nil
                    } catch {
                        failure = error.localizedDescription
                    }
                    enabled = LaunchAtLogin.isEnabled
                }
            ))
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
        .onAppear { enabled = LaunchAtLogin.isEnabled }
    }
}

private struct BoxRow: View {
    let model: AppModel
    let box: Box
    @State private var name: String = ""

    var body: some View {
        HStack(spacing: 12) {
            TextField("Name", text: $name)
                .labelsHidden()
                .frame(width: 180)
                .onAppear { name = box.name }
                .onChange(of: box.name) { _, new in name = new }
                .onSubmit(commitName)

            Picker("Display", selection: Binding(
                get: { box.display },
                set: { value in model.updateBox(box.id) { $0.display = value } }
            )) {
                Text("Any display").tag(DisplayRef.any)
                ForEach(NSScreen.screens, id: \.self) { screen in
                    if let uuid = screen.displayUUID {
                        Text(screen.localizedName).tag(DisplayRef.specific(uuid))
                    }
                }
                if !box.display.isConnected {
                    Text("Disconnected display").tag(box.display)
                }
            }
            .labelsHidden()
            .frame(width: 200)

            KeyboardShortcuts.Recorder(for: .box(box)) { shortcut in
                model.updateBox(box.id) { $0.shortcut = shortcut.map(KeyCombo.init) }
            }

            Text(cellsLabel)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer()
            Button(role: .destructive) {
                model.deleteBox(box.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
        .onDisappear(perform: commitName)
    }

    private var cellsLabel: String {
        let c = model.grid.cells(box.rect)
        return "\(c.columns)×\(c.rows)"
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != box.name else { return }
        model.updateBox(box.id) { $0.name = trimmed }
    }
}
