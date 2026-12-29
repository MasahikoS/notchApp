import Foundation
import MacNoPocketCore
import Observation

/// Coordinates all 6 Productivity modules and cross-module handoffs using first-class `PocketTab`s.
@Observable
@MainActor
public final class ProductivityCoordinator {
    public let storage: LocalStorageManager
    public let shelf: ShelfStore
    public let clipboard: ClipboardStore
    public let snippets: SnippetStore
    public let ocr: OCRStore
    public let imageConverter: ImageConverterStore
    public let pdfMerger: PDFMergerStore

    /// Optional callback allowing hidden target tabs (e.g. OCR/Snippets) to auto-enable & open when invoked.
    @ObservationIgnored public var onRequestOpenTab: ((PocketTab) -> Void)?

    private let shellState: PocketShellState
    private let haptics: HapticsService

    public init(
        shellState: PocketShellState,
        haptics: HapticsService,
        storage: LocalStorageManager = LocalStorageManager()
    ) {
        self.shellState = shellState
        self.haptics = haptics
        self.storage = storage
        self.shelf = ShelfStore(storage: storage)
        self.clipboard = ClipboardStore(storage: storage)
        self.snippets = SnippetStore(storage: storage)
        self.ocr = OCRStore()
        self.imageConverter = ImageConverterStore()
        self.pdfMerger = PDFMergerStore()
    }

    public func triggerFeedback() {
        haptics.trigger(.stateChange)
    }

    public func triggerDropFeedback() {
        haptics.trigger(.dropSuccess)
    }

    public func triggerForcePreviewHaptic() {
        haptics.trigger(.forcePreview)
    }

    public func handleDroppedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        switch shellState.selectedTab {
        case .ocr:
            if let first = urls.first {
                Task { await ocr.recognize(url: first) }
            }
        case .imageConverter:
            imageConverter.addFiles(urls)
        case .pdfMerger:
            pdfMerger.addFiles(urls)
        default:
            shelf.addFiles(urls)
        }
    }

    public func sendToOCR(url: URL) {
        requestTab(.ocr)
        Task { await ocr.recognize(url: url) }
    }

    public func sendToImageConverter(url: URL) {
        imageConverter.addFiles([url])
        requestTab(.imageConverter)
    }

    public func sendToPDFMerger(url: URL) {
        pdfMerger.addFiles([url])
        requestTab(.pdfMerger)
    }

    public func saveOCRResultAsSnippet(text: String) {
        let previewTitle = text
            .split(separator: "\n")
            .first
            .map { String($0.prefix(24)) } ?? "OCR 抽出テキスト"
        snippets.add(title: previewTitle, body: text, category: "OCR")
        requestTab(.snippets)
    }

    private func requestTab(_ tab: PocketTab) {
        if let onRequestOpenTab {
            onRequestOpenTab(tab)
        } else {
            shellState.selectedTab = tab
        }
    }
}
