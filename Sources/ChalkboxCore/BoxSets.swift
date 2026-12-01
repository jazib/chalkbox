import Foundation

/// A named group of boxes, such as "Coding" or "Meeting". One set is active at a time.
public struct BoxSet: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

extension BoxesConfig {
    /// Name given to the set that takes over the existing boxes when the first set is created.
    public static let defaultSetName = "Default"

    /// The set currently in use: `activeSet` if it still exists, otherwise the first set.
    /// Nil when there are no sets.
    public var activeSetID: UUID? {
        if let activeSet, sets.contains(where: { $0.id == activeSet }) { return activeSet }
        return sets.first?.id
    }

    public var activeSetName: String? {
        sets.first { $0.id == activeSetID }?.name
    }

    /// A box is active when it belongs to every set (`set == nil`), to the active set, or to a set
    /// that no longer exists. With no sets defined, every box is active.
    public func isActive(_ box: Box) -> Bool {
        guard let set = box.set, sets.contains(where: { $0.id == set }) else { return true }
        return set == activeSetID
    }

    public var activeBoxes: [Box] { boxes.filter(isActive) }

    /// Adds an empty set and makes it active.
    ///
    /// When this is the first set and boxes already exist, those boxes are first gathered into a
    /// set named "Default", so the new set starts empty instead of showing the old layout.
    @discardableResult
    public mutating func addSet(named name: String) -> BoxSet {
        if sets.isEmpty, !boxes.isEmpty {
            let existing = BoxSet(name: Self.defaultSetName)
            sets.append(existing)
            for i in boxes.indices where boxes[i].set == nil { boxes[i].set = existing.id }
        }
        let set = BoxSet(name: name)
        sets.append(set)
        activeSet = set.id
        return set
    }

    /// Removes a set. Its boxes are kept and become part of every set.
    public mutating func removeSet(_ id: UUID) {
        guard sets.contains(where: { $0.id == id }) else { return }
        sets.removeAll { $0.id == id }
        for i in boxes.indices where boxes[i].set == id { boxes[i].set = nil }
        if activeSet == id { activeSet = sets.first?.id }
    }

    /// Makes the set after the active one active, wrapping around. Returns it, or nil when there
    /// are fewer than two sets.
    @discardableResult
    public mutating func activateNextSet() -> BoxSet? {
        guard sets.count > 1, let current = sets.firstIndex(where: { $0.id == activeSetID }) else {
            return nil
        }
        let next = sets[(current + 1) % sets.count]
        activeSet = next.id
        return next
    }

    public func nextSetName() -> String {
        let names = Set(sets.map(\.name))
        // The first set on a layout that already has boxes comes with a "Default" set.
        var n = (sets.isEmpty ? (boxes.isEmpty ? 0 : 1) : sets.count) + 1
        while names.contains("Set \(n)") { n += 1 }
        return "Set \(n)"
    }
}
