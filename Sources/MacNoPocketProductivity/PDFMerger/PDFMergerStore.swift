import AppKit
import Foundation
import Observation
import MacNoPocketCore

@Observable
@MainActor
public final class PDFMergerStore {
    public var items: [PDFMergeInputItem] = []
    public var viewState: ModuleViewState = .empty
    public var lastResult: PDFMergeResult?
    public var errorMessage: String?

    public init() {}

    public var totalPageCount: Int {
        items.reduce(0) { $0 + $1.pageCount }
    }

    @discardableResult
    public func addFiles(_ urls: [URL]) -> Int {
        var added = 0
        for url in urls {
            if let inspected = PDFMergerService.inspect(url: url) {
                items.append(inspected)
                added += 1
            }
        }
        return added
    }

    public func moveUp(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }), idx > 0 else { return }
        items.swapAt(idx, idx - 1)
    }

    public func moveDown(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }), idx < items.count - 1 else { return }
        items.swapAt(idx, idx + 1)
    }

    public func move(fromID: UUID, toID: UUID) {
        guard fromID != toID,
              let fromIdx = items.firstIndex(where: { $0.id == fromID }),
              let toIdx = items.firstIndex(where: { $0.id == toID }) else {
            return
        }
        let item = items.remove(at: fromIdx)
        items.insert(item, at: toIdx)
    }

    public func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    public func clear() {
        items.removeAll()
        lastResult = nil
        errorMessage = nil
        viewState = .empty
    }

    public func mergeAndSave(to outputURL: URL) async {
        viewState = .loading
        errorMessage = nil
        lastResult = nil

        do {
            lastResult = try await PDFMergerService.merge(items: items, outputURL: outputURL)
            viewState = .empty
        } catch {
            errorMessage = error.localizedDescription
            viewState = .error
        }
    }

    public func revealLastResultInFinder() {
        guard let url = lastResult?.outputURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
