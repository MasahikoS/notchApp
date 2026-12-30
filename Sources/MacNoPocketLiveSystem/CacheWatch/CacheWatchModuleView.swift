import MacNoPocketCore
import SwiftUI

/// In-notch 「キャッシュ見張り番」 module view strictly bounded inside the fixed `544×204pt` card.
/// Keeps the main list mounted underneath fully opaque inline overlays (Row Detail & Cleaning Preview)
/// so nothing bleeds through or alters the outer Dynamic Island geometry.
public struct CacheWatchModuleView: View {
    public enum InitialPreviewMode: Sendable {
        case overview
        case cleanPreview
    }

    private enum ActiveOverlay: Equatable {
        case detail(CacheCategoryScanResult)
        case cleanPreview
    }

    @Bindable public var store: CacheWatchStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onOpenDetail: () -> Void
    public let onOpenFDA: () -> Void
    public let onFeedback: () -> Void

    private let initialMode: InitialPreviewMode

    @State private var activeOverlay: ActiveOverlay?
    @State private var cleanPlan: CacheCleanPlan?
    @State private var isExecutingClean: Bool = false
    @State private var isOtherExpanded: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        store: CacheWatchStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        initialMode: InitialPreviewMode = .overview,
        onOpenDetail: @escaping () -> Void,
        onOpenFDA: @escaping () -> Void = {},
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.initialMode = initialMode
        self.onOpenDetail = onOpenDetail
        self.onOpenFDA = onOpenFDA
        self.onFeedback = onFeedback

