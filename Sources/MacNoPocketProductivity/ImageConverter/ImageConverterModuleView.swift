import MacNoPocketCore
import SwiftUI
import UniformTypeIdentifiers

public struct ImageConverterModuleView: View {
    @Bindable public var store: ImageConverterStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @FocusState private var isDimensionFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        store: ImageConverterStore,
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
        PocketModulePageTemplate {
            Button {
                let urls = FileDialogHelper.pickFiles(
                    shellState: shellState,
                    allowedContentTypes: [.image],
                    allowsMultipleSelection: true,
                    title: "変換する画像を選択"
                )
                store.addFiles(urls)
            } label: {
                Label("画像を追加", systemImage: "plus")
            }
            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))

            Picker("形式", selection: $store.format) {
                ForEach(ImageExportFormat.allCases) { fmt in
                    Text(fmt.isSupportedBySystemImageIO ? fmt.displayName : "\(fmt.displayName)（非対応）")
                        .tag(fmt)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 92)

            if store.format.supportsLossyQuality {
                HStack(spacing: DesignTokens.s4) {
                    Text("\(Int((store.quality * 100).rounded()))%")
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                        .frame(width: 30, alignment: .trailing)
                    PocketSlimSlider(
                        value: store.quality,
                        range: 0.1...1.0,
                        step: 0.05,
                        fill: AnyShapeStyle(DesignTokens.toolsCyan.opacity(0.90)),
                        increaseContrast: increaseContrast,
                        reduceMotion: reduceMotion,
                        accessibilityLabel: "画質",
                        onChanged: { newQuality in
                            store.quality = newQuality
                        }
                    )
                    .frame(width: 66)
                }
            }

            Toggle("リサイズ", isOn: $store.isResizeEnabled)
                .toggleStyle(.checkbox)
                .controlSize(.mini)
                .font(DesignTokens.microFont)

            if store.isResizeEnabled {
                HStack(spacing: 3) {
                    TextField("1600", text: $store.maxDimensionText)
                        .textFieldStyle(.plain)
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.primaryText)
                        .frame(width: 36)
                        .focused($isDimensionFocused)
                    Text("px")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.tertiaryText)
                }
                .padding(.horizontal, 6)
                .frame(height: 24)
                .pocketInputSurface(
                    isFocused: isDimensionFocused,
                    accent: DesignTokens.toolsCyan,
                    increaseContrast: increaseContrast,
                    reduceMotion: reduceMotion
                )
            }

            Spacer(minLength: 0)
        } content: {
            if store.viewState == .loading {
                ModuleStateView(
                    state: .loading,
                    title: "画像を変換中…",
                    message: "元ファイルは上書きせず、別名で書き出しています。",
                    systemImage: "photo.stack",
                    accentColor: DesignTokens.toolsCyan
                )
            } else if store.viewState == .error {
                ModuleStateView(
                    state: .error,
                    title: "変換エラー",
                    message: store.errorMessage ?? "変換に失敗しました。",
                    systemImage: "exclamationmark.triangle",
                    accentColor: DesignTokens.errorRed,
                    actionTitle: "戻る"
                ) {
                    store.viewState = .empty
                    store.errorMessage = nil
                }
            } else if store.selectedFiles.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "画像変換",
                    message: "画像をドロップ／追加し、PNG / JPEG / HEIC / TIFF へ別名保存できます（WebP は環境依存）。",
                    systemImage: "photo",
                    accentColor: DesignTokens.toolsCyan,
                    isDragHighlighted: shellState.isDraggingOverPanel
                )
                .overlay(
                    Group {
                        if shellState.isDraggingOverPanel {
                            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                                .strokeBorder(
                                    DesignTokens.toolsCyan.opacity(0.80),
                                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                                )
                        }
                    }
                )
            } else {
                VStack(spacing: DesignTokens.s8) {
                    ScrollView {
                        LazyVStack(spacing: DesignTokens.s4) {
                            ForEach(Array(store.selectedFiles.enumerated()), id: \.element) { idx, url in
                                HStack(spacing: DesignTokens.s8) {
                                    Image(systemName: "photo")
                                        .font(.system(size: 11))
                                        .foregroundStyle(DesignTokens.toolsCyan)
                                    Text(url.lastPathComponent)
                                        .font(DesignTokens.captionFont)
                                        .foregroundStyle(DesignTokens.primaryText)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 0)
                                    Button {
                                        store.removeFile(at: idx)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 10))
                                            .foregroundStyle(DesignTokens.tertiaryText)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, DesignTokens.s8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                                        .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
                                )
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: DesignTokens.s8) {
                        Button(store.outputDirectory?.lastPathComponent ?? "元フォルダに別名保存") {
                            if let picked = FileDialogHelper.pickFolder(
                                shellState: shellState,
                                title: "出力先フォルダを選択"
                            ) {
                                store.outputDirectory = picked
                            }
                        }
                        .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))

                        if !store.results.isEmpty {
                            Text("\(store.results.count) 件保存完了")
                                .font(DesignTokens.microFont.monospacedDigit())
                                .foregroundStyle(DesignTokens.shelfMint)
                            Button("Finder") {
                                store.revealOutputsInFinder()
                            }
                            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                        }

                        Spacer(minLength: 0)

                        Button("クリア") {
                            store.clear()
                        }
                        .buttonStyle(.plain)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.tertiaryText)

                        Button("変換を実行") {
                            Task {
                                await store.convertAll()
                                onFeedback()
                            }
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan, increaseContrast: increaseContrast))
                        .disabled(!store.format.isSupportedBySystemImageIO)
                    }
                }
            }
        }
        .onChange(of: isDimensionFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isDimensionFocused {
                shellState.isTextInputActive = false
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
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
                    store.addFiles([url])
                    onFeedback()
                }
            }
        }
        return accepted
    }
}
