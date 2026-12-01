import Foundation

/// A rectangle in fractions (0...1) of a screen's visible frame. Origin is TOP-LEFT.
public struct UnitRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double

    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
}

/// Which display a box belongs to.
///
/// Encoded as a single string: `"any"` or the display's UUID string
/// (from `CGDisplayCreateUUIDFromDisplayID`).
public enum DisplayRef: Equatable, Hashable, Sendable, Codable {
    case any
    case specific(String)

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = value.lowercased() == "any" ? .any : .specific(value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .any: try container.encode("any")
        case .specific(let uuid): try container.encode(uuid)
        }
    }
}

/// A global keyboard shortcut in Carbon terms (the same values KeyboardShortcuts uses).
public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: Int
    public var modifiers: Int

    public init(keyCode: Int, modifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public struct Box: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var rect: UnitRect
    public var display: DisplayRef
    public var shortcut: KeyCombo?
    /// The box set this box belongs to. Nil means it is part of every set.
    public var set: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        rect: UnitRect,
        display: DisplayRef = .any,
        shortcut: KeyCombo? = nil,
        set: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.rect = rect
        self.display = display
        self.shortcut = shortcut
        self.set = set
    }

    /// Name under which the box's hotkey is registered with KeyboardShortcuts.
    public var shortcutName: String { "box-\(id.uuidString)" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Box"
        rect = try c.decode(UnitRect.self, forKey: .rect)
        display = try c.decodeIfPresent(DisplayRef.self, forKey: .display) ?? .any
        shortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .shortcut)
        set = try c.decodeIfPresent(UUID.self, forKey: .set)
    }
}

public struct BoxesConfig: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var gridColumns: Int
    public var gridRows: Int
    /// Points between the window edge and the box edge, on every side.
    public var gap: Double
    public var pickerShortcut: KeyCombo?
    public var editorShortcut: KeyCombo?
    /// Puts the focused window back where it was before it was moved into a box.
    public var restoreShortcut: KeyCombo?
    /// Switches to the next box set.
    public var nextSetShortcut: KeyCombo?
    /// Hold Shift while dragging a window to snap it into the box under the cursor.
    public var dragSnapEnabled: Bool
    /// Named groups of boxes. Empty means sets are not in use and every box is active.
    public var sets: [BoxSet]
    /// Id of the set in use. Read it through `activeSetID`, which handles a missing set.
    public var activeSet: UUID?
    public var boxes: [Box]

    public init(
        version: Int = BoxesConfig.currentVersion,
        gridColumns: Int = 12,
        gridRows: Int = 12,
        gap: Double = 0,
        pickerShortcut: KeyCombo? = nil,
        editorShortcut: KeyCombo? = nil,
        restoreShortcut: KeyCombo? = nil,
        nextSetShortcut: KeyCombo? = nil,
        dragSnapEnabled: Bool = true,
        sets: [BoxSet] = [],
        activeSet: UUID? = nil,
        boxes: [Box] = []
    ) {
        self.version = version
        self.gridColumns = gridColumns
        self.gridRows = gridRows
        self.gap = gap
        self.pickerShortcut = pickerShortcut
        self.editorShortcut = editorShortcut
        self.restoreShortcut = restoreShortcut
        self.nextSetShortcut = nextSetShortcut
        self.dragSnapEnabled = dragSnapEnabled
        self.sets = sets
        self.activeSet = activeSet
        self.boxes = boxes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? BoxesConfig.currentVersion
        gridColumns = try c.decodeIfPresent(Int.self, forKey: .gridColumns) ?? 12
        gridRows = try c.decodeIfPresent(Int.self, forKey: .gridRows) ?? 12
        gap = try c.decodeIfPresent(Double.self, forKey: .gap) ?? 0
        pickerShortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .pickerShortcut)
        editorShortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .editorShortcut)
        restoreShortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .restoreShortcut)
        nextSetShortcut = try c.decodeIfPresent(KeyCombo.self, forKey: .nextSetShortcut)
        dragSnapEnabled = try c.decodeIfPresent(Bool.self, forKey: .dragSnapEnabled) ?? true
        sets = try c.decodeIfPresent([BoxSet].self, forKey: .sets) ?? []
        activeSet = try c.decodeIfPresent(UUID.self, forKey: .activeSet)
        boxes = try c.decodeIfPresent([Box].self, forKey: .boxes) ?? []
    }
}
