import Foundation
import UniformTypeIdentifiers

/// Reference-only entry stored in the temporary Shelf (never moves or deletes originals).
public struct ShelfItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let filePath: String
    public let displayName: String
    public let fileSizeBytes: Int64?
    public let addedAt: Date

    public init(
        id: UUID = UUID(),
        filePath: String,
        displayName: String,
        fileSizeBytes: Int64?,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.filePath = filePath
        self.displayName = displayName
        self.fileSizeBytes = fileSizeBytes
        self.addedAt = addedAt
    }

    public var url: URL {
        URL(fileURLWithPath: filePath)
    }

    public var existsOnDisk: Bool {
        FileManager.default.fileExists(atPath: filePath)
    }

    public var formattedSize: String {
        guard let bytes = fileSizeBytes else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: bytes)
    }

    public var contentType: UTType? {
        UTType(filenameExtension: url.pathExtension)
    }

    public var isImage: Bool {
        contentType?.conforms(to: .image) ?? false
    }

    public var isPDF: Bool {
        contentType?.conforms(to: .pdf) ?? false
    }
}
