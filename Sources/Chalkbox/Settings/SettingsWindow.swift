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
    @State private var presetNote: String?
    @State private var storageNote: String?

    var body: some View {
        Form {
            Section {
                Label(
                    "Chalkbox lives in the menu bar (the three-rectangle icon). Open the app again to bring back this window.",
                    systemImage: "menubar.rectangle"
                )
                .foregroundStyle(.secondary)
            }
            GettingStartedSection(model: model, editor: editor)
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
                    Menu("Add Preset") {
                        ForEach(LayoutPreset.allCases) { preset in
                            Button(preset.title) { add(preset) }
                        }
                    }
                    .fixedSize()
                    if let presetNote {
                        Text(presetNote).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            Section("Box sets") {
                if model.config.sets.isEmpty {
                    Text("Sets are separate layouts, such as “Coding” and “Meeting”, that you switch between. Your current boxes move into a set named “Default” when you add the first one.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(model.config.sets) { set in
                    SetRow(model: model, set: set)
                }
                HStack {
                    Button("New Set") {
                        model.update { $0.addSet(named: $0.nextSetName()) }
                    }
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
                LabeledContent("Restore previous size") {
                    KeyboardShortcuts.Recorder(for: .restore) { shortcut in
                        model.update { $0.restoreShortcut = shortcut.map(KeyCombo.init) }
                    }
                }
                LabeledContent("Next box set") {
                    KeyboardShortcuts.Recorder(for: .nextSet) { shortcut in
                        model.update { $0.nextSetShortcut = shortcut.map(KeyCombo.init) }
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
                    Button("Export…") { exportLayout() }
                    Button("Import…") { importLayout() }
                }
                if let storageNote {
                    Text(storageNote).font(.callout).foregroundStyle(.secondary)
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

    private func add(_ preset: LayoutPreset) {
        var added = 0
        model.update { added = $0.add(preset) }
        presetNote = added == 0
            ? "\(preset.title): already in your boxes"
            : "Added \(added) \(added == 1 ? "box" : "boxes")"
    }

    private func exportLayout() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "chalkbox-layout.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.exportConfig(to: url)
            storageNote = "Exported to \(url.lastPathComponent)"
        } catch {
            storageNote = "Export failed: \(String(describing: error))"
        }
    }

    private func importLayout() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let imported: BoxesConfig
        do {
            imported = try model.readConfig(at: url)
        } catch {
            storageNote = "Import failed: \(String(describing: error))"
            return
        }
        let pinnedElsewhere = imported.boxes.filter { !$0.display.isConnected }.count
        let alert = NSAlert()
        alert.messageText = "Replace your layout with \(url.lastPathComponent)?"
        let current = model.loadFailed
            ? "The current boxes.json, which could not be read,"
            : "Your \(model.config.boxes.count) boxes, shortcuts and grid settings"
        var info = "\(current) will be replaced by the \(imported.boxes.count) boxes in this file. "
            + "A backup of the current file is kept next to it."
        if pinnedElsewhere > 0 {
            info += "\n\n\(pinnedElsewhere) of the imported boxes are pinned to a display that is not "
                + "connected to this Mac. They stay hidden until you pick a display for them under Boxes."
        }
        alert.informativeText = info
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            let backup = try model.replaceConfig(with: imported)
            storageNote = model.storeError
                ?? "Imported \(imported.boxes.count) boxes" + (backup.map { " · backup: \($0)" } ?? "")
        } catch {
            storageNote = "Import failed: \(String(describing: error))"
        }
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

private struct SetRow: View {
    let model: AppModel
    let set: BoxSet
    @State private var name: String = ""

    private var isActive: Bool { model.config.activeSetID == set.id }
    private var boxCount: Int { model.config.boxes.filter { $0.set == set.id }.count }

    var body: some View {
        HStack(spacing: 12) {
            TextField("Name", text: $name)
                .labelsHidden()
                .frame(width: 180)
                .onAppear { name = set.name }
                .onChange(of: set.name) { _, new in name = new }
                .onSubmit(commitName)
            Text("\(boxCount) \(boxCount == 1 ? "box" : "boxes")")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            if isActive {
                Label("Active", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Make Active") { model.activateSet(set.id) }
            }
            Button(role: .destructive) {
                model.update { $0.removeSet(set.id) }
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete the set. Its boxes are kept and become part of every set.")
        }
        .onDisappear(perform: commitName)
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != set.name else { return }
        model.update { config in
            if let i = config.sets.firstIndex(where: { $0.id == set.id }) { config.sets[i].name = trimmed }
        }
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

            if !model.config.sets.isEmpty {
                Picker("Set", selection: Binding(
                    get: { model.config.sets.contains { $0.id == box.set } ? box.set : nil },
                    set: { value in model.updateBox(box.id) { $0.set = value } }
                )) {
                    Text("All sets").tag(UUID?.none)
                    ForEach(model.config.sets) { set in
                        Text(set.name).tag(Optional(set.id))
                    }
                }
                .labelsHidden()
                .frame(width: 130)
            }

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
