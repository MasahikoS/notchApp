import CoreML
import Foundation
import Metal
import Vision

public enum OCRError: LocalizedError, Sendable {
    case unreadableImage
    case noTextDetected
    case capturePermissionDenied
    case captureFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage:
            return "画像を読み込めませんでした。"
        case .noTextDetected:
            return "画像内から文字を検出できませんでした。"
        case .capturePermissionDenied:
            return "画面収録の権限が許可されていません。システム設定で許可してください。"
        case .captureFailed(let detail):
            return "画面キャプチャに失敗しました: \(detail)"
        }
    }
}

/// On-device Japanese/English OCR powered solely by Apple Vision (zero network egress, Spec §2.4).
public enum OCRService {
    nonisolated private static func configureComputeDevicesIfNeeded(for request: VNRequest) {
        let metalDevice = MTLCreateSystemDefaultDevice()
        let shouldPreferCPU: Bool
        if let metalDevice {
            shouldPreferCPU = metalDevice.name.localizedCaseInsensitiveContains("paravirtual")
        } else {
            shouldPreferCPU = true
        }
        guard shouldPreferCPU else { return }

        if let stageDevices = try? request.supportedComputeStageDevices {
            for (stage, devices) in stageDevices {
                if let cpuDevice = devices.first(where: { device in
                    if case .cpu = device { return true }
                    return false
                }) {
                    request.setComputeDevice(cpuDevice, for: stage)
                }
            }
        }
    }

    nonisolated public static func recognizeText(fromImageURL url: URL) async throws -> String {
        let data = try Data(contentsOf: url)
        return try await recognizeText(fromImageData: data)
    }

    nonisolated public static func recognizeText(fromImageData data: Data) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["ja-JP", "en-US"]
            configureComputeDevicesIfNeeded(for: request)

            let handler = VNImageRequestHandler(data: data, options: [:])
            do {
                try handler.perform([request])
            } catch {
                throw OCRError.unreadableImage
            }

            let observations = request.results ?? []
            let lines = observations.compactMap { $0.topCandidates(1).first?.string }
            let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if joined.isEmpty {
                throw OCRError.noTextDetected
            }
            return joined
        }.value
    }

    /// Runs macOS built-in interactive screen region capture ONLY upon explicit user button click.
    /// Returns `nil` when the user cancels with Escape.
    nonisolated public static func captureScreenRegionToTempFile() async throws -> URL? {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("macnopocket-ocr-\(UUID().uuidString).png")

        return try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", tempURL.path]

            let stderrPipe = Pipe()
            process.standardError = stderrPipe

            try process.run()
            process.waitUntilExit()

            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrText = String(data: stderrData, encoding: .utf8) ?? ""

            if process.terminationStatus != 0 {
                if stderrText.localizedCaseInsensitiveContains("permission")
                    || stderrText.localizedCaseInsensitiveContains("not permitted")
                    || stderrText.localizedCaseInsensitiveContains("screen") {
                    throw OCRError.capturePermissionDenied
                }
                throw OCRError.captureFailed(stderrText.isEmpty ? "exit \(process.terminationStatus)" : stderrText)
            }

            guard FileManager.default.fileExists(atPath: tempURL.path),
                  let attrs = try? FileManager.default.attributesOfItem(atPath: tempURL.path),
                  let size = attrs[.size] as? NSNumber,
                  size.intValue > 0 else {
                return nil
            }
            return tempURL
        }.value
    }
}
