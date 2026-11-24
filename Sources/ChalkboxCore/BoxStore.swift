import Foundation

public enum BoxStoreError: Error, CustomStringConvertible, Equatable {
    case unsupportedVersion(Int)
    case invalidJSON(String)

    public var description: String {
        switch self {
        case .unsupportedVersion(let v):
            "boxes.json has version \(v); this build supports up to \(BoxesConfig.currentVersion)"
        case .invalidJSON(let detail):
            "boxes.json could not be read: \(detail)"
        }
    }
}

/// Loads and saves `BoxesConfig` as pretty-printed JSON, written atomically.
public struct BoxStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// `~/Library/Application Support/Chalkbox/boxes.json`
    public static var defaultURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Chalkbox", isDirectory: true)
            .appendingPathComponent("boxes.json")
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Returns nil when the file does not exist.
    public func load() throws -> BoxesConfig? {
        guard exists else { return nil }
        let data = try Data(contentsOf: url)
        return try Self.decode(data)
    }

    public func save(_ config: BoxesConfig) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Self.encode(config).write(to: url, options: .atomic)
    }

    public static func encode(_ config: BoxesConfig) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(config)
    }

    public static func decode(_ data: Data) throws -> BoxesConfig {
        let version: Int
        do {
            struct Header: Decodable { var version: Int? }
            version = try JSONDecoder().decode(Header.self, from: data).version ?? 1
        } catch {
            throw BoxStoreError.invalidJSON(Self.describe(error))
        }
        guard version <= BoxesConfig.currentVersion else {
            throw BoxStoreError.unsupportedVersion(version)
        }
        // Future migrations go here, keyed on `version`.
        do {
            var config = try JSONDecoder().decode(BoxesConfig.self, from: data)
            config.version = BoxesConfig.currentVersion
            return config
        } catch {
            throw BoxStoreError.invalidJSON(Self.describe(error))
        }
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let ctx),
             DecodingError.keyNotFound(_, let ctx),
             DecodingError.typeMismatch(_, let ctx),
             DecodingError.valueNotFound(_, let ctx):
            let path = ctx.codingPath.map(\.stringValue).joined(separator: ".")
            return path.isEmpty ? ctx.debugDescription : "\(path): \(ctx.debugDescription)"
        default:
            return error.localizedDescription
        }
    }
}
