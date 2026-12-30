import MacNoPocketCore
import SwiftUI

public enum CacheWatchDetailTab: String, CaseIterable, Identifiable, Sendable {
    case trend
    case history
    case categories
    case permissions

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trend: return "30日推移"
        case .history: return "掃除履歴"
        case .categories: return "カテゴリ設定"
        case .permissions: return "フルディスクアクセス"
        }
    }
}

/// Standalone macOS detail window content for 「キャッシュ見張り番」:
/// - Storage breakdown bar & quick actions
/// - 30-day stacked bar chart (🟢安全 / 🟡注意 / 🔴表示のみ)
/// - Cleanup history & monthly totals
/// - Per-category enable, threshold GB, yellow opt-in, and locked red protection
/// - Transparent Full Disk Access explainer
public struct CacheWatchDetailView: View {
    @Bindable public var store: CacheWatchStore
    @State private var selectedTab: CacheWatchDetailTab
    @State private var selectedSnapshotID: String?
    @State private var presentedPlan: CacheCleanPlan?
    @State private var isShowingCleanSheet: Bool = false
    @State private var isCleaning: Bool = false

    public init(
        store: CacheWatchStore,
        initialTab: CacheWatchDetailTab = .trend
    ) {
        self.store = store
        self._selectedTab = State(initialValue: initialTab)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            summaryHeaderCard

            Picker("", selection: $selectedTab) {
                ForEach(CacheWatchDetailTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Group {
                switch selectedTab {
                case .trend:
                    trendTabContent
                case .history:
                    historyTabContent
                case .categories:
                    categoriesTabContent
                case .permissions:
                    permissionsTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(18)
        .frame(minWidth: 680, minHeight: 560)
        .sheet(isPresented: $isShowingCleanSheet) {
            cleanPreviewSheet
        }
    }

    // MARK: - Summary Header

    private var summaryHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.volume.formattedFreeSummary)
                        .font(.system(size: 20, weight: .bold).monospacedDigit())
                    Text("\(store.weeklyDeltaLabel) ・ 安全に空けられる分: \(CacheByteFormatter.formatGB(store.safeCleanableBytes))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("今すぐスキャン") {
                    Task { await store.scanNow(force: true) }
                }
                .disabled(store.isScanning)

                Button("安全なものだけ掃除…") {
                    presentedPlan = store.prepareCleanPlan()
                    isShowingCleanSheet = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(store.isScanning)
            }

            segmentedStorageBar

            HStack(spacing: 14) {
                legendDot(color: .green, label: "安全 \(CacheByteFormatter.formatGB(store.totalTrackedSafeBytes))")
                legendDot(color: .orange, label: "注意 \(CacheByteFormatter.formatGB(store.totalTrackedCautionBytes))")
                legendDot(color: .red, label: "表示のみ \(CacheByteFormatter.formatGB(store.totalTrackedProtectedBytes))")
                Spacer()
                Text(store.monthlyCleanupSummary)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var segmentedStorageBar: some View {
        let total = max(1, store.volume.totalBytes)
        let safe = max(0, store.totalTrackedSafeBytes)
        let caution = max(0, store.totalTrackedCautionBytes)
        let protected = max(0, store.totalTrackedProtectedBytes)
        let otherUsed = max(0, store.volume.usedBytes - safe - caution - protected)

        return GeometryReader { proxy in
            let w = proxy.size.width
            HStack(spacing: 1) {
                Rectangle()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: max(0, w * CGFloat(otherUsed) / CGFloat(total)))
                Rectangle()
                    .fill(Color.green)
                    .frame(width: max(0, w * CGFloat(safe) / CGFloat(total)))
                Rectangle()
                    .fill(Color.orange)
                    .frame(width: max(0, w * CGFloat(caution) / CGFloat(total)))
                Rectangle()
                    .fill(Color.red)
                    .frame(width: max(0, w * CGFloat(protected) / CGFloat(total)))
                Rectangle()
                    .fill(Color.secondary.opacity(0.14))
                    .frame(maxWidth: .infinity)
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Tab 1: 30-Day Stacked Trend Chart

    private var trendTabContent: some View {
        let snapshots = store.dailySnapshots.suffix(30).map { $0 }
        let maxBytes = max(
            Int64(10_000_000_000),
            snapshots.map(\.totalTrackedCacheBytes).max() ?? 10_000_000_000
        )
        let inspected = snapshots.first(where: { $0.id == selectedSnapshotID }) ?? snapshots.last

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("直近 30 日間のカテゴリ別キャッシュ推移")
                    .font(.headline)
                Spacer()
                if let snap = inspected {
                    Text("\(snap.id) — 合計 \(CacheByteFormatter.formatGB(snap.totalTrackedCacheBytes))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if snapshots.isEmpty {
                ContentUnavailableView(
                    "推移データを記録中です",
                    systemImage: "chart.bar.xaxis",
                    description: Text("起動時・1日1回のスキャン結果がローカルに蓄積されます。")
                )
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { proxy in
                        let chartHeight = max(80, proxy.size.height - 20)
                        HStack(alignment: .bottom, spacing: 3) {
                            ForEach(snapshots) { snap in
                                let safeH = chartHeight * CGFloat(snap.safeCacheBytes) / CGFloat(maxBytes)
                                let cautionH = chartHeight * CGFloat(snap.cautionCacheBytes) / CGFloat(maxBytes)
                                let protectedH = chartHeight * CGFloat(snap.protectedCacheBytes) / CGFloat(maxBytes)
                                let isSelected = (inspected?.id == snap.id)

                                VStack(spacing: 0) {
                                    Spacer(minLength: 0)
                                    VStack(spacing: 0) {
                                        Rectangle()
                                            .fill(Color.red.opacity(isSelected ? 1.0 : 0.78))
                                            .frame(height: max(0, protectedH))
                                        Rectangle()
                                            .fill(Color.orange.opacity(isSelected ? 1.0 : 0.78))
                                            .frame(height: max(0, cautionH))
                                        Rectangle()
                                            .fill(Color.green.opacity(isSelected ? 1.0 : 0.85))
                                            .frame(height: max(0, safeH))
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: chartHeight)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedSnapshotID = snap.id
                                }
                            }
                        }
                    }
                    .frame(height: 220)

                    HStack {
                        Text(snapshots.first?.id ?? "")
                        Spacer()
                        Text("最大 \(CacheByteFormatter.formatGB(maxBytes))")
                        Spacer()
                        Text(snapshots.last?.id ?? "")
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )

                if let snap = inspected {
                    HStack(spacing: 16) {
                        statCard(title: "安全 (緑)", value: CacheByteFormatter.formatGB(snap.safeCacheBytes), tint: .green)
                        statCard(title: "注意 (黄)", value: CacheByteFormatter.formatGB(snap.cautionCacheBytes), tint: .orange)
                        statCard(title: "表示のみ (赤)", value: CacheByteFormatter.formatGB(snap.protectedCacheBytes), tint: .red)
                        statCard(title: "空き容量", value: CacheByteFormatter.formatGB(snap.freeBytes), tint: .blue)
                    }
                }
            }
        }
    }

    private func statCard(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 16, weight: .semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    // MARK: - Tab 2: Cleanup History

    private var historyTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                statCard(title: "今月空けた容量", value: CacheByteFormatter.formatGB(store.currentMonthCleanedBytes), tint: .green)
                statCard(title: "先月空けた容量", value: CacheByteFormatter.formatGB(store.lastMonthCleanedBytes), tint: .teal)
                statCard(title: "累計", value: CacheByteFormatter.formatGB(store.totalCleanedBytes), tint: .blue)
            }

            if store.cleanupHistory.isEmpty {
                ContentUnavailableView(
                    "掃除履歴はまだありません",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("プレビューから「ゴミ箱へ移動」を実行すると、日時・対象・空けた容量を記録します。")
                )
            } else {
                List(store.cleanupHistory) { record in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.categoryNames.joined(separator: "、"))
                                .font(.body)
                                .lineLimit(2)
                            Text("\(record.formattedDate) ・ \(record.itemCount) 項目をゴミ箱へ移動")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("+\(CacheByteFormatter.formatGB(record.freedBytes))")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.green)
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    // MARK: - Tab 3: Category Settings & Thresholds

    private var categoriesTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                categorySection(level: .safe)
                categorySection(level: .caution)
                categorySection(level: .protected)
            }
            .padding(.bottom, 8)
        }
    }

    private func categorySection(level: CacheSafetyLevel) -> some View {
        let defs = store.catalogDefinitions.filter { $0.safetyLevel == level }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(level.color).frame(width: 9, height: 9)
                Text(level.label).font(.headline)
                Text("— \(level.description)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(defs) { def in
                let result = store.results.first(where: { $0.id == def.id })
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Toggle(isOn: Binding(
                            get: { store.settings.isCategoryEnabled(def.id) },
                            set: { store.setCategoryEnabled(def.id, enabled: $0) }
                        )) {
                            Text(def.name)
                                .font(.body)
                        }

                        Spacer()

                        Text(result?.formattedSize ?? "—")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        Stepper(
                            "しきい値: \(store.settings.thresholdGB(for: def)) GB",
                            value: Binding(
                                get: { store.settings.thresholdGB(for: def) },
                                set: { store.setCategoryThresholdGB(def.id, value: $0) }
                            ),
                            in: 1...200,
                            step: 1
                        )
                        .font(.caption.monospacedDigit())
                        .fixedSize()

                        if let paths = result?.displayPaths, !paths.isEmpty {
                            Button("Finder") {
                                store.openInFinder(paths: paths)
                            }
                            .controlSize(.small)
                        }
                    }

                    if level == .caution {
                        if def.isDisplayOnly {
                            Text(def.displayOnlyGuidance ?? "表示のみ")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Toggle("この注意カテゴリを掃除対象に含める（デフォルト OFF）", isOn: Binding(
                                get: { store.settings.yellowCleanEnabledCategoryIDs.contains(def.id) },
                                set: { store.setYellowCleanEnabled(def.id, enabled: $0) }
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    } else if level == .protected {
                        Text(def.displayOnlyGuidance ?? "保護対象のため設定でも掃除対象にはできません。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
            }
        }
    }

    // MARK: - Tab 4: Full Disk Access Explainer

    private var permissionsTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: store.fullDiskAccessState == .granted ? "checkmark.shield.fill" : "lock.shield")
                        .font(.system(size: 22))
                        .foregroundStyle(store.fullDiskAccessState == .granted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("フルディスクアクセス（任意）")
                            .font(.headline)
                        Text("現在の状態: \(store.fullDiskAccessState.localizedLabel)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("権限を再確認") {
                        Task { await store.recheckFullDiskAccess() }
                    }
                    Button("システム設定を開く") {
                        store.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )

                explanationBlock(
                    title: "なぜ必要か",
                    body: "Safari のキャッシュや iPhone / iPad バックアップ（MobileSync/Backup）など、macOS が保護している一部フォルダの容量を正確に計測するためにフルディスクアクセスが必要になる場合があります。未許可のままでも、DaVinci Resolve・Xcode・Adobe・Homebrew などの主要キャッシュは正常に監視・掃除できます。"
                )

                explanationBlock(
                    title: "何を読むか",
                    body: "登録済みのキャッシュ／バックアップ候補ディレクトリ内のファイルサイズと最終更新日のみを読み取ります。ファイルの中身・本文・画像データ自体は読み取りません。"
                )

                explanationBlock(
                    title: "何をしないか",
                    body: "外部サーバーへのデータ送信は一切行いません。また ~/Desktop・~/Documents・~/Downloads・写真ライブラリには触れず、掃除はプレビュー確認後に「ゴミ箱へ移動」のみを行います。赤（保護）カテゴリは絶対に削除しません。"
                )
            }
        }
    }

    private func explanationBlock(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(body)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    // MARK: - Cleaning Preview Sheet

    private var cleanPreviewSheet: some View {
        let plan = presentedPlan ?? CacheCleanPlan(items: [])
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("掃除プレビュー（ゴミ箱へ移動）")
                        .font(.headline)
                    Text("合計で空く容量: \(CacheByteFormatter.formatGB(plan.selectedReclaimableBytes))（完全削除せずゴミ箱へ移動します）")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if plan.items.isEmpty {
                ContentUnavailableView(
                    "現在掃除できる安全なキャッシュはありません",
                    systemImage: "checkmark.shield",
                    description: Text("起動中アプリ・直近 \(store.settings.recentExclusionDays) 日内の更新・赤カテゴリは自動保護されています。")
                )
            } else {
                List {
                    ForEach(plan.items) { item in
                        HStack(spacing: 10) {
                            Toggle(isOn: Binding(
                                get: { item.isSelected },
                                set: { newVal in
                                    guard item.isEligible, var current = presentedPlan,
                                          let idx = current.items.firstIndex(where: { $0.id == item.id }) else { return }
                                    current.items[idx].isSelected = newVal
                                    presentedPlan = current
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Circle().fill(item.safetyLevel.color).frame(width: 7, height: 7)
                                        Text(item.categoryName)
                                    }
                                    if let reason = item.exclusionReason {
                                        Text(reason)
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    } else if item.recentProtectedCount > 0 {
                                        Text("直近 \(store.settings.recentExclusionDays) 日以内に更新された \(item.recentProtectedCount) 項目を保護")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(!item.isEligible)

                            Spacer()

                            Text(item.isEligible ? CacheByteFormatter.formatGB(item.reclaimableBytes) : "除外")
                                .font(.body.monospacedDigit())
                                .foregroundStyle(item.isEligible ? .primary : .secondary)
                        }
                    }
                }
                .listStyle(.inset)
            }

            HStack {
                Spacer()
                Button("キャンセル") {
                    isShowingCleanSheet = false
                    presentedPlan = nil
                }
                Button(isCleaning ? "移動中…" : "ゴミ箱へ移動") {
                    guard let plan = presentedPlan, !plan.selectedItems.isEmpty else { return }
                    isCleaning = true
                    Task {
                        _ = await store.executeCleanPlan(plan)
                        isCleaning = false
                        isShowingCleanSheet = false
                        presentedPlan = nil
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(isCleaning || plan.selectedItems.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 560, height: 420)
    }
}
