import MacNoPocketCore
import SwiftUI

public struct ClipboardModuleView: View {
    @Bindable public var store: ClipboardStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @State private var query: String = ""
    @State private var kindFilter: ClipboardItemKind?
    @State private var hoveredFilter: ClipboardItemKind??
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        store: ClipboardStore,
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
            if !store.settings.isRecordingEnabled && store.entries.isEmpty {
                HStack(spacing: 6) {
                    Circle()
                        .fill(DesignTokens.tertiaryText)
                        .frame(width: 6, height: 6)
                    Text("クリップボード履歴")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                Spacer(minLength: 0)
                Button("記録 ON") {
                    store.setRecordingEnabled(true)
                    onFeedback()
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan, increaseContrast: increaseContrast))
            } else if store.accessState == .denied {
                HStack(spacing: 6) {
                    Circle()
                        .fill(DesignTokens.errorRed)
                        .frame(width: 6, height: 6)
                    Text("アクセス拒否")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.errorRed)
                }
                Spacer(minLength: 0)
                Button {
                    if store.captureCurrentPasteboardOnce(force: true) {
                        onFeedback()
                    }
                } label: {
                    Label("取得", systemImage: "arrow.down.doc")
                }
                .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.tertiaryText)
                    TextField("履歴を検索…", text: $query)
                        .textFieldStyle(.plain)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.primaryText)
                        .focused($isSearchFocused)
                }
                .padding(.horizontal, DesignTokens.s8)
                .frame(height: DesignTokens.toolbarButtonHeight)
                .pocketInputSurface(
                    isFocused: isSearchFocused,
                    accent: DesignTokens.toolsCyan,
                    increaseContrast: increaseContrast,
                    reduceMotion: reduceMotion
                )

                kindFilterPill(title: "すべて", kind: nil)
                ForEach(ClipboardItemKind.allCases) { kind in
                    kindFilterPill(title: kind.label, kind: kind)
                }

                Button {
                    if store.captureCurrentPasteboardOnce(force: true) {
                        onFeedback()
                    }
                } label: {
                    Label("取得", systemImage: "arrow.down.doc")
                }
                .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                .help("現在のクリップボードを取り込む")

                Menu {
                    Toggle("自動記録を有効にする", isOn: Binding(
                        get: { store.settings.isRecordingEnabled },
                        set: { store.setRecordingEnabled($0) }
                    ))
                    Divider()
                    Button("ピン留め以外を消去") { store.clearUnpinned() }
                    Button("すべて消去", role: .destructive) { store.clearAll() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 22, height: DesignTokens.toolbarButtonHeight)
                .accessibilityLabel("クリップボード操作メニュー")
            }
        } content: {
            if !store.settings.isRecordingEnabled && store.entries.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "クリップボード履歴",
                    message: "起動時は読み取りません。有効にするとローカルにのみ保存し、1Password 等は自動除外します。",
                    systemImage: "clipboard",
                    accentColor: DesignTokens.toolsCyan,
                    actionTitle: "履歴の記録を有効にする"
                ) {
                    store.setRecordingEnabled(true)
                    onFeedback()
                }
            } else if store.accessState == .denied {
                ModuleStateView(
                    state: .permissionDenied,
                    title: "クリップボードへのアクセスが拒否されています",
                    message: "macOS のシステム設定で「他のアプリからのペースト」が「常に拒否」になっています。",
                    systemImage: "lock.shield",
                    accentColor: DesignTokens.errorRed,
                    settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")
                )
            } else {
                activeContentBody
            }
        }
        .onChange(of: isSearchFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isSearchFocused {
                shellState.isTextInputActive = false
            }
        }
        .onAppear {
            store.refreshAccessState()
        }
    }

    private var activeContentBody: some View {
        VStack(spacing: DesignTokens.s8) {
            if store.accessState == .ask {
                HStack(spacing: DesignTokens.s8) {
                    Image(systemName: "hand.raised")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DesignTokens.focusAmber)
                    Text("毎回確認モードのため自動取得を停止中です。")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                    Spacer(minLength: 0)
                    Button("取得") {
                        if store.captureCurrentPasteboardOnce(force: true) {
                            onFeedback()
                        }
                    }
                    .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                }
                .padding(.horizontal, DesignTokens.s8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                        .fill(DesignTokens.focusAmber.opacity(0.14))
                )
            }

            let filtered = store.filteredEntries(query: query, kindFilter: kindFilter)
            if filtered.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: query.isEmpty ? "まだ履歴がありません" : "該当する履歴がありません",
                    message: query.isEmpty ? "コピー後に反映されます。「取得」で手動取り込みも可能です。" : "検索条件やフィルタを変更してお試しください。",
                    systemImage: "clipboard",
                    accentColor: DesignTokens.toolsCyan
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(filtered) { entry in
                            entryRow(entry)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func kindFilterPill(title: String, kind: ClipboardItemKind?) -> some View {
        let selected = kindFilter == kind
        let isHovered = hoveredFilter.map { $0 == kind } ?? false
        let pillFill: Color = {
            if selected {
                return DesignTokens.toolsCyan.opacity(increaseContrast ? 0.28 : 0.20)
            }
            return isHovered ? Color.white.opacity(0.07) : .clear
        }()

        return Button {
            kindFilter = kind
        } label: {
            Text(title)
                .font(.system(size: 10, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(Capsule().fill(pillFill))
                .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredFilter = kind
            } else if hoveredFilter.map({ $0 == kind }) == true {
                hoveredFilter = nil
            }
        }
    }

    private func entryRow(_ entry: ClipboardEntry) -> some View {
        HStack(spacing: DesignTokens.s8) {
            entryLeadingAccessory(entry)

            if entry.kind == .image {
                HStack(spacing: 6) {
                    Text(entry.summaryText)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.primaryText)
                        .lineLimit(1)
                    if let dimensions = store.imageDimensionsText(for: entry) {
                        Text(dimensions)
                            .font(DesignTokens.microFont.monospacedDigit())
                            .foregroundStyle(DesignTokens.secondaryText)
                            .lineLimit(1)
                    }
                }
            } else {
                Text(entry.summaryText)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 0)

            Text(entry.formattedCaptureTime)
                .font(DesignTokens.microFont.monospacedDigit())
                .foregroundStyle(DesignTokens.tertiaryText)
                .lineLimit(1)

            Button("コピー") {
                store.copyToPasteboard(entry)
                onFeedback()
            }
            .buttonStyle(PocketQuietRowButtonStyle(increaseContrast: increaseContrast))

            Button {
                store.togglePin(id: entry.id)
                onFeedback()
            } label: {
                Image(systemName: entry.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10))
                    .foregroundStyle(entry.isPinned ? DesignTokens.focusAmber : DesignTokens.tertiaryText)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.isPinned ? "ピン留め解除" : "ピン留め")

            Button {
                store.delete(id: entry.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("この履歴を削除")
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, DesignTokens.s4)
        .frame(minHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
    }

    @ViewBuilder
    private func entryLeadingAccessory(_ entry: ClipboardEntry) -> some View {
        if entry.kind == .image {
            let thumbShape = RoundedRectangle(cornerRadius: DesignTokens.nestedThumbnailRadius, style: .continuous)
            if let image = store.thumbnail(for: entry) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 26, height: 26)
                    .clipShape(thumbShape)
            } else {
                ZStack {
                    thumbShape.fill(Color.white.opacity(0.06))
                    Image(systemName: "photo")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(entry.isPinned ? DesignTokens.focusAmber : DesignTokens.secondaryText)
                }
                .frame(width: 26, height: 26)
            }
        } else {
            Image(systemName: entry.kind.systemImage)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(entry.isPinned ? DesignTokens.focusAmber : DesignTokens.secondaryText)
                .frame(width: 26, height: 26)
        }
    }
}
