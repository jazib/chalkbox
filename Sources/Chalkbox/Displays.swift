import AppKit
import ChalkboxCore

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// Stable across reboots and reconnects, unlike `CGDirectDisplayID`.
    var displayUUID: String? {
        guard let displayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// The screen that holds the menu bar; AX coordinates are relative to its top-left.
    static var primary: NSScreen? {
        screens.first { $0.frame.origin == .zero } ?? screens.first
    }

    static func withUUID(_ uuid: String) -> NSScreen? {
        screens.first { $0.displayUUID == uuid }
    }

    static var underMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? main
    }

    /// The screen showing most of `axFrame`.
    static func bestScreen(forAX axFrame: CGRect) -> NSScreen? {
        guard let primaryMaxY = primary?.frame.maxY else { return nil }
        let cocoa = Geometry.cocoaRect(fromAX: axFrame, primaryMaxY: primaryMaxY)
        let all = screens
        return Geometry.indexOfBestOverlap(for: cocoa, in: all.map(\.frame)).map { all[$0] }
    }
}

extension DisplayRef {
    func matches(_ screen: NSScreen) -> Bool {
        switch self {
        case .any: true
        case .specific(let uuid): screen.displayUUID == uuid
        }
    }

    /// The screen a box with this ref lands on when the window is currently on `windowScreen`.
    /// Nil if the box is pinned to a display that is not connected.
    func targetScreen(windowScreen: NSScreen?) -> NSScreen? {
        switch self {
        case .any: windowScreen ?? NSScreen.underMouse
        case .specific(let uuid): NSScreen.withUUID(uuid)
        }
    }

    var isConnected: Bool {
        switch self {
        case .any: true
        case .specific(let uuid): NSScreen.withUUID(uuid) != nil
        }
    }
}
