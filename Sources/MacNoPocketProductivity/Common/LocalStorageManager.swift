import Foundation

/// Local-only JSON and asset persistence under `~/Library/Application Support/MacNoPocket/`
/// with strict `0700` directory permissions (Spec §0).
public struct LocalStorageManager: Sendable {
    public let baseDirectory: URL

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.baseDirectory = appSupport.appendingPathComponent("MacNoPocket", isDirectory: true)
        }
    }

    public var clipboardImagesDirectory: URL {
        baseDirectory.appendingPathComponent("clipboard_images", isDirectory: true)
    }

    public func ensureDirectory(at url: URL) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } else {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        }
    }

    public func fileURL(named filename: String) -> URL {
        baseDirectory.appendingPathComponent(filename, isDirectory: false)
    }

    public func readJSON<T: Decodable>(_ type: T.Type, named filename: String) -> T? {
        let url = fileURL(named: filename)
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    public func writeJSON<T: Encodable>(_ value: T, named filename: String) throws {
        try ensureDirectory(at: baseDirectory)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: fileURL(named: filename), options: [.atomic])
    }
}
