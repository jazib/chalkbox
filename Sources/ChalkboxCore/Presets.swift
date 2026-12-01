import Foundation

/// Ready-made groups of boxes, for users who don't want to draw the common layouts by hand.
public enum LayoutPreset: String, CaseIterable, Identifiable, Sendable {
    case halves
    case thirds
    case twoThirds
    case quarters
    case fullScreen
    case centerHalf

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .halves: "Halves"
        case .thirds: "Thirds"
        case .twoThirds: "Two-thirds"
        case .quarters: "Quarters"
        case .fullScreen: "Full screen"
        case .centerHalf: "Center half"
        }
    }

    /// New boxes for this preset, on "any display". Each call returns fresh ids.
    public var boxes: [Box] {
        func box(_ name: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Box {
            Box(name: name, rect: UnitRect(x: x, y: y, w: w, h: h))
        }
        let third = 1.0 / 3
        switch self {
        case .halves:
            return [box("Left half", 0, 0, 0.5, 1), box("Right half", 0.5, 0, 0.5, 1)]
        case .thirds:
            return [
                box("Left third", 0, 0, third, 1),
                box("Center third", third, 0, third, 1),
                box("Right third", 2 * third, 0, third, 1),
            ]
        case .twoThirds:
            return [
                box("Left two-thirds", 0, 0, 2 * third, 1),
                box("Right two-thirds", third, 0, 2 * third, 1),
            ]
        case .quarters:
            return [
                box("Top left", 0, 0, 0.5, 0.5),
                box("Top right", 0.5, 0, 0.5, 0.5),
                box("Bottom left", 0, 0.5, 0.5, 0.5),
                box("Bottom right", 0.5, 0.5, 0.5, 0.5),
            ]
        case .fullScreen:
            return [box("Full screen", 0, 0, 1, 1)]
        case .centerHalf:
            return [box("Center half", 0.25, 0, 0.5, 1)]
        }
    }
}

extension UnitRect {
    func isClose(to other: UnitRect, tolerance: Double = 1e-6) -> Bool {
        abs(x - other.x) <= tolerance && abs(y - other.y) <= tolerance
            && abs(w - other.w) <= tolerance && abs(h - other.h) <= tolerance
    }
}

extension BoxesConfig {
    /// Appends the preset's boxes to the active set, skipping any whose rectangle already exists
    /// as an active "any display" box. Returns how many were added.
    @discardableResult
    public mutating func add(_ preset: LayoutPreset) -> Int {
        var added = 0
        for var box in preset.boxes {
            let exists = boxes.contains {
                isActive($0) && $0.display == .any && $0.rect.isClose(to: box.rect)
            }
            if !exists {
                box.set = activeSetID
                boxes.append(box)
                added += 1
            }
        }
        return added
    }

    /// Screens at least this wide relative to their height start with thirds instead of halves.
    public static let ultrawideAspectRatio = 2.0

    /// Starting layout for a first launch, chosen by the main display's shape
    /// (`aspectRatio` = width / height). Ultrawide: thirds, two-thirds and a centred half.
    /// Otherwise: halves, full screen and quarters.
    public static func seed(aspectRatio: Double) -> BoxesConfig {
        let presets: [LayoutPreset] = aspectRatio >= ultrawideAspectRatio
            ? [.thirds, .twoThirds, .centerHalf]
            : [.halves, .fullScreen, .quarters]
        var config = BoxesConfig()
        for preset in presets { config.add(preset) }
        return config
    }
}
