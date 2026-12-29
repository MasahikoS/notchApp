import MacNoPocketCore
import SwiftUI
#if canImport(Translation)
import Translation
#endif

/// On-device Speech transcription (`requiresOnDeviceRecognition = true`) + macOS 15+/26+ local Translation (Spec §2.12).
public struct VoiceModuleView: View {
    @Bindable public var store: VoiceStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @FocusState private var isEditorFocused: Bool

    public init(
        store: VoiceStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Controls row: Language picker | Record/Stop | Recording indicator | Translate | Clear
            HStack(spacing: 6) {
                ForEach(VoiceLanguage.allCases) { lang in
                    let selected = store.language == lang
                    Button {
                        if !store.isRecording {
                            store.language = lang
                            onFeedback()
                        }
                    } label: {
                        Text(lang.label)
                            .font(DesignTokens.microFont)
                            .foregroundStyle(selected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(selected ? DesignTokens.devBlue.opacity(0.28) : Color.white.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isRecording)
                }

                Button {
                    if store.isRecording {
                        store.stopRecording()
                        onFeedback()
                    } else {
                        Task {
                            await store.startRecording()
                            onFeedback()
                        }
                    }
                } label: {
                    Label(store.isRecording ? "停止" : "録音開始", systemImage: store.isRecording ? "stop.fill" : "mic.fill")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(PocketAccentButtonStyle(accent: store.isRecording ? DesignTokens.errorRed : DesignTokens.devBlue, compact: true))

                if store.isRecording {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(DesignTokens.errorRed)
                            .frame(width: 6, height: 6)
                        Text("端末内認識中")
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.errorRed)
                    }
                }

                Spacer(minLength: 0)

                Button {
                    store.triggerTranslation()
                    onFeedback()
                } label: {
                    Label("→ \(store.language.translationTarget.label)", systemImage: "translate")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(store.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isTranslating)

                if !store.transcript.isEmpty || !store.translatedText.isEmpty {
                    Button("クリア") {
                        store.clear()
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
                }
            }

            contentArea
        }
        .padding(DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .modifier(LocalTranslationBridgeModifier(store: store))
        .onChange(of: isEditorFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isEditorFocused {
                shellState.isTextInputActive = false
            }
            if store.isRecording {
                store.stopRecording()
            }
        }
    }

    @ViewBuilder
    private var contentArea: some View {
        switch store.permissionState {
        case .micDenied:
            ModuleStateView(
                state: .permissionDenied,
                title: "マイク権限が必要です",
                message: "システム設定 → プライバシーとセキュリティ → マイクで Macのポケットを許可してください。",
                systemImage: "mic.slash",
                accentColor: DesignTokens.errorRed,
                settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
            )
        case .speechDenied:
            ModuleStateView(
                state: .permissionDenied,
                title: "音声認識権限が必要です",
                message: "システム設定 → プライバシーとセキュリティ → 音声認識で許可してください（端末内処理のみ）。",
                systemImage: "lock.shield",
                accentColor: DesignTokens.errorRed,
                settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
            )
        case .onDeviceUnavailable(let reason):
            ModuleStateView(
                state: .error,
                title: "オンデバイス音声認識が利用できません",
                message: reason,
                systemImage: "exclamationmark.triangle",
                accentColor: DesignTokens.focusAmber,
                actionTitle: "戻る"
            ) {
                store.permissionState = .notRequested
            }
        case .ready, .notRequested:
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    TextEditor(text: $store.transcript)
                        .font(DesignTokens.captionFont)
                        .scrollContentBackground(.hidden)
                        .padding(5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.07))
                        )
                        .overlay(alignment: .topLeading) {
                            if store.transcript.isEmpty {
                                Text("録音開始を押すと端末内完結で文字起こしします（直接入力してローカル翻訳も可能）。")
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.tertiaryText)
                                    .padding(9)
                                    .allowsHitTesting(false)
                            }
                        }
                        .focused($isEditorFocused)

                    HStack {
                        if let err = store.errorMessage {
                            Text(err)
                                .font(DesignTokens.microFont)
                                .foregroundStyle(DesignTokens.errorRed)
                                .lineLimit(1)
                        } else {
                            Text("オンデバイス限定（外部送信なし）")
                                .font(DesignTokens.microFont)
                                .foregroundStyle(DesignTokens.tertiaryText)
                        }
                        Spacer(minLength: 0)
                        Button("原文コピー") {
                            store.copyTranscript()
                            onFeedback()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(store.transcript.isEmpty)
                    }
                }

                // Local translation output pane
                VStack(alignment: .leading, spacing: 4) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if store.isTranslating {
                                ProgressView()
                                    .controlSize(.small)
                                Text("ローカル翻訳中…")
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.secondaryText)
                            } else if !store.translatedText.isEmpty {
                                Text(store.translatedText)
                                    .font(DesignTokens.captionFont)
                                    .foregroundStyle(DesignTokens.primaryText)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else if let status = store.translationStatusMessage {
                                Text(status)
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.focusAmber)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text("macOS 15+ Translation フレームワークで端末内翻訳します。")
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.tertiaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(6)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.05))
                    )

                    HStack {
                        Spacer(minLength: 0)
                        Button("訳文コピー") {
                            store.copyTranslation()
                            onFeedback()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(store.translatedText.isEmpty)
                    }
                }
                .frame(width: 210)
            }
        }
    }
}

