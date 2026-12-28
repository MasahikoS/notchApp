import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageExportFormat: String, CaseIterable, Identifiable, Sendable {
    case png
    case jpeg
    case heic
    case tiff
    case webp

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .heic: return "HEIC"
        case .tiff: return "TIFF"
        case .webp: return "WebP"
        }
    }

    public var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .tiff: return "tiff"
        case .webp: return "webp"
        }
    }

    public var utTypeIdentifier: String {
        switch self {
        case .png: return UTType.png.identifier
        case .jpeg: return UTType.jpeg.identifier
        case .heic: return UTType.heic.identifier
        case .tiff: return UTType.tiff.identifier
        case .webp: return "org.webmproject.webp"
        }
    }

    public var supportsLossyQuality: Bool {
        switch self {
        case .jpeg, .heic, .webp:
            return true
        case .png, .tiff:
            return false
        }
    }

    /// Queries ImageIO at runtime so unsupported encoders (e.g. WebP write on standard macOS) are honestly flagged.
    nonisolated public var isSupportedBySystemImageIO: Bool {
        guard let types = CGImageDestinationCopyTypeIdentifiers() as? [String] else {
            return false
        }
        return types.contains(utTypeIdentifier)
    }
}

public struct ImageConversionOptions: Sendable {
    public var format: ImageExportFormat
    public var quality: Double
    public var maxDimensionPixels: Int?
    public var outputDirectory: URL?

    public init(
        format: ImageExportFormat = .jpeg,
        quality: Double = 0.85,
        maxDimensionPixels: Int? = nil,
        outputDirectory: URL? = nil
    ) {
        self.format = format
        self.quality = min(1.0, max(0.1, quality))
        self.maxDimensionPixels = maxDimensionPixels
        self.outputDirectory = outputDirectory
    }
}

public struct ImageConversionResult: Equatable, Sendable {
    public let sourceURL: URL
    public let outputURL: URL
    public let outputWidth: Int
    public let outputHeight: Int
    public let outputSizeBytes: Int64
}

public enum ImageConverterError: LocalizedError, Sendable {
    case formatUnsupported(ImageExportFormat)
    case unreadableSource(String)
    case destinationCreationFailed(String)
    case finalizeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .formatUnsupported(let format):
            return "お使いの macOS 公開 API（ImageIO）は \(format.displayName) 形式の書き出しに非対応です。"
        case .unreadableSource(let name):
            return "\(name) を読み込めませんでした。"
        case .destinationCreationFailed(let name):
            return "\(name) の出力先を作成できませんでした。"
        case .finalizeFailed(let name):
            return "\(name) の変換保存に失敗しました。"
        }
    }
}

/// Non-destructive image format converter powered by ImageIO & CoreGraphics (Spec §2.5).
public enum ImageConverterService {
    /// Generates a unique output URL beside the source (or inside `outputDirectory`).
    /// Never overwrites existing files or the source file.
    nonisolated public static func uniqueOutputURL(
        for sourceURL: URL,
        format: ImageExportFormat,
        outputDirectory: URL?
    ) -> URL {
        let dir = outputDirectory ?? sourceURL.deletingLastPathComponent()
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let fm = FileManager.default

        var candidate = dir.appendingPathComponent("\(stem)_converted.\(format.fileExtension)")
        var suffix = 2
        while fm.fileExists(atPath: candidate.path) || candidate.standardizedFileURL == sourceURL.standardizedFileURL {
            candidate = dir.appendingPathComponent("\(stem)_converted_\(suffix).\(format.fileExtension)")
            suffix += 1
        }
        return candidate
    }

    nonisolated public static func convert(
        files: [URL],
        options: ImageConversionOptions
    ) async throws -> [ImageConversionResult] {
        guard options.format.isSupportedBySystemImageIO else {
            throw ImageConverterError.formatUnsupported(options.format)
        }

        return try await Task.detached(priority: .userInitiated) {
            var results: [ImageConversionResult] = []
            for sourceURL in files {
                let result = try convertSingle(sourceURL: sourceURL, options: options)
                results.append(result)
            }
            return results
        }.value
    }

    nonisolated private static func convertSingle(
        sourceURL: URL,
        options: ImageConversionOptions
    ) throws -> ImageConversionResult {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let originalCG = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ImageConverterError.unreadableSource(sourceURL.lastPathComponent)
        }

        let targetImage: CGImage
        if let maxDim = options.maxDimensionPixels, maxDim > 0 {
            targetImage = resizeIfNeeded(originalCG, maxDimension: maxDim)
        } else {
            targetImage = originalCG
        }

        let outURL = uniqueOutputURL(
            for: sourceURL,
            format: options.format,
            outputDirectory: options.outputDirectory
        )
        if let dir = options.outputDirectory {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        guard let destination = CGImageDestinationCreateWithURL(
            outURL as CFURL,
            options.format.utTypeIdentifier as CFString,
            1,
            nil
        ) else {
            throw ImageConverterError.destinationCreationFailed(outURL.lastPathComponent)
        }

        var properties: [CFString: Any] = [:]
        if options.format.supportsLossyQuality {
            properties[kCGImageDestinationLossyCompressionQuality] = options.quality
        }

        CGImageDestinationAddImage(destination, targetImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageConverterError.finalizeFailed(outURL.lastPathComponent)
        }

        let attrs = try? FileManager.default.attributesOfItem(atPath: outURL.path)
        let sizeBytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0

        return ImageConversionResult(
            sourceURL: sourceURL,
            outputURL: outURL,
            outputWidth: targetImage.width,
            outputHeight: targetImage.height,
            outputSizeBytes: sizeBytes
        )
    }

    nonisolated private static func resizeIfNeeded(_ image: CGImage, maxDimension: Int) -> CGImage {
        let w = image.width
        let h = image.height
        let longest = max(w, h)
        guard longest > maxDimension, w > 0, h > 0 else { return image }

        let scale = Double(maxDimension) / Double(longest)
        let newW = max(1, Int((Double(w) * scale).rounded()))
        let newH = max(1, Int((Double(h) * scale).rounded()))

        let colorSpace = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: newW,
            height: newH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: newW, height: newH))
        return ctx.makeImage() ?? image
    }
}