        if initialMode == .cleanPreview {
            let seededPlan = store.prepareCleanPlan()
            self._cleanPlan = State(initialValue: seededPlan)
            self._activeOverlay = State(initialValue: .cleanPreview)
        }
    }

    public var body: some View {
        ZStack {
            PocketModulePageTemplate {
                capacitySummaryBadge

                Spacer(minLength: 0)

                Button {
                    openCleanPreview()
                } label: {
                    Label("掃除", systemImage: "sparkles")
                }
                .buttonStyle(PocketToolbarButtonStyle(accent: DesignTokens.shelfMint, increaseContrast: increaseContrast))
                .disabled(store.isScanning)
                .help("安全に消せるキャッシュをプレビューしてゴミ箱へ移動")

                Button {
                    onOpenDetail()
                    onFeedback()
                } label: {
                    Label("詳細", systemImage: "chart.bar.xaxis")
                }
                .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                .help("30日推移グラフ・掃除履歴・カテゴリ設定を開く")

                Button {
                    Task { await store.scanNow(force: true) }
                    onFeedback()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(store.isScanning ? DesignTokens.tertiaryText : DesignTokens.secondaryText)
                        .frame(width: 24, height: DesignTokens.toolbarButtonHeight)
                }
                .buttonStyle(.plain)
                .disabled(store.isScanning)
                .accessibilityLabel("キャッシュを再スキャン")
                .help("今すぐ再スキャン")
            } content: {
                overviewBody
            }

            if let overlay = activeOverlay {
                inlineOverlay(for: overlay)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(
            activeOverlay != nil
                ? MotionTokens.contentFadeIn(reduceMotion: reduceMotion)
                : MotionTokens.contentFadeOut(reduceMotion: reduceMotion),
            value: activeOverlay != nil
        )
        .onChange(of: activeOverlay) { _, newValue in
            shellState.isInlinePreviewPresented = (newValue != nil)
        }
        .onAppear {
            if initialMode == .cleanPreview && activeOverlay == nil {
                cleanPlan = store.prepareCleanPlan()
                activeOverlay = .cleanPreview
            }
            shellState.isInlinePreviewPresented = (activeOverlay != nil)
            shellState.onEscapeKeyPressed = { [weak shellState] in
                guard activeOverlay != nil else { return false }
                closeOverlay()
                shellState?.isInlinePreviewPresented = false
                return true
            }
        }
        .onDisappear {
            shellState.isInlinePreviewPresented = false
            shellState.onEscapeKeyPressed = nil
        }
    }

    // MARK: - Toolbar Badge

    private var capacityTint: Color {
        if store.isCriticallyLowFreeSpace { return DesignTokens.errorRed }
        if store.isBelowFreeSpaceThreshold { return DesignTokens.focusAmber }
        return DesignTokens.shelfMint
    }

    private var capacitySummaryBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(capacityTint)

            Text(store.volume.totalBytes > 0 ? store.volume.formattedFreeSummary : "容量を取得中…")
                .font(DesignTokens.captionFont.monospacedDigit())
                .foregroundStyle(DesignTokens.primaryText)
                .lineLimit(1)

            if store.volume.totalBytes > 0 {
                Text("(\(store.weeklyDeltaLabel.replacingOccurrences(of: " 増えました", with: "").replacingOccurrences(of: " 減りました", with: "")))")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, DesignTokens.s8)
        .frame(height: DesignTokens.toolbarButtonHeight)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
        )
    }

    // MARK: - Overview List

    @ViewBuilder
    private var overviewBody: some View {
        if store.results.isEmpty && store.isScanning {
            ModuleStateView(
                state: .empty,
                title: "キャッシュを計測中…",
                message: "再生成可能なキャッシュと空き容量をローカルで確認しています。",
                systemImage: "internaldrive",
                accentColor: DesignTokens.toolsCyan
            )
        } else if store.enabledResults.isEmpty {
            ModuleStateView(
                state: .empty,
                title: "監視カテゴリがありません",
                message: "「詳細」→「カテゴリ設定」で表示したい項目を有効にしてください。",
                systemImage: "internaldrive",
                accentColor: DesignTokens.toolsCyan,
                actionTitle: "詳細を開く"
            ) {
                onOpenDetail()
            }
        } else {
            VStack(spacing: DesignTokens.s4) {
                if let banner = store.lastCleanupBanner {
                    compactNoticeBanner(
                        icon: "checkmark.circle.fill",
                        tint: DesignTokens.shelfMint,
                        text: banner,
                        actionTitle: nil,
                        action: nil,
                        onDismiss: { store.dismissCleanupBanner() }
                    )
                } else if store.fullDiskAccessState == .restricted && !store.settings.hasDismissedFDABanner {
                    compactNoticeBanner(
                        icon: "lock.shield",
                        tint: DesignTokens.focusAmber,
                        text: "一部項目はフルディスクアクセス未許可のため未計測です。",
                        actionTitle: "説明",
                        action: { onOpenFDA() },
                        onDismiss: { store.settings.hasDismissedFDABanner = true }
                    )
                }

                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(store.primaryDisplayRows) { result in
                            categoryRow(result)
                        }

                        if !store.otherBucketResults.isEmpty {
                            otherBucketRow
                            if isOtherExpanded {
                                ForEach(store.otherBucketResults) { sub in
                                    categoryRow(sub, indented: true)
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func compactNoticeBanner(
        icon: String,
        tint: Color,
        text: String,
        actionTitle: String?,
        action: (() -> Void)?,
        onDismiss: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)

            Text(text)
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.secondaryText)
                .lineLimit(1)

            Spacer(minLength: 0)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.plain)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(tint)
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("通知を閉じる")
        }
        .padding(.horizontal, DesignTokens.s8)
        .frame(height: 22)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tint.opacity(0.12))
        )
    }

    private func categoryRow(_ result: CacheCategoryScanResult, indented: Bool = false) -> some View {
        let def = result.definition
        let exceeded = store.isThresholdExceeded(for: result)

        return Button {
            activeOverlay = .detail(result)
            onFeedback()
        } label: {
            HStack(spacing: DesignTokens.s8) {
                if indented {
                    Spacer().frame(width: 8)
                }

                Circle()
                    .fill(def.safetyLevel.color)
                    .frame(width: 7, height: 7)

                Text(def.name)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)

                if def.safetyLevel == .protected {
                    compactTag("表示のみ", tint: DesignTokens.errorRed)
                } else if def.isDisplayOnly {
                    compactTag("表示のみ", tint: DesignTokens.focusAmber)
                } else if result.runningAppBlockingName != nil {
                    compactTag("起動中", tint: DesignTokens.focusAmber)
                } else if result.permissionDenied {
                    compactTag("要FDA", tint: DesignTokens.focusAmber)
                } else if exceeded {
                    compactTag("しきい値超", tint: DesignTokens.focusAmber)
                }

                Spacer(minLength: 0)

                Text(result.permissionDenied ? "未計測" : result.formattedSize)
                    .font(DesignTokens.captionFont.monospacedDigit())
                    .foregroundStyle(result.permissionDenied ? DesignTokens.tertiaryText : DesignTokens.primaryText)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
            .padding(.horizontal, DesignTokens.s8)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var otherBucketRow: some View {
        Button {
            withAnimation(MotionTokens.micro(reduceMotion: reduceMotion)) {
                isOtherExpanded.toggle()
            }
            onFeedback()
        } label: {
            HStack(spacing: DesignTokens.s8) {
                Circle()
                    .fill(DesignTokens.tertiaryText)
                    .frame(width: 7, height: 7)

                Text("その他（0.1 GB 未満・\(store.otherBucketResults.count) 件）")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Text(CacheByteFormatter.formatGB(store.otherBucketBytes))
                    .font(DesignTokens.captionFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.secondaryText)

                Image(systemName: isOtherExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
            .padding(.horizontal, DesignTokens.s8)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func compactTag(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(tint.opacity(0.14)))
    }

    // MARK: - Fully Opaque In-Notch Overlays

    @ViewBuilder
    private func inlineOverlay(for overlay: ActiveOverlay) -> some View {
        Group {
            switch overlay {
            case .detail(let result):
                rowDetailOverlay(result)
            case .cleanPreview:
                cleanPreviewOverlay
            }
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.06, green: 0.06, blue: 0.08))
    }

    private func rowDetailOverlay(_ result: CacheCategoryScanResult) -> some View {
        let def = result.definition

        return VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                Circle()
                    .fill(def.safetyLevel.color)
                    .frame(width: 8, height: 8)
                Text(def.name)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)
                compactTag(def.safetyLevel.label, tint: def.safetyLevel.color)
                Spacer(minLength: 0)
                Text(result.permissionDenied ? "未計測" : result.formattedSize)
                    .font(DesignTokens.titleFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.primaryText)
                Button {
                    closeOverlay()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("詳細を閉じる")
            }
            .frame(height: 24)

            VStack(alignment: .leading, spacing: 6) {
                Text("対象パス")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)

                ForEach(result.displayPaths.prefix(2), id: \.self) { path in
                    Text(abbreviatedPath(path))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                HStack(spacing: DesignTokens.s12) {
                    Text("最終更新: \(result.formattedLastModified)")
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                    if let appName = result.runningAppBlockingName {
                        Text("・\(appName) 起動中")
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.focusAmber)
                    }
                }

                if let note = result.detailNote {
                    Text(note)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(result.permissionDenied ? DesignTokens.focusAmber : DesignTokens.tertiaryText)
                        .lineLimit(2)
                }
            }
            .padding(DesignTokens.s8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
            )

            HStack(spacing: DesignTokens.s8) {
                if !result.displayPaths.isEmpty {
                    Button {
                        store.openInFinder(paths: result.displayPaths)
                        onFeedback()
                    } label: {
                        Label("Finder で開く", systemImage: "folder")
                    }
                    .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                }

                if result.permissionDenied {
                    Button("FDA の説明") {
                        onOpenFDA()
                    }
                    .buttonStyle(PocketToolbarButtonStyle(accent: DesignTokens.focusAmber, increaseContrast: increaseContrast))
                }

                Spacer(minLength: 0)

                Button("閉じる") {
                    closeOverlay()
                }
                .buttonStyle(PocketQuietRowButtonStyle(increaseContrast: increaseContrast))
            }
        }
    }

    private var cleanPreviewOverlay: some View {
        let plan = cleanPlan ?? CacheCleanPlan(items: [])
        let reclaimableText = CacheByteFormatter.formatGB(plan.selectedReclaimableBytes)

        return VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.shelfMint)
                Text("掃除プレビュー（ゴミ箱へ移動）")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)

                compactTag("合計 +\(reclaimableText)", tint: DesignTokens.shelfMint)

                Spacer(minLength: 0)

                Button("キャンセル") {
                    closeOverlay()
                }
                .buttonStyle(PocketQuietRowButtonStyle(increaseContrast: increaseContrast))

                Button {
                    executeConfirmedClean()
                } label: {
                    Text(isExecutingClean ? "移動中…" : "ゴミ箱へ移動")
                }
                .buttonStyle(PocketToolbarButtonStyle(accent: DesignTokens.shelfMint, increaseContrast: increaseContrast))
                .disabled(isExecutingClean || plan.selectedItems.isEmpty)
            }
            .frame(height: 26)

            if plan.items.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "現在掃除できる安全なキャッシュはありません",
                    message: "起動中アプリや直近 \(store.settings.recentExclusionDays) 日以内に更新されたキャッシュは自動保護されます。",
                    systemImage: "checkmark.shield",
                    accentColor: DesignTokens.shelfMint
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(plan.items) { item in
                            cleanPlanRow(item)
                        }
                    }
                }
                .scrollIndicators(.visible)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func cleanPlanRow(_ item: CacheCleanPlanItem) -> some View {
        let isEligible = item.isEligible

        return Button {
            guard isEligible, var current = cleanPlan,
                  let idx = current.items.firstIndex(where: { $0.id == item.id }) else {
                return
            }
            current.items[idx].isSelected.toggle()
            cleanPlan = current
            onFeedback()
        } label: {
            HStack(spacing: DesignTokens.s8) {
                Image(systemName: isEligible ? (item.isSelected ? "checkmark.square.fill" : "square") : "minus.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(isEligible ? (item.isSelected ? DesignTokens.shelfMint : DesignTokens.secondaryText) : DesignTokens.tertiaryText)
                    .frame(width: 16)

                Circle()
                    .fill(item.safetyLevel.color)
                    .frame(width: 6, height: 6)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.categoryName)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(isEligible ? DesignTokens.primaryText : DesignTokens.secondaryText)
                        .lineLimit(1)

                    if let reason = item.exclusionReason {
                        Text(reason)
                            .font(.system(size: 9.5))
                            .foregroundStyle(DesignTokens.focusAmber)
                            .lineLimit(1)
                    } else if item.recentProtectedCount > 0 {
                        Text("直近 \(store.settings.recentExclusionDays) 日内の \(item.recentProtectedCount) 項目は保護")
                            .font(.system(size: 9.5))
                            .foregroundStyle(DesignTokens.tertiaryText)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                Text(isEligible ? CacheByteFormatter.formatGB(item.reclaimableBytes) : "除外")
                    .font(DesignTokens.captionFont.monospacedDigit())
                    .foregroundStyle(isEligible ? DesignTokens.primaryText : DesignTokens.tertiaryText)
            }
            .padding(.horizontal, DesignTokens.s8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
            )
            .opacity(isEligible ? 1.0 : 0.72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEligible)
    }

    // MARK: - Actions

    private func openCleanPreview() {
        cleanPlan = store.prepareCleanPlan()
        activeOverlay = .cleanPreview
        onFeedback()
    }

    private func closeOverlay() {
        activeOverlay = nil
        cleanPlan = nil
        isExecutingClean = false
    }

    private func executeConfirmedClean() {
        guard let plan = cleanPlan, !plan.selectedItems.isEmpty, !isExecutingClean else { return }
        isExecutingClean = true
        Task {
            _ = await store.executeCleanPlan(plan)
            isExecutingClean = false
            closeOverlay()
            onFeedback()
        }
    }

    private func abbreviatedPath(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}