/// Bridges Apple's macOS 15+/26+ `TranslationSession` while falling back cleanly on macOS 14.
private struct LocalTranslationBridgeModifier: ViewModifier {
    @Bindable var store: VoiceStore

    func body(content: Content) -> some View {
        #if canImport(Translation)
        if #available(macOS 15.0, *) {
            content.modifier(MacOS15TranslationRunner(store: store))
        } else {
            content.onChange(of: store.translationTriggerID) { _, _ in
                store.isTranslating = false
                store.translationStatusMessage = "ローカル翻訳（TranslationSession）は macOS 15 以降で利用可能です。macOS 14 では文字起こしのみ対応しています。"
            }
        }
        #else
        content.onChange(of: store.translationTriggerID) { _, _ in
            store.isTranslating = false
            store.translationStatusMessage = "このビルド環境では Translation フレームワークが利用できません。"
        }
        #endif
    }
}

#if canImport(Translation)
@available(macOS 15.0, *)
private struct MacOS15TranslationRunner: ViewModifier {
    @Bindable var store: VoiceStore
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .onChange(of: store.translationTriggerID) { _, _ in
                let source = Locale.Language(identifier: store.language.rawValue)
                let target = Locale.Language(identifier: store.language.translationTarget.rawValue)
                if configuration?.source == source && configuration?.target == target {
                    configuration?.invalidate()
                } else {
                    configuration = TranslationSession.Configuration(source: source, target: target)
                }
            }
            .translationTask(configuration, action: Self.makeTranslationAction(store: store))
    }

    nonisolated private static func makeTranslationAction(
        store: VoiceStore
    ) -> @Sendable (TranslationSession) async -> Void {
        { session in
            let input = await MainActor.run {
                store.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard !input.isEmpty else {
                await MainActor.run { store.isTranslating = false }
                return
            }
            do {
                let response = try await session.translate(input)
                let translated = response.targetText
                await MainActor.run {
                    store.translatedText = translated
                    store.translationStatusMessage = nil
                    store.isTranslating = false
                }
            } catch {
                let detail = error.localizedDescription
                await MainActor.run {
                    store.isTranslating = false
                    store.translationStatusMessage = "ローカル翻訳に失敗しました（言語パック未導入の可能性）。「システム設定 → 一般 → 言語と地域 → 翻訳言語」で日本語／英語をダウンロードしてください。詳細: \(detail)"
                }
            }
        }
    }
}
#endif
