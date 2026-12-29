import AppKit
import MacNoPocketCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// Reference-only Shelf (`一時置き場`) supporting both List and Thumbnail Grid modes
/// on the unified `36pt` toolbar page template. Original files are never moved or deleted.
public struct ShelfCardView: View {
    @Bindable public var store: ShelfStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onSendToOCR: (URL) -> Void
    public let onSendToImageConverter: (URL) -> Void
    public let onSendToPDFMerger: (URL) -> Void
    public let onDropFeedback: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        PocketModulePageTemplate {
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
                Label("ファイルを追加", systemImage: "plus")
            }
            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
            .help("ファイルを追加（元ファイルは移動しません）")
            .accessibilityLabel("一時置き場にファイルを追加")

            if !store.items.isEmpty {
                Text("\(store.items.count) 件")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.shelfMint)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(Capsule().fill(DesignTokens.shelfMint.opacity(0.14)))
            }

            Spacer(minLength: 0)

            viewModeToggle

            if !store.items.isEmpty {
                Button("クリア") {
                    store.clearAll()
                }
                .buttonStyle(.plain)
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.tertiaryText)
                .help("一覧をクリア（元ファイルは削除しません）")
                .accessibilityLabel("一時置き場の一覧をクリア")
            }
        } content: {
            if store.items.isEmpty {
                emptyDropZone
            } else {
                ScrollView {
                    switch store.viewMode {
                    case .list:
                        LazyVStack(spacing: DesignTokens.s4) {
                            ForEach(store.items) { item in
                                shelfRow(item)
                            }
                        }
                    case .grid:
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 92, maximum: 112), spacing: DesignTokens.s8)],
                            spacing: DesignTokens.s8
                        ) {
                            ForEach(store.items) { item in
                                shelfGridTile(item)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .quickLookPreview($store.quickLookURL)
        .onChange(of: store.quickLookURL) { _, newValue in
            shellState.isPopoverOrMenuPresented = (newValue != nil)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleProviders(providers)
        }
    }

    private var viewModeToggle: some View {
        HStack(spacing: 2) {
            modeSegmentButton(mode: .list, systemImage: "list.bullet", label: "一覧表示")
            modeSegmentButton(mode: .grid, systemImage: "square.grid.2x2", label: "サムネイルグリッド表示")
        }
        .padding(2)
        .frame(height: DesignTokens.toolbarButtonHeight)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
        )
        .overlay(
            Group {
                if increaseContrast {
                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                        .strokeBorder(DesignTokens.controlSurfaceStroke(increaseContrast: true), lineWidth: 0.75)
                }
            }
        )
    }

    private func modeSegmentButton(mode: ShelfViewMode, systemImage: String, label: String) -> some View {
        let isSelected = store.viewMode == mode
        return Button {
            withAnimation(MotionTokens.micro(reduceMotion: reduceMotion)) {
                store.viewMode = mode
            }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? DesignTokens.shelfMint : DesignTokens.secondaryText)
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? DesignTokens.shelfMint.opacity(increaseContrast ? 0.28 : 0.20) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var emptyDropZone: some View {
        let isDragging = shellState.isDraggingOverPanel
        return VStack(spacing: DesignTokens.s8) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(isDragging ? DesignTokens.shelfMint : DesignTokens.secondaryText)
                .scaleEffect(isDragging && !reduceMotion ? 1.06 : 1.0)
                .frame(width: 24, height: 24)
            VStack(spacing: DesignTokens.s4) {
                Text(isDragging ? "ここにドロップして参照追加" : "一時置き場")
                    .font(DesignTokens.titleFont)
                    .foregroundStyle(isDragging ? DesignTokens.shelfMint : DesignTokens.primaryText)
                    .lineLimit(1)
                Text("ファイルをドロップまたは「+ ファイルを追加」。元ファイルは移動・削除しません。")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, DesignTokens.s16)
        .padding(.vertical, DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .overlay(
            Group {
                if isDragging {
                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                        .strokeBorder(
                            DesignTokens.shelfMint.opacity(0.85),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                        )
                }
            }
        )
        .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isDragging)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("一時置き場。空の状態。ドロップまたは追加ボタンで参照登録できます")
    }

    private func shelfRow(_ item: ShelfItem) -> some View {
        HStack(spacing: DesignTokens.s8) {
            Button {
                if item.existsOnDisk {
                    store.quickLookURL = item.url
                }
            } label: {
                HStack(spacing: DesignTokens.s8) {
                    Image(nsImage: store.icon(for: item))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 20, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.nestedThumbnailRadius, style: .continuous))
                        .opacity(item.existsOnDisk ? 1.0 : 0.45)

                    Text(item.displayName)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(item.existsOnDisk ? DesignTokens.primaryText : DesignTokens.errorRed)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 0)

                    Text(item.existsOnDisk ? item.formattedSize : "元ファイルなし")
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.tertiaryText)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("クリックで Quick Look プレビュー")

            HStack(spacing: 4) {
                itemActionMenu(item)

                Button {
                    store.remove(id: item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(DesignTokens.tertiaryText)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
                .help("一覧から外す（元ファイルは消えません）")
                .accessibilityLabel("\(item.displayName)を一覧から外す")
            }
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
        .contextMenu {
            itemMenuButtons(item)
        }
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
    }

    private func shelfGridTile(_ item: ShelfItem) -> some View {
        VStack(spacing: DesignTokens.s4) {
            ZStack(alignment: .top) {
                Button {
                    if item.existsOnDisk {
                        store.quickLookURL = item.url
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: DesignTokens.nestedThumbnailRadius, style: .continuous)
                            .fill(Color.white.opacity(increaseContrast ? 0.08 : 0.04))

                        Image(nsImage: store.icon(for: item))
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .padding(DesignTokens.s4)
                            .opacity(item.existsOnDisk ? 1.0 : 0.45)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("クリックで Quick Look プレビュー")

                HStack {
                    itemActionMenu(item)
                        .padding(3)
                        .background(Circle().fill(Color.black.opacity(0.60)))
                    Spacer(minLength: 0)
                    Button {
                        store.remove(id: item.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .frame(width: 16, height: 16)
                            .background(Circle().fill(Color.black.opacity(0.60)))
                    }
                    .buttonStyle(.plain)
                    .help("一覧から外す（元ファイルは消えません）")
                    .accessibilityLabel("\(item.displayName)を一覧から外す")
                }
                .padding(3)
            }

            VStack(spacing: 1) {
                Text(item.displayName)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(item.existsOnDisk ? DesignTokens.primaryText : DesignTokens.errorRed)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.existsOnDisk ? item.formattedSize : "元ファイルなし")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            }
            .padding(.horizontal, DesignTokens.s4)
        }
        .padding(DesignTokens.s4)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
        .overlay(
            Group {
                if increaseContrast {
                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                        .strokeBorder(DesignTokens.innerCardStroke(increaseContrast: true), lineWidth: 0.75)
                }
            }
        )
        .contextMenu {
            itemMenuButtons(item)
        }
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
    }

    private func itemActionMenu(_ item: ShelfItem) -> some View {
        Menu {
            itemMenuButtons(item)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DesignTokens.secondaryText)
                .frame(width: 14, height: 14)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 15, height: 14)
        .accessibilityLabel("\(item.displayName)の操作メニュー")
    }

    @ViewBuilder
    private func itemMenuButtons(_ item: ShelfItem) -> some View {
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
