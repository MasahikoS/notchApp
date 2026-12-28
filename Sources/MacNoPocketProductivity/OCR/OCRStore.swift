import AppKit
import Foundation
import Observation
import MacNoPocketCore

@Observable
@MainActor
public final class OCRStore {
    public var viewState: ModuleViewState = .empty
    public var extractedText: String = ""
    public var sourceDescription: String = ""
    public var errorMessage: String?

    public init() {}

    public func recognize(url: URL) async {
        viewState = .loading
        errorMessage = nil
        sourceDescription = url.lastPathComponent
        do {
            let text = try await OCRService.recognizeText(fromImageURL: url)
            extractedText = text
            viewState = .empty // content rendered when extractedText non-empty
        } catch let error as OCRError {
            errorMessage = error.localizedDescription
            viewState = .error
        } catch {
            errorMessage = error.localizedDescription
            viewState = .error
        }
    }

    public func recognizeFromClipboard() async {
        let pasteboard = NSPasteboard.general
        guard let image = NSImage(pasteboard: pasteboard),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            errorMessage = "クリップボード内に画像が見つかりませんでした。"
            viewState = .error
            return
        }

        viewState = .loading
        errorMessage = nil
        sourceDescription = "クリップボード画像"
        do {
            let text = try await OCRService.recognizeText(fromImageData: png)
            extractedText = text
            viewState = .empty
        } catch let error as OCRError {
            errorMessage = error.localizedDescription
            viewState = .error
        } catch {
            errorMessage = error.localizedDescription
            viewState = .error
        }
    }

    public func captureRegionAndRecognize(shellState: PocketShellState) async {
        shellState.isPopoverOrMenuPresented = true
        defer { shellState.isPopoverOrMenuPresented = false }

        do {
            guard let tempURL = try await OCRService.captureScreenRegionToTempFile() else {
                return
            }
            defer { try? FileManager.default.removeItem(at: tempURL) }
            await recognize(url: tempURL)
            sourceDescription = "画面領域キャプチャ"
        } catch OCRError.capturePermissionDenied {
            errorMessage = OCRError.capturePermissionDenied.localizedDescription
            viewState = .permissionDenied
        } catch {
            errorMessage = error.localizedDescription
            viewState = .error
        }
    }

    public func copyExtractedText() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(extractedText, forType: .string)
    }

    public func clear() {
        extractedText = ""
        sourceDescription = ""
        errorMessage = nil
        viewState = .empty
    }
}
