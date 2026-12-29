import MacNoPocketCore
import SwiftUI

public struct ClipboardModuleView: View {
    private enum PreviewTrigger {
        case forceTouch
        case holdButton
        case toggle
    }

    @Bindable public var store: ClipboardStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onForcePreviewHaptic: () -> Void
    public let onFeedback: () -> Void

    private let initialPreviewEntryID: UUID?

    @State private var query: String = ""
    @State private var kindFilter: ClipboardItemKind?
    @State private var hoveredFilter: ClipboardItemKind??
    @State private var selectedEntryID: UUID?
    @State private var previewEntry: ClipboardEntry?
    @State private var previewTrigger: PreviewTrigger?
    @State private var holdPreviewTask: Task<Void, Never>?
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        store: ClipboardStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        initialPreviewEntryID: UUID? = nil,
        onForcePreviewHaptic: @escaping () -> Void = {},
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.initialPreviewEntryID = initialPreviewEntryID
        self.onForcePreviewHaptic = onForcePreviewHaptic
        self.onFeedback = onFeedback
        if let initialPreviewEntryID,
           let matched = store.entries.first(where: { $0.id == initialPreviewEntryID }) {
            self._selectedEntryID = State(initialValue: matched.id)
            self._previewEntry = State(initialValue: matched)
            self._previewTrigger = State(initialValue: .toggle)
        }
    }

    public var body: some View {
        ZStack {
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

            if let entry = previewEntry {
                let isInteractive = (previewTrigger == .toggle)
                inNotchPreviewOverlay(for: entry, isInteractive: isInteractive)
                    .transition(.opacity)
                    .allowsHitTesting(isInteractive)
                    .zIndex(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(
            previewEntry != nil
                ? MotionTokens.contentFadeIn(reduceMotion: reduceMotion)
                : MotionTokens.contentFadeOut(reduceMotion: reduceMotion),
            value: previewEntry?.id
        )
        .onChange(of: isSearchFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onChange(of: previewEntry?.id) { _, newID in
            shellState.isInlinePreviewPresented = (newID != nil)
        }
        .onAppear {
            store.refreshAccessState()
            if let initialPreviewEntryID, previewEntry == nil,
               let matched = store.entries.first(where: { $0.id == initialPreviewEntryID }) {
                selectedEntryID = matched.id
                previewEntry = matched
                previewTrigger = .toggle
            }
            if previewEntry != nil {
                shellState.isInlinePreviewPresented = true
            }
            installKeyHandlers()
        }
        .onDisappear {
            holdPreviewTask?.cancel()
            holdPreviewTask = nil
            if isSearchFocused {
                shellState.isTextInputActive = false
            }
            if previewEntry != nil {
                previewEntry = nil
                previewTrigger = nil
            }
            shellState.isInlinePreviewPresented = false
            shellState.onSpaceKeyPressed = nil
            shellState.onEscapeKeyPressed = nil
        }
    }

    private func installKeyHandlers() {
        shellState.onSpaceKeyPressed = {
            let filtered = store.filteredEntries(query: query, kindFilter: kindFilter)
            if previewEntry != nil {
                closePreview()
                return true
            }
            guard let target = filtered.first(where: { $0.id == selectedEntryID }) ?? filtered.first else {
                return false
            }
            selectedEntryID = target.id
            openPreview(target, trigger: .toggle)
            return true
        }
        shellState.onEscapeKeyPressed = {
            if previewEntry != nil {
                closePreview()
                return true
            }
            return false
        }
    }

    private func openPreview(_ entry: ClipboardEntry, trigger: PreviewTrigger) {
        let alreadyShowingSame = (previewEntry?.id == entry.id)
        selectedEntryID = entry.id
        previewEntry = entry
        previewTrigger = trigger
        shellState.isInlinePreviewPresented = true
        if !alreadyShowingSame {
            onForcePreviewHaptic()
        }
    }

    private func closePreview() {
        holdPreviewTask?.cancel()
        holdPreviewTask = nil
        previewEntry = nil
        previewTrigger = nil
        shellState.isInlinePreviewPresented = false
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
        let isSelected = (selectedEntryID == entry.id)

        return HStack(spacing: DesignTokens.s8) {
            // Leading interactive region hosts Force Touch (stage == 2) without blocking ScrollView or trailing buttons.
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
            }
            .contentShape(Rectangle())
            .overlay(
                ClipboardForceTouchOverlay(
                    onSelect: {
                        selectedEntryID = entry.id
                    },
                    onForcePreviewChanged: { isDeep in
                        if isDeep {
                            openPreview(entry, trigger: .forceTouch)
                        } else if previewTrigger == .forceTouch && previewEntry?.id == entry.id {
                            closePreview()
                        }
                    }
                )
            )

            // Non-Force Touch fallback: press-and-hold (0.20s) shows while held; quick tap toggles scrollable preview.
            previewTriggerButton(for: entry)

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
                if previewEntry?.id == entry.id {
                    closePreview()
                }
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
                .fill(isSelected ? DesignTokens.toolsCyan.opacity(increaseContrast ? 0.22 : 0.14) : DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
    }

    private func previewTriggerButton(for entry: ClipboardEntry) -> some View {
        let isPreviewingThis = (previewEntry?.id == entry.id)
        return Image(systemName: isPreviewingThis ? "eye.fill" : "eye")
            .font(.system(size: 10.5, weight: .regular))
            .foregroundStyle(isPreviewingThis ? DesignTokens.toolsCyan : DesignTokens.tertiaryText)
            .frame(width: 22, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isPreviewingThis ? DesignTokens.toolsCyan.opacity(0.16) : .clear)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard holdPreviewTask == nil else { return }
                        selectedEntryID = entry.id
                        holdPreviewTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(200), clock: .continuous)
                            guard !Task.isCancelled else { return }
                            openPreview(entry, trigger: .holdButton)
                        }
                    }
                    .onEnded { _ in
                        if previewTrigger == .holdButton && previewEntry?.id == entry.id {
                            closePreview()
                        } else {
                            holdPreviewTask?.cancel()
                            holdPreviewTask = nil
                            if previewEntry?.id == entry.id && previewTrigger == .toggle {
                                closePreview()
                            } else {
                                openPreview(entry, trigger: .toggle)
                            }
                        }
                    }
            )
            .help("プレビュー（強押し／長押し／Space）")
            .accessibilityLabel("プレビュー")
            .accessibilityHint("強押し・長押し中は拡大表示し、クリックまたは Space キーで切り替えます")
    }

    private func inNotchPreviewOverlay(for entry: ClipboardEntry, isInteractive: Bool) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                Image(systemName: entry.kind.systemImage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DesignTokens.toolsCyan)

                Text(entry.kind.label)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)

                if let meta = previewMetadataText(for: entry) {
                    Text(meta)
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text(entry.formattedCaptureTime)
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)

                if isInteractive {
                    Button("コピー") {
                        store.copyToPasteboard(entry)
                        onFeedback()
                    }
                    .buttonStyle(PocketQuietRowButtonStyle(increaseContrast: increaseContrast))

                    Button {
                        closePreview()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("プレビューを閉じる")
                } else {
                    Text(previewTrigger == .forceTouch ? "強押し中" : "長押し中")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.toolsCyan)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(DesignTokens.toolsCyan.opacity(0.18)))
                }
            }
            .frame(height: 24)

            previewContentBody(for: entry)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.06, green: 0.06, blue: 0.08).opacity(0.98))
    }

    private func previewMetadataText(for entry: ClipboardEntry) -> String? {
        switch entry.kind {
        case .image:
            return store.imageDimensionsText(for: entry)
        case .text:
            let count = entry.textContent?.count ?? 0
            return "\(count) 文字"
        case .file:
            return "\(entry.filePaths.count) 件"
        }
    }

    @ViewBuilder
    private func previewContentBody(for entry: ClipboardEntry) -> some View {
        switch entry.kind {
        case .image:
            ZStack {
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(Color.white.opacity(0.04))

                if let image = store.fullImage(for: entry) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.nestedThumbnailRadius, style: .continuous))
                        .padding(DesignTokens.s8)
                } else {
                    ModuleStateView(
                        state: .empty,
                        title: "画像を読み込めませんでした",
                        message: "ローカル保存ファイルが見つかりません。",
                        systemImage: "photo",
                        accentColor: DesignTokens.toolsCyan
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .text:
            ScrollView {
                Text(entry.textContent ?? "")
                    .font(DesignTokens.bodyFont)
                    .lineSpacing(DesignTokens.bodyLineSpacing)
                    .foregroundStyle(DesignTokens.primaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DesignTokens.s8)
            }
            .scrollIndicators(.visible)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
            )

        case .file:
            ScrollView {
                LazyVStack(spacing: DesignTokens.s4) {
                    ForEach(entry.filePaths, id: \.self) { path in
                        let info = store.filePreviewInfo(for: path)
                        HStack(spacing: DesignTokens.s8) {
                            Image(nsImage: info.icon)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 36, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.nestedThumbnailRadius, style: .continuous))
                                .opacity(info.exists ? 1.0 : 0.45)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: DesignTokens.s8) {
                                    Text(info.displayName)
                                        .font(DesignTokens.captionFont)
                                        .foregroundStyle(info.exists ? DesignTokens.primaryText : DesignTokens.errorRed)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 0)
                                    Text(info.sizeText)
                                        .font(DesignTokens.microFont.monospacedDigit())
                                        .foregroundStyle(DesignTokens.secondaryText)
                                }
                                Text(info.displayPath)
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.tertiaryText)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        .padding(DesignTokens.s8)
                        .background(
                            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
                        )
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
