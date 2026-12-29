import MacNoPocketCore
import SwiftUI

public struct ClipboardModuleView: View {
    @Bindable public var store: ClipboardStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @State private var query: String = ""
    @State private var kindFilter: ClipboardItemKind?
    @FocusState private var isSearchFocused: Bool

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
                    Text("クリップボード履歴（初期 OFF）")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                Spacer(minLength: 0)
                Button("記録 ON") {
                    store.setRecordingEnabled(true)
                    onFeedback()
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan))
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
                Button("今すぐ取得") {
                    if store.captureCurrentPasteboardOnce(force: true) {
                        onFeedback()
                    }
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
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(DesignTokens.controlSurfaceStroke(increaseContrast: increaseContrast), lineWidth: 0.65)
                )

                kindFilterPill(title: "すべて", kind: nil)
                ForEach(ClipboardItemKind.allCases) { kind in
                    kindFilterPill(title: kind.label, kind: kind)
                }

                Button("今すぐ") {
                    if store.captureCurrentPasteboardOnce(force: true) {
                        onFeedback()
                    }
                }
                .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                .help("現在のクリップボードを手動で1件取り込む")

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
                    title: "クリップボード履歴（初期 OFF）",
                    message: "起動時は読み取りません。有効にするとローカル（0700）にのみ保存し、1Password 等は自動除外します。",
                    systemImage: "doc.on.clipboard",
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
                    Button("今すぐ1件取得") {
                        if store.captureCurrentPasteboardOnce(force: true) {
                            onFeedback()
                        }
                    }
                    .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                }
                .padding(.horizontal, DesignTokens.s8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DesignTokens.focusAmber.opacity(0.14))
                )
            }

            let filtered = store.filteredEntries(query: query, kindFilter: kindFilter)
            if filtered.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: query.isEmpty ? "まだ履歴がありません" : "該当する履歴がありません",
                    message: query.isEmpty ? "コピー後に反映されます。「今すぐ」で手動取り込みも可能です。" : "検索条件やフィルタを変更してお試しください。",
                    systemImage: "doc.on.clipboard",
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
        return Button {
            kindFilter = kind
        } label: {
            Text(title)
                .font(DesignTokens.microFont)
                .foregroundStyle(selected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                .padding(.horizontal, 7)
                .frame(height: 24)
                .background(
                    Capsule()
                        .fill(selected ? DesignTokens.toolsCyan.opacity(0.28) : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
    }

    private func entryRow(_ entry: ClipboardEntry) -> some View {
        HStack(spacing: DesignTokens.s8) {
            Image(systemName: entry.kind.systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(entry.isPinned ? DesignTokens.focusAmber : DesignTokens.toolsCyan)
                .frame(width: 18)

            Text(entry.summaryText)
                .font(DesignTokens.captionFont)
                .foregroundStyle(DesignTokens.primaryText)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            Button {
                store.copyToPasteboard(entry)
                onFeedback()
            } label: {
                Text("コピー")
                    .font(DesignTokens.microFont)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)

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
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DesignTokens.innerCardFill(increaseContrast: increaseContrast))
        )
    }
}
