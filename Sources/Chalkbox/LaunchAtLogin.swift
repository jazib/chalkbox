import Foundation
import ServiceManagement

/// Login-item registration for the app itself. macOS owns the state (System Settings → General →
/// Login Items), so it is read from the system each time and never stored in boxes.json.
@MainActor
enum LaunchAtLogin {
    private static let defaultAppliedKey = "launchAtLoginDefaultApplied"

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        if enabled {
            guard service.status != .enabled else { return }
            try service.register()
        } else {
            guard service.status != .notRegistered else { return }
            try service.unregister()
        }
    }

    /// Registers the login item the first time it succeeds, then never again, so turning it off
    /// later (here or in System Settings) sticks.
    static func applyDefaultOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: defaultAppliedKey) else { return }
        do {
            try setEnabled(true)
            defaults.set(true, forKey: defaultAppliedKey)
        } catch {
            NSLog("Chalkbox: could not register as a login item: %@", error.localizedDescription)
        }
    }
}
