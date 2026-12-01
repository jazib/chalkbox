import ChalkboxCore
import SwiftUI

/// The first-run checklist at the top of Settings. Whether it shows is a per-Mac preference, not
/// part of boxes.json.
enum GettingStarted {
    static let hiddenKey = "gettingStartedHidden"

    /// Shows the checklist on a first run. On a Mac that already had a layout before this
    /// preference existed, hides it.
    static func applyDefault(firstRun: Bool) {
        let defaults = UserDefaults.standard
        if firstRun {
            defaults.set(false, forKey: hiddenKey)
        } else if defaults.object(forKey: hiddenKey) == nil {
            defaults.set(true, forKey: hiddenKey)
        }
    }
}

struct GettingStartedSection: View {
    let model: AppModel
    let editor: EditorController
    @AppStorage(GettingStarted.hiddenKey) private var hidden = false

    var body: some View {
        if !hidden {
            Section("Getting started") {
                step(done: model.isTrusted, "Grant Accessibility access so Chalkbox can move windows.") {
                    if !model.isTrusted {
                        Button("Open System Settings") {
                            Accessibility.prompt()
                            Accessibility.openSystemSettings()
                        }
                    }
                }
                step(done: nil, "Try it: hold ⇧ Shift while dragging any window, then drop it on a box.") {
                    EmptyView()
                }
                step(done: nil, "Chalkbox started you with \(model.config.boxes.count) boxes. Draw your own in the editor.") {
                    Button("Open Box Editor…") { editor.show() }
                }
                step(
                    done: model.config.pickerShortcut != nil,
                    "Set a shortcut for the picker under Shortcuts, and one per box under Boxes."
                ) {
                    EmptyView()
                }
                HStack {
                    Spacer()
                    Button("Hide this checklist") { hidden = true }
                }
            }
        }
    }

    /// `done` is nil for steps that have nothing to check off.
    private func step(
        done: Bool?,
        _ text: String,
        @ViewBuilder trailing: () -> some View
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done == true ? "checkmark.circle.fill" : done == false ? "circle" : "arrow.right.circle")
                .foregroundStyle(done == true ? .green : .secondary)
            Text(text)
            Spacer()
            trailing()
        }
    }
}
