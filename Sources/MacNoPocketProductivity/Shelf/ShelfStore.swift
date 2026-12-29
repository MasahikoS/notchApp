import AppKit
import CoreGraphics
import Foundation
import Observation
import QuickLookThumbnailing

/// Display layout mode for the Shelf (`一時置き場`), persisted in `UserDefaults`.
public enum ShelfViewMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case list
    case grid

    public var id: String { rawValue }
}

/// Manages reference-only files in the Shelf.
/// Original files are NEVER moved, modified, or deleted by any operation here.
@Observable
@MainActor
public final class ShelfStore {
    private static let viewModeDefaultsKey = "MacNoPocket.shelfViewMode"

    public private(set) var items: [ShelfItem] = []
    public var quickLookURL: URL?
    public private(set) var thumbnails: [String: NSImage] = [:]
    public var viewMode: ShelfViewMode {
        didSet {
            defaults.set(viewMode.rawValue, forKey: Self.viewModeDefaultsKey)
        }
    }

    private let storage: LocalStorageManager
    private let defaults: UserDefaults
    private let fileName = "shelf.json"
    @ObservationIgnored nonisolated(unsafe) private var thumbnailTasks: [String: Task<Void, Never>] = [:]

    public init(
        storage: LocalStorageManager = LocalStorageManager(),
        defaults: UserDefaults = .standard
    ) {
        self.storage = storage
        self.defaults = defaults
        let storedMode = defaults.string(forKey: Self.viewModeDefaultsKey)
            .flatMap(ShelfViewMode.init(rawValue:)) ?? .list
        self.viewMode = storedMode
        self.items = storage.readJSON([ShelfItem].self, named: fileName) ?? []
    }

    deinit {
        for task in thumbnailTasks.values {
            task.cancel()
        }
    }

    @discardableResult
    public func addFiles(_ urls: [URL]) -> Int {
        var addedCount = 0
        var existingPaths = Set(items.map(\.filePath))

        for url in urls where url.isFileURL {
            let standardizedPath = url.standardizedFileURL.path
            guard !existingPaths.contains(standardizedPath) else { continue }
            guard FileManager.default.fileExists(atPath: standardizedPath) else { continue }

            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .nameKey])
            let size = values?.fileSize.map { Int64($0) }
            let name = values?.name ?? url.lastPathComponent

            let item = ShelfItem(
                filePath: standardizedPath,
                displayName: name,
                fileSizeBytes: size
            )
            items.insert(item, at: 0)
            existingPaths.insert(standardizedPath)
            addedCount += 1
            requestThumbnailIfNeeded(for: item)
        }

        if addedCount > 0 {
            persist()
        }
        return addedCount
    }

    public func remove(id: UUID) {
        if let item = items.first(where: { $0.id == id }) {
            thumbnailTasks.removeValue(forKey: item.filePath)?.cancel()
            thumbnails.removeValue(forKey: item.filePath)
            if quickLookURL?.path == item.filePath {
                quickLookURL = nil
            }
        }
        items.removeAll { $0.id == id }
        persist()
    }

    /// Clears only shelf references; never deletes original files on disk.
    public func clearAll() {
        for task in thumbnailTasks.values {
            task.cancel()
        }
        thumbnailTasks.removeAll()
        items.removeAll()
        thumbnails.removeAll()
        quickLookURL = nil
        persist()
    }

    /// Returns cached crisp thumbnail (or loads directly for image files if not yet generated),
    /// falling back to the system file icon.
    public func icon(for item: ShelfItem) -> NSImage {
        if let cached = thumbnails[item.filePath] {
            return cached
        }
        requestThumbnailIfNeeded(for: item)
        return NSWorkspace.shared.icon(forFile: item.filePath)
    }

    /// Injects a thumbnail image directly for deterministic headless preview rendering.
    public func setPreviewThumbnail(_ image: NSImage, for item: ShelfItem) {
        thumbnails[item.filePath] = image
    }

    public func revealInFinder(_ item: ShelfItem) {
        guard item.existsOnDisk else { return }
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    private func requestThumbnailIfNeeded(for item: ShelfItem) {
        let path = item.filePath
        let url = item.url
        guard thumbnails[path] == nil, thumbnailTasks[path] == nil, item.existsOnDisk else { return }

        let task = Task { [weak self] in
            let cgImage = await Self.generateThumbnailCGImage(for: url)
            guard !Task.isCancelled, let self else { return }
            self.thumbnailTasks.removeValue(forKey: path)
            guard let cgImage, self.items.contains(where: { $0.filePath == path }) else { return }
            self.thumbnails[path] = NSImage(cgImage: cgImage, size: NSSize(width: 64, height: 64))
        }
        thumbnailTasks[path] = task
    }

    nonisolated private static func generateThumbnailCGImage(for url: URL) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let request = QLThumbnailGenerator.Request(
                fileAt: url,
                size: CGSize(width: 128, height: 128),
                scale: 2.0,
                representationTypes: .thumbnail
            )
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                continuation.resume(returning: rep?.cgImage)
            }
        }
    }

    private func persist() {
        try? storage.writeJSON(items, named: fileName)
    }
}
