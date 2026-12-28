import AppKit
import Foundation
import Observation
import MacNoPocketCore

@Observable
@MainActor
public final class ImageConverterStore {
    public var selectedFiles: [URL] = []
    public var format: ImageExportFormat = .jpeg
    public var quality: Double = 0.85
    public var isResizeEnabled: Bool = false
    public var maxDimensionText: String = "1600"
    public var outputDirectory: URL?
    public var viewState: ModuleViewState = .empty
    public var results: [ImageConversionResult] = []
    public var errorMessage: String?

    public init() {}

    public func addFiles(_ urls: [URL]) {
        var existing = Set(selectedFiles.map { $0.standardizedFileURL.path })
        for url in urls where url.isFileURL {
            let path = url.standardizedFileURL.path
            guard !existing.contains(path) else { continue }
            selectedFiles.append(url)
            existing.insert(path)
        }
    }

    public func removeFile(at index: Int) {
        guard selectedFiles.indices.contains(index) else { return }
        selectedFiles.remove(at: index)
    }

    public func clear() {
        selectedFiles.removeAll()
        results.removeAll()
        errorMessage = nil
        viewState = .empty
    }

    public func convertAll() async {
        guard !selectedFiles.isEmpty else { return }
        viewState = .loading
        errorMessage = nil
        results.removeAll()

        let parsedMax = isResizeEnabled ? Int(maxDimensionText.trimmingCharacters(in: .whitespaces)) : nil
        let options = ImageConversionOptions(
            format: format,
            quality: quality,
            maxDimensionPixels: (parsedMax ?? 0) > 0 ? parsedMax : nil,
            outputDirectory: outputDirectory
        )

        do {
            results = try await ImageConverterService.convert(files: selectedFiles, options: options)
            viewState = .empty
        } catch {
            errorMessage = error.localizedDescription
            viewState = .error
        }
    }

    public func revealOutputsInFinder() {
        let urls = results.map(\.outputURL)
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
