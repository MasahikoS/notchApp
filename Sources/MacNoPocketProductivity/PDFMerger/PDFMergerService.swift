import AppKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public struct PDFMergeInputItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let url: URL
    public let displayName: String
    public let pageCount: Int
    public let isImage: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        displayName: String,
        pageCount: Int,
        isImage: Bool
    ) {
        self.id = id
        self.url = url
        self.displayName = displayName
        self.pageCount = pageCount
        self.isImage = isImage
    }
}

public struct PDFMergeResult: Equatable, Sendable {
    public let outputURL: URL
    public let totalPageCount: Int
    public let outputSizeBytes: Int64
}

public enum PDFMergerError: LocalizedError, Sendable {
    case noInputs
    case unreadableFile(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noInputs:
            return "結合する PDF または画像を追加してください。"
        case .unreadableFile(let name):
            return "\(name) を読み込めませんでした。"
        case .writeFailed(let name):
            return "\(name) の書き出しに失敗しました。"
        }
    }
}

/// Non-destructive PDF + image merger powered by Apple PDFKit (Spec §2.6).
public enum PDFMergerService {
    nonisolated public static func inspect(url: URL) -> PDFMergeInputItem? {
        guard url.isFileURL else { return nil }
        let extType = UTType(filenameExtension: url.pathExtension)

        if extType?.conforms(to: .pdf) == true {
            guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return nil }
            return PDFMergeInputItem(
                url: url,
                displayName: url.lastPathComponent,
                pageCount: doc.pageCount,
                isImage: false
            )
        }

        if extType?.conforms(to: .image) == true {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  CGImageSourceGetCount(source) > 0 else {
                return nil
            }
            return PDFMergeInputItem(
                url: url,
                displayName: url.lastPathComponent,
                pageCount: 1,
                isImage: true
            )
        }

        return nil
    }

    /// Merges inputs in order into a new PDF file without altering any source file.
    nonisolated public static func merge(
        items: [PDFMergeInputItem],
        outputURL: URL
    ) async throws -> PDFMergeResult {
        guard !items.isEmpty else {
            throw PDFMergerError.noInputs
        }

        return try await Task.detached(priority: .userInitiated) {
            let outputDocument = PDFDocument()
            var insertIndex = 0

            for item in items {
                if item.isImage {
                    guard let image = NSImage(contentsOf: item.url),
                          let page = PDFPage(image: image) else {
                        throw PDFMergerError.unreadableFile(item.displayName)
                    }
                    outputDocument.insert(page, at: insertIndex)
                    insertIndex += 1
                } else {
                    guard let sourceDoc = PDFDocument(url: item.url) else {
                        throw PDFMergerError.unreadableFile(item.displayName)
                    }
                    for pageIndex in 0..<sourceDoc.pageCount {
                        if let page = sourceDoc.page(at: pageIndex) {
                            outputDocument.insert(page, at: insertIndex)
                            insertIndex += 1
                        }
                    }
                }
            }

            let parentDir = outputURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

            guard outputDocument.write(to: outputURL) else {
                throw PDFMergerError.writeFailed(outputURL.lastPathComponent)
            }

            let attrs = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
            let sizeBytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0

            return PDFMergeResult(
                outputURL: outputURL,
                totalPageCount: outputDocument.pageCount,
                outputSizeBytes: sizeBytes
            )
        }.value
    }
}
