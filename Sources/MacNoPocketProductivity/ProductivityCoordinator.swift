import Foundation
import Observation
import MacNoPocketCore

public enum ProductivityToolTab: String, CaseIterable, Identifiable, Sendable {
    case clipboard
    case snippets
    case ocr
    case imageConverter
    case pdfMerger

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .clipboard: return "履歴"
        case .snippets: return "定型文"
        case .ocr: return "OCR"
        case .imageConverter: return "画像変換"
        case .pdfMerger: return "PDF結合"
        }
    }

    public var systemImage: String {
        switch self {
        case .clipboard: return "doc.on.clipboard"
        case .snippets: return "text.badge.plus"
        case .ocr: return "text.viewfinder"
        case .imageConverter: return "photo.on.rectangle.angled"
        case .pdfMerger: return "doc.append"
        }
    }
}

/// Coordinates all 6 Productivity modules and cross-module handoffs (Shelf -> OCR / Convert / PDF).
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

    public var activeToolTab: ProductivityToolTab = .clipboard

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

    public func handleDroppedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        switch shellState.selectedTab {
        case .tools:
            switch activeToolTab {
            case .ocr:
                if let first = urls.first {
                    Task { await ocr.recognize(url: first) }
                }
            case .imageConverter:
                imageConverter.addFiles(urls)
            case .pdfMerger:
                pdfMerger.addFiles(urls)
            case .clipboard, .snippets:
                shelf.addFiles(urls)
            }
        default:
            shelf.addFiles(urls)
        }
    }

    public func sendToOCR(url: URL) {
        shellState.selectedTab = .tools
        activeToolTab = .ocr
        Task { await ocr.recognize(url: url) }
    }

    public func sendToImageConverter(url: URL) {
        shellState.selectedTab = .tools
        activeToolTab = .imageConverter
        imageConverter.addFiles([url])
    }

    public func sendToPDFMerger(url: URL) {
        shellState.selectedTab = .tools
        activeToolTab = .pdfMerger
        pdfMerger.addFiles([url])
    }

    public func saveOCRResultAsSnippet(text: String) {
        let previewTitle = text
            .split(separator: "\n")
            .first
            .map { String($0.prefix(24)) } ?? "OCR 抽出テキスト"
        snippets.add(title: previewTitle, body: text, category: "OCR")
        activeToolTab = .snippets
    }
}
