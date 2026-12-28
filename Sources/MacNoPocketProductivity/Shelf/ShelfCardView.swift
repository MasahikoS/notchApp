import AppKit
import MacNoPocketCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// Compact mint-accented Shelf card plugged into Tab 1 (`ポケット`) left slot.
public struct ShelfCardView: View {
    @Bindable public var store: ShelfStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onSendToOCR: (URL) -> Void
    public let onSendToImageConverter: (URL) -> Void
    public let onSendToPDFMerger: (URL) -> Void
    public let onDropFeedback: () -> Void

    public init(
        store: ShelfStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        onSendToOCR: @escaping (URL) -> Void,
        onSendToImageConverter: @escaping (URL) -> Void,
        onSendToPDFMerger: @escaping (URL) -> Void,
        onDropFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.onSendToOCR = onSendToOCR
        self.onSendToImageConverter = onSendToImageConverter
        self.onSendToPDFMerger = onSendToPDFMerger
        self.onDropFeedback = onDropFeedback
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s4) {
                Circle()
                    .fill(DesignTokens.shelfMint)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
                Text("一時置き場")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.secondaryText)

                Spacer(minLength: 0)

                Text("\(store.items.count)")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(store.items.isEmpty ? DesignTokens.tertiaryText : DesignTokens.shelfMint)

                Button {
                    let urls = FileDialogHelper.pickFiles(
                        shellState: shellState,
                        allowedContentTypes: [.item],
                        allowsMultipleSelection: true,
                        title: "一時置き場に追加するファイルを選択"
                    )
                    if !urls.isEmpty {
                        store.addFiles(urls)
                        onDropFeedback()
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                .buttonStyle(.plain)
                .help("ファイルを追加（元ファイルは移動しません）")
                .accessibilityLabel("一時置き場にファイルを追加")

                if !store.items.isEmpty {
                    Button {
                        store.clearAll()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DesignTokens.tertiaryText)
                    }
                    .buttonStyle(.plain)
                    .help("一覧をクリア（元ファイルは削除しません）")
                    .accessibilityLabel("一時置き場の一覧をクリア")
                }
            }

            if store.items.isEmpty {
                emptyDropZone
            } else {
                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(store.items) { item in
                            shelfRow(item)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .concentricCardSurface(increaseContrast: increaseContrast)
        .quickLookPreview($store.quickLookURL)
        .onChange(of: store.quickLookURL) { _, newValue in
            shellState.isPopoverOrMenuPresented = (newValue != nil)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleProviders(providers)
        }
    }

    private var emptyDropZone: some View {
        VStack(spacing: DesignTokens.s8) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(shellState.isDraggingOverPanel ? DesignTokens.shelfMint : DesignTokens.secondaryText)
            Text(shellState.isDraggingOverPanel ? "ここにドロップ（参照）" : "ドロップまたは + で追加")
                .font(DesignTokens.captionFont)
                .foregroundStyle(shellState.isDraggingOverPanel ? DesignTokens.shelfMint : DesignTokens.secondaryText)
                .multilineTextAlignment(.center)
            Text("元ファイルは移動・削除しません")
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.tertiaryText)
                .multilineTextAlignment(.center)
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(
                cornerRadius: DesignTokens.concentricRadius(
                    outer: DesignTokens.expandedOuterRadius - DesignTokens.innerCardPadding,
                    inset: DesignTokens.s8,
                    minimum: 8
                ),
                style: .continuous
            )
            .strokeBorder(
                shellState.isDraggingOverPanel
                    ? DesignTokens.shelfMint.opacity(0.85)
                    : Color.white.opacity(increaseContrast ? 0.28 : 0.16),
                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
            )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("ファイル一時置き場。空の状態。ドロップまたは追加ボタンで参照登録できます")
    }

    private func shelfRow(_ item: ShelfItem) -> some View {
        HStack(spacing: DesignTokens.s8) {
            Image(nsImage: store.icon(for: item))
                .resizable()
                .scaledToFit()
                .frame(width: 22, height: 22)
                .opacity(item.existsOnDisk ? 1.0 : 0.45)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayName)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(item.existsOnDisk ? DesignTokens.primaryText : DesignTokens.errorRed)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.existsOnDisk ? item.formattedSize : "元ファイルが見つかりません")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                if item.existsOnDisk {
                    Button {
                        store.quickLookURL = item.url
                    } label: {
                        Image(systemName: "eye")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DesignTokens.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help("Quick Look プレビュー")
                    .accessibilityLabel("\(item.displayName)をプレビュー")
                }

                Menu {
                    if item.existsOnDisk {
                        Button("Quick Look で表示") { store.quickLookURL = item.url }
                        Button("Finder で表示") { store.revealInFinder(item) }
                        if item.isImage {
                            Divider()
                            Button("OCR で文字認識") { onSendToOCR(item.url) }
                            Button("画像形式を変換") { onSendToImageConverter(item.url) }
                            Button("PDF 結合へ送る") { onSendToPDFMerger(item.url) }
                        } else if item.isPDF {
                            Divider()
                            Button("PDF 結合へ送る") { onSendToPDFMerger(item.url) }
                        }
                        Divider()
                    }
                    Button("一覧から外す（元ファイル保持）", role: .destructive) {
                        store.remove(id: item.id)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DesignTokens.tertiaryText)
                        .frame(width: 14, height: 14)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 16)
                .accessibilityLabel("\(item.displayName)の操作メニュー")

                Button {
                    store.remove(id: item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DesignTokens.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("一覧から外す（元ファイルは消えません）")
                .accessibilityLabel("\(item.displayName)を一覧から外す")
            }
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.06))
        )
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
    }

    private func handleProviders(_ providers: [NSItemProvider]) -> Bool {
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
                        onDropFeedback()
                    }
                }
            }
        }
        return accepted
    }
}
