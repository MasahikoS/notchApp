import MacNoPocketCore
import SwiftUI
import UniformTypeIdentifiers

public struct PDFMergerModuleView: View {
    @Bindable public var store: PDFMergerStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @State private var draggedItemID: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        store: PDFMergerStore,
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
                    allowedContentTypes: [.pdf, .image],
                    allowsMultipleSelection: true,
                    title: "結合する PDF / 画像を選択"
                )
                store.addFiles(urls)
            } label: {
                Label("PDF・画像を追加", systemImage: "plus")
            }
            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))

            Spacer(minLength: 0)

            if !store.items.isEmpty {
                Text("合計 \(store.totalPageCount) ページ")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.toolsCyan)
            }
        } content: {
            if store.viewState == .loading {
                ModuleStateView(
                    state: .loading,
                    title: "PDF を結合中…",
                    message: "元ファイルを変更せず、新しい PDF を生成しています。",
                    systemImage: "doc.on.doc",
                    accentColor: DesignTokens.toolsCyan
                )
            } else if store.viewState == .error {
                ModuleStateView(
                    state: .error,
                    title: "PDF 結合エラー",
                    message: store.errorMessage ?? "結合に失敗しました。",
                    systemImage: "exclamationmark.triangle",
                    accentColor: DesignTokens.errorRed,
                    actionTitle: "戻る"
                ) {
                    store.viewState = .empty
                    store.errorMessage = nil
                }
            } else if store.items.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "PDF 結合",
                    message: "複数の PDF や画像をドロップ／追加し、順番を入れ替えて単一 PDF に書き出せます。",
                    systemImage: "doc.on.doc",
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
                            ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                                itemRow(item, index: index)
                                    .onDrag {
                                        draggedItemID = item.id
                                        return NSItemProvider(object: item.id.uuidString as NSString)
                                    }
                                    .onDrop(of: [.plainText], delegate: PDFReorderDropDelegate(
                                        targetID: item.id,
                                        draggedItemID: $draggedItemID,
                                        store: store,
                                        reduceMotion: reduceMotion
                                    ))
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: DesignTokens.s8) {
                        if let result = store.lastResult {
                            Text("\(result.totalPageCount)p 保存完了")
                                .font(DesignTokens.microFont.monospacedDigit())
                                .foregroundStyle(DesignTokens.shelfMint)
                            Button("Finder") {
                                store.revealLastResultInFinder()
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

                        Button("結合して保存…") {
                            if let outputURL = FileDialogHelper.savePDF(shellState: shellState) {
                                Task {
                                    await store.mergeAndSave(to: outputURL)
                                    onFeedback()
                                }
                            }
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan, increaseContrast: increaseContrast))
                    }
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleFileDrop(providers)
        }
    }

    private func itemRow(_ item: PDFMergeInputItem, index: Int) -> some View {
        HStack(spacing: DesignTokens.s8) {
            Text("\(index + 1)")
                .font(DesignTokens.microFont.monospacedDigit())
                .foregroundStyle(DesignTokens.tertiaryText)
                .frame(width: 16)

            Image(systemName: item.isImage ? "photo" : "doc.richtext")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.toolsCyan)

            Text(item.displayName)
                .font(DesignTokens.captionFont)
                .foregroundStyle(DesignTokens.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 0)

            Text("\(item.pageCount)p")
                .font(DesignTokens.microFont.monospacedDigit())
                .foregroundStyle(DesignTokens.secondaryText)

            Button {
                store.moveUp(id: item.id)
            } label: {
                Image(systemName: "chevron.up").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.tertiaryText)
            .accessibilityLabel("上へ移動")

            Button {
                store.moveDown(id: item.id)
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.tertiaryText)
            .accessibilityLabel("下へ移動")

            Button {
                store.remove(id: item.id)
            } label: {
                Image(systemName: "xmark").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.tertiaryText)
            .accessibilityLabel("\(item.displayName)を除外")
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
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
                    if store.addFiles([url]) > 0 {
                        onFeedback()
                    }
                }
            }
        }
        return accepted
    }
}

private struct PDFReorderDropDelegate: DropDelegate {
    let targetID: UUID
    @Binding var draggedItemID: UUID?
    let store: PDFMergerStore
    let reduceMotion: Bool

    func dropEntered(info: DropInfo) {
        guard let draggedID = draggedItemID, draggedID != targetID else { return }
        withAnimation(MotionTokens.micro(reduceMotion: reduceMotion)) {
            store.move(fromID: draggedID, toID: targetID)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedItemID = nil
        return true
    }
}
