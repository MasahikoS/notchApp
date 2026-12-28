import MacNoPocketCore
import SwiftUI
import UniformTypeIdentifiers

public struct OCRModuleView: View {
    @Bindable public var store: OCRStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onSaveAsSnippet: (String) -> Void
    public let onFeedback: () -> Void

    @FocusState private var isEditorFocused: Bool

    public init(
        store: OCRStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        onSaveAsSnippet: @escaping (String) -> Void,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.onSaveAsSnippet = onSaveAsSnippet
        self.onFeedback = onFeedback
    }

    public var body: some View {
        VStack(spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                Button {
                    if let url = FileDialogHelper.pickFiles(
                        shellState: shellState,
                        allowedContentTypes: [.image],
                        allowsMultipleSelection: false,
                        title: "OCR する画像を選択"
                    ).first {
                        Task { await store.recognize(url: url) }
                    }
                } label: {
                    Label("画像を選択", systemImage: "photo")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    Task { await store.recognizeFromClipboard() }
                } label: {
                    Label("クリップボード", systemImage: "doc.on.clipboard")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    Task { await store.captureRegionAndRecognize(shellState: shellState) }
                } label: {
                    Label("領域キャプチャ", systemImage: "viewfinder")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Spacer(minLength: 0)

                if !store.extractedText.isEmpty {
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: isEditorFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isEditorFocused {
                shellState.isTextInputActive = false
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers)
        }
    }

    @ViewBuilder
    private var contentArea: some View {
        switch store.viewState {
        case .loading:
            ModuleStateView(
                state: .loading,
                title: "端末内で文字を認識中…",
                message: "Vision フレームワークでローカル処理しています（外部送信なし）。",
                systemImage: "text.viewfinder",
                accentColor: DesignTokens.toolsCyan
            )
        case .permissionDenied:
            ModuleStateView(
                state: .permissionDenied,
                title: "画面収録の権限が必要です",
                message: store.errorMessage ?? "システム設定で画面収録を許可してください。",
                systemImage: "lock.shield",
                accentColor: DesignTokens.errorRed,
                settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
            )
        case .error:
            ModuleStateView(
                state: .error,
                title: "文字認識エラー",
                message: store.errorMessage ?? "処理に失敗しました。",
                systemImage: "exclamationmark.triangle",
                accentColor: DesignTokens.errorRed,
                actionTitle: "やり直す"
            ) {
                store.clear()
            }
        case .empty:
            if store.extractedText.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "OCR（端末内文字認識）",
                    message: "画像をドロップ／選択するか、明示操作で画面領域をキャプチャして日本語・英語テキストを抽出します。",
                    systemImage: "text.viewfinder",
                    accentColor: DesignTokens.toolsCyan
                )
            } else {
                VStack(alignment: .leading, spacing: DesignTokens.s8) {
                    TextEditor(text: $store.extractedText)
                        .font(DesignTokens.bodyFont)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.08))
                        )
                        .focused($isEditorFocused)

                    HStack {
                        Text(store.sourceDescription)
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.tertiaryText)
                            .lineLimit(1)
                        Spacer()
                        Button("定型文に保存") {
                            onSaveAsSnippet(store.extractedText)
                            onFeedback()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("コピー") {
                            store.copyExtractedText()
                            onFeedback()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(DesignTokens.toolsCyan)
                    }
                }
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
            let resolvedURL: URL?
            if let urlData = data as? Data {
                resolvedURL = URL(dataRepresentation: urlData, relativeTo: nil)
            } else if let directURL = data as? URL {
                resolvedURL = directURL
            } else {
                resolvedURL = nil
            }
            guard let url = resolvedURL else { return }
            Task { @MainActor in
                await store.recognize(url: url)
                onFeedback()
            }
        }
        return true
    }
}
