import AppKit
import AVFoundation
import Foundation
import MacNoPocketCore
import Observation
import Speech

public enum VoiceLanguage: String, CaseIterable, Identifiable, Sendable {
    case japanese = "ja-JP"
    case english = "en-US"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .japanese: return "日本語"
        case .english: return "English"
        }
    }

    public var translationTarget: VoiceLanguage {
        switch self {
        case .japanese: return .english
        case .english: return .japanese
        }
    }
}

public enum VoicePermissionState: Equatable, Sendable {
    case ready
    case notRequested
    case micDenied
    case speechDenied
    case onDeviceUnavailable(String)
}

/// Strictly on-device Speech recognizer (`requiresOnDeviceRecognition = true`, Spec §2.12).
/// Requests Microphone & Speech permissions Just-in-Time only when the user clicks Start Recording.
@Observable
@MainActor
public final class VoiceStore {
    public var language: VoiceLanguage = .japanese
    public var transcript: String = ""
    public var translatedText: String = ""
    public var translationStatusMessage: String?
    public var isRecording: Bool = false
    public var isTranslating: Bool = false
    public var permissionState: VoicePermissionState = .notRequested
    public var errorMessage: String?
    public var translationTriggerID: Int = 0

    @ObservationIgnored private let captureSession = VoiceCapturePipeline()

    public init() {}

    public func startRecording() async {
        guard !isRecording else { return }
        errorMessage = nil

        let micGranted = await Self.requestMicrophoneAccess()
        guard micGranted else {
            permissionState = .micDenied
            return
        }

        let speechStatus = await Self.requestSpeechAccess()
        guard speechStatus == .authorized else {
            permissionState = .speechDenied
            return
        }

        let locale = Locale(identifier: language.rawValue)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            permissionState = .onDeviceUnavailable("この言語（\(language.label)）の音声認識エンジンが利用できません。")
            return
        }

        guard recognizer.supportsOnDeviceRecognition else {
            permissionState = .onDeviceUnavailable("端末内（オンデバイス）音声認識パックが未導入です。システム設定 → キーボード → 音声入力でオフライン言語をダウンロードしてください。")
            return
        }

        permissionState = .ready
        isRecording = true

        do {
            try captureSession.start(
                recognizer: recognizer,
                onResult: { [weak self] text in
                    Task { @MainActor [weak self] in
                        self?.transcript = text
                    }
                },
                onError: { [weak self] message in
                    Task { @MainActor [weak self] in
                        self?.errorMessage = message
                        self?.stopRecording()
                    }
                }
            )
        } catch {
            errorMessage = error.localizedDescription
            stopRecording()
        }
    }

    public func stopRecording() {
        captureSession.stop()
        isRecording = false
    }

    public func triggerTranslation() {
        guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        translatedText = ""
        translationStatusMessage = nil
        isTranslating = true
        translationTriggerID += 1
    }

    public func copyTranscript() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(transcript, forType: .string)
    }

    public func copyTranslation() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(translatedText, forType: .string)
    }

    public func clear() {
        stopRecording()
        transcript = ""
        translatedText = ""
        translationStatusMessage = nil
        errorMessage = nil
    }

    /// Runs ObjC completion handler inside a `nonisolated` helper to prevent Swift 6.1 `@MainActor` isolation traps.
    nonisolated private static func requestMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }

    nonisolated private static func requestSpeechAccess() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        guard current == .notDetermined else { return current }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}

/// Nonisolated AVAudioEngine + SFSpeechAudioBufferRecognitionRequest pipeline so audio tap callbacks never trap on MainActor.
private final class VoiceCapturePipeline: @unchecked Sendable {
    private let lock = NSLock()
    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func start(
        recognizer: SFSpeechRecognizer,
        onResult: @escaping @Sendable (String) -> Void,
        onError: @escaping @Sendable (String) -> Void
    ) throws {
        stop()

        let engine = AVAudioEngine()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        // Strictly on-device recognition (Spec §2.12 — never uploads user voice to cloud servers).
        req.requiresOnDeviceRecognition = true

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            req.append(buffer)
        }

        engine.prepare()
        try engine.start()

        let recognitionTask = recognizer.recognitionTask(with: req) { result, error in
            if let result {
                onResult(result.bestTranscription.formattedString)
            }
            if let error {
                onError(error.localizedDescription)
            }
        }

        lock.lock()
        self.audioEngine = engine
        self.request = req
        self.task = recognitionTask
        lock.unlock()
    }

    func stop() {
        lock.lock()
        let engine = audioEngine
        let req = request
        let t = task
        audioEngine = nil
        request = nil
        task = nil
        lock.unlock()

        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        req?.endAudio()
        t?.cancel()
    }
}
