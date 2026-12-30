import AppKit
import Foundation
import Observation

/// Central observable store for 「キャッシュ見張り番」.
/// Power & privacy discipline:
/// - Performs filesystem scans off the main thread (`Task.detached`).
/// - Low-frequency cadence only (launch + optional 24h coalesced timer; never tight polling).
/// - Zero external network calls; snapshots & cleanup history stored strictly under `0700` Application Support.
/// - Trash-only cleanup (`trashItem`), running-app exclusion, recent-project exclusion, and immutable red protection.
@Observable
@MainActor
public final class CacheWatchStore {
    private enum Keys {
        static let settings = "MacNoPocket.cacheWatch.settings.v1"
        static let lastScanDate = "MacNoPocket.cacheWatch.lastScanDate.v1"
        static let snapshotsFile = "cache_watch_snapshots.json"
        static let historyFile = "cache_watch_history.json"
    }

    public var settings: CacheWatchSettings {
        didSet {
            guard settings != oldValue else { return }
            persistSettings()
            onMenuBarDisplayChanged?()
            if settings.weeklyDigestEnabled != oldValue.weeklyDigestEnabled
                || settings.weeklyDigestWeekday != oldValue.weeklyDigestWeekday
                || settings.weeklyDigestHour != oldValue.weeklyDigestHour {
                syncWeeklyDigestNotification()
            }
            if settings.scanFrequency != oldValue.scanFrequency {
                schedulePeriodicCheck()
            }
        }
    }

    public var volume: VolumeCapacityInfo = .placeholder
    public var results: [CacheCategoryScanResult] = []
    public var fullDiskAccessState: FullDiskAccessState = .unknown
    public var isScanning: Bool = false
    public var lastScanDate: Date?
    public var dailySnapshots: [CacheDailySnapshot] = []
    public var cleanupHistory: [CacheCleanupRecord] = []
    public var lastCleanupBanner: String?
    public var notificationAuthSummary: String = "未確認"

    @ObservationIgnored public var onMenuBarDisplayChanged: (() -> Void)?
    @ObservationIgnored public var onNotificationTapped: (() -> Void)? {
        didSet {
            notificationService.onNotificationTapped = onNotificationTapped
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storageDirectory: URL
    @ObservationIgnored private let catalog: [CacheCategoryDefinition]
    @ObservationIgnored private let includeTimeMachine: Bool
    @ObservationIgnored private let runningAppsProvider: @MainActor () -> [CacheScanner.RunningAppInfo]
    @ObservationIgnored private let trashHandler: (@Sendable (URL) throws -> Void)?
    @ObservationIgnored private let nowProvider: @Sendable () -> Date
    @ObservationIgnored private let notificationService = CacheWatchNotificationService()
    @ObservationIgnored private var periodicTimer: Timer?
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var isPreviewMode: Bool = false
    @ObservationIgnored private var volumeProbeURL: URL

    public init(
        defaults: UserDefaults = .standard,
        baseDirectory: URL? = nil,
        catalog: [CacheCategoryDefinition] = CacheCategoryDefinition.defaultCatalog,
        volumeProbeURL: URL = URL(fileURLWithPath: "/"),
        autoScanOnInit: Bool = true,
        includeTimeMachine: Bool = true,
        runningAppsProvider: (@MainActor () -> [CacheScanner.RunningAppInfo])? = nil,
        trashHandler: (@Sendable (URL) throws -> Void)? = nil,
        nowProvider: (@Sendable () -> Date)? = nil
    ) {
        self.defaults = defaults
        self.catalog = catalog
        self.volumeProbeURL = volumeProbeURL
        self.includeTimeMachine = includeTimeMachine
        self.trashHandler = trashHandler
        self.nowProvider = nowProvider ?? { Date() }
        self.runningAppsProvider = runningAppsProvider ?? {
            NSWorkspace.shared.runningApplications.map {
                CacheScanner.RunningAppInfo(
                    bundleIdentifier: $0.bundleIdentifier,
                    localizedName: $0.localizedName
                )
            }
        }

        if let baseDirectory {
            self.storageDirectory = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.storageDirectory = appSupport.appendingPathComponent("MacNoPocket", isDirectory: true)
        }

        if let data = defaults.data(forKey: Keys.settings),
           let decoded = try? JSONDecoder().decode(CacheWatchSettings.self, from: data) {
            self.settings = decoded
        } else {
            self.settings = CacheWatchSettings()
        }

        if let ts = defaults.object(forKey: Keys.lastScanDate) as? Double {
            self.lastScanDate = Date(timeIntervalSince1970: ts)
        }

        self.dailySnapshots = loadJSON([CacheDailySnapshot].self, named: Keys.snapshotsFile) ?? []
        self.cleanupHistory = loadJSON([CacheCleanupRecord].self, named: Keys.historyFile) ?? []

        if autoScanOnInit {
            refreshVolumeOnly()
            schedulePeriodicCheck()
            Task { @MainActor [weak self] in
                await self?.refreshNotificationStatus()
                await self?.scanNow(force: true)
            }
        }
    }

    // MARK: - Computed Views & Aggregations

    public var enabledResults: [CacheCategoryScanResult] {
        results
            .filter { settings.isCategoryEnabled($0.id) }
            .sorted { $0.totalBytes > $1.totalBytes }
    }

    /// Primary rows >= 0.1 GB (plus any permission-denied row so user sees FDA warning).
    public var primaryDisplayRows: [CacheCategoryScanResult] {
        enabledResults.filter {
            $0.totalBytes >= CacheByteFormatter.displayMinimumThresholdBytes || $0.permissionDenied
        }
    }

    /// Sub-0.1 GB enabled rows grouped into "その他" per Spec §4.2.
    public var otherBucketResults: [CacheCategoryScanResult] {
        enabledResults.filter {
            $0.totalBytes < CacheByteFormatter.displayMinimumThresholdBytes && !$0.permissionDenied
        }
    }

    public var otherBucketBytes: Int64 {
        otherBucketResults.reduce(0) { $0 + $1.totalBytes }
    }

    public var totalTrackedSafeBytes: Int64 {
        enabledResults
            .filter { $0.definition.safetyLevel == .safe }
            .reduce(0) { $0 + $1.totalBytes }
    }

    public var totalTrackedCautionBytes: Int64 {
        enabledResults
            .filter { $0.definition.safetyLevel == .caution }
            .reduce(0) { $0 + $1.totalBytes }
    }

    public var totalTrackedProtectedBytes: Int64 {
        enabledResults
            .filter { $0.definition.safetyLevel == .protected }
            .reduce(0) { $0 + $1.totalBytes }
    }

    public var safeCleanableBytes: Int64 {
        CacheScanner.buildCleanPlan(results: results, settings: settings)
            .selectedReclaimableBytes
    }

    public var isBelowFreeSpaceThreshold: Bool {
        volume.totalBytes > 0 && volume.freeGB < Double(settings.freeSpaceThresholdGB)
    }

    public var isCriticallyLowFreeSpace: Bool {
        let critical = Double(max(20, settings.freeSpaceThresholdGB / 3))
        return volume.totalBytes > 0 && volume.freeGB < critical
    }

    public var weeklyDeltaBytes: Int64? {
        guard dailySnapshots.count >= 2 else { return nil }
        let sorted = dailySnapshots.sorted { $0.date < $1.date }
        guard let latest = sorted.last else { return nil }
        let sevenDaysAgo = latest.date.addingTimeInterval(-7 * 86_400)
        let baseline = sorted.min {
            abs($0.date.timeIntervalSince(sevenDaysAgo)) < abs($1.date.timeIntervalSince(sevenDaysAgo))
        }
        guard let baseline, baseline.id != latest.id else { return nil }
        return latest.totalTrackedCacheBytes - baseline.totalTrackedCacheBytes
    }

    public var weeklyDeltaLabel: String {
        guard let delta = weeklyDeltaBytes else {
            return "直近7日の推移を記録中"
        }
        if abs(delta) < 50_000_000 {
            return "今週 ±0.0 GB（横ばい）"
        }
        let formatted = CacheByteFormatter.formatDeltaGB(delta)
        return delta >= 0 ? "今週 \(formatted) 増えました" : "今週 \(formatted) 減りました"
    }

    public var currentMonthCleanedBytes: Int64 {
        sumCleanupBytes(monthOffset: 0, now: nowProvider())
    }

    public var lastMonthCleanedBytes: Int64 {
        sumCleanupBytes(monthOffset: -1, now: nowProvider())
    }

    public var totalCleanedBytes: Int64 {
        cleanupHistory.reduce(0) { $0 + $1.freedBytes }
    }

    public var monthlyCleanupSummary: String {
        let lastMonth = lastMonthCleanedBytes
        if lastMonth > 0 {
            return "先月合計 \(CacheByteFormatter.formatGB(lastMonth)) 空けました"
        }
        let thisMonth = currentMonthCleanedBytes
        if thisMonth > 0 {
            return "今月合計 \(CacheByteFormatter.formatGB(thisMonth)) 空けました"
        }
        return "掃除履歴はまだありません"
    }

    // MARK: - Actions

    public func refreshVolumeOnly() {
        guard !isPreviewMode else { return }
        volume = CacheScanner.readVolumeCapacity(at: volumeProbeURL, now: nowProvider())
        onMenuBarDisplayChanged?()
    }

    public func scanNow(force: Bool = false) async {
        guard !isPreviewMode else { return }
        if isScanning && !force { return }
        scanTask?.cancel()

        isScanning = true
        let activeCatalog = catalog
        let runningApps = runningAppsProvider()
        let recentDays = settings.recentExclusionDays
        let includeTM = includeTimeMachine
        let probeURL = volumeProbeURL
        let now = nowProvider()

        let task = Task { @MainActor [weak self] () -> Void in
            let scanned = await Task.detached(priority: .utility) {
                let vol = CacheScanner.readVolumeCapacity(at: probeURL, now: now)
                let fda = CacheScanner.checkFullDiskAccess()
                let items = CacheScanner.scanAllCategories(
                    catalog: activeCatalog,
                    runningApps: runningApps,
                    recentExclusionDays: recentDays,
                    includeTimeMachine: includeTM,
                    volume: vol,
                    now: now
                )
                return (vol, fda, items)
            }.value

            guard let self, !Task.isCancelled else { return }
            self.volume = scanned.0
            self.results = scanned.2
            if scanned.2.contains(where: { $0.permissionDenied }) {
                self.fullDiskAccessState = .restricted
            } else {
                self.fullDiskAccessState = scanned.1
            }
            self.lastScanDate = now
            self.defaults.set(now.timeIntervalSince1970, forKey: Keys.lastScanDate)
            self.recordDailySnapshot(date: now)
            self.evaluateLowSpaceAlert()
            self.syncWeeklyDigestNotification()
            self.isScanning = false
            self.onMenuBarDisplayChanged?()
        }

        scanTask = task
        await task.value
    }

    public func schedulePeriodicCheck() {
        stopTimers()
        guard !isPreviewMode, settings.scanFrequency == .daily else { return }

        // Check once every 6 hours (with 30-minute tolerance for App Nap coalescing)
        // and only scan if >= 24 hours elapsed since last scan.
        let timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshVolumeOnly()
                if let last = self.lastScanDate {
                    if self.nowProvider().timeIntervalSince(last) >= 24 * 3600 {
                        await self.scanNow(force: false)
                    }
                } else {
                    await self.scanNow(force: false)
                }
            }
        }
        timer.tolerance = 1800
        periodicTimer = timer
    }

    public func stopTimers() {
        periodicTimer?.invalidate()
        periodicTimer = nil
        scanTask?.cancel()
        scanTask = nil
    }

    public func prepareCleanPlan() -> CacheCleanPlan {
        CacheScanner.buildCleanPlan(results: results, settings: settings)
    }

    public func executeCleanPlan(_ plan: CacheCleanPlan) async -> CacheCleanExecutionReport {
        let activeCatalog = catalog
        let handler = trashHandler
        let now = nowProvider()

        let report = await Task.detached(priority: .userInitiated) {
            CacheScanner.executeCleanPlan(
                plan,
                catalog: activeCatalog,
                trashHandler: handler,
                now: now
            )
        }.value

        if report.trashedItemCount > 0 {
            let record = CacheCleanupRecord(
                date: report.executedAt,
                categoryNames: report.cleanedCategoryNames,
                freedBytes: report.freedBytes,
                itemCount: report.trashedItemCount
            )
            cleanupHistory.insert(record, at: 0)
            if cleanupHistory.count > 200 {
                cleanupHistory = Array(cleanupHistory.prefix(200))
            }
            persistHistory()
            lastCleanupBanner = "\(CacheByteFormatter.formatGB(report.freedBytes)) をゴミ箱へ移動しました（\(report.trashedItemCount) 項目）"
        } else if !report.skippedErrors.isEmpty {
            lastCleanupBanner = "一部項目をスキップしました（\(report.skippedErrors.count) 件）"
        }

        if !isPreviewMode {
            await scanNow(force: true)
        }
        return report
    }

    public func dismissCleanupBanner() {
        lastCleanupBanner = nil
    }

    public func setCategoryEnabled(_ id: String, enabled: Bool) {
        if enabled {
            settings.disabledCategoryIDs.remove(id)
        } else {
            settings.disabledCategoryIDs.insert(id)
        }
    }

    public func setYellowCleanEnabled(_ id: String, enabled: Bool) {
        guard let def = catalog.first(where: { $0.id == id }),
              def.safetyLevel == .caution && !def.isDisplayOnly else {
            return
        }
        if enabled {
            settings.yellowCleanEnabledCategoryIDs.insert(id)
        } else {
            settings.yellowCleanEnabledCategoryIDs.remove(id)
        }
    }

    public func setCategoryThresholdGB(_ id: String, value: Int) {
        settings.categoryThresholdsGB[id] = min(500, max(1, value))
    }

    public func isThresholdExceeded(for result: CacheCategoryScanResult) -> Bool {
        let limitBytes = Int64(settings.thresholdGB(for: result.definition)) * CacheByteFormatter.bytesPerDecimalGB
        return result.totalBytes >= limitBytes
    }

    public func openInFinder(paths: [String]) {
        for raw in paths {
            let expanded = CacheScanner.expandPath(raw)
            let url = URL(fileURLWithPath: expanded)
            if FileManager.default.fileExists(atPath: url.path) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
                return
            }
        }
    }

    public func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    public func recheckFullDiskAccess() async {
        guard !isPreviewMode else { return }
        let state = await Task.detached(priority: .utility) {
            CacheScanner.checkFullDiskAccess()
        }.value
        fullDiskAccessState = state
        await scanNow(force: true)
    }

    public func requestNotificationAuthorization() async -> Bool {
        let granted = await notificationService.requestAuthorization()
        await refreshNotificationStatus()
        if granted {
            syncWeeklyDigestNotification()
        }
        return granted
    }

    public func refreshNotificationStatus() async {
        notificationAuthSummary = await notificationService.authorizationStatusLabel()
    }

    public func syncWeeklyDigestNotification() {
        guard !isPreviewMode else { return }
        notificationService.syncWeeklyDigestSchedule(
            settings: settings,
            weeklyDeltaBytes: weeklyDeltaBytes,
            safeCleanableBytes: safeCleanableBytes
        )
    }

    public var catalogDefinitions: [CacheCategoryDefinition] {
        catalog
    }

    // MARK: - Deterministic Preview Seeding

    public func loadPreviewState(
        volume: VolumeCapacityInfo,
        results: [CacheCategoryScanResult],
        snapshots: [CacheDailySnapshot],
        history: [CacheCleanupRecord],
        fullDiskAccessState: FullDiskAccessState = .granted
    ) {
        isPreviewMode = true
        stopTimers()
        self.volume = volume
        self.results = results.sorted { $0.totalBytes > $1.totalBytes }
        self.dailySnapshots = snapshots.sorted { $0.date < $1.date }
        self.cleanupHistory = history.sorted { $0.date > $1.date }
        self.fullDiskAccessState = fullDiskAccessState
        self.lastScanDate = nowProvider()
        onMenuBarDisplayChanged?()
    }

    // MARK: - Private Helpers

    private func evaluateLowSpaceAlert() {
        let below = isBelowFreeSpaceThreshold
        if below && settings.lowSpaceAlertEnabled && !settings.lowSpaceAlertSentForCurrentDip {
            let freeInt = Int(volume.freeGB.rounded())
            notificationService.sendLowSpaceAlert(freeGB: freeInt, thresholdGB: settings.freeSpaceThresholdGB)
            settings.lowSpaceAlertSentForCurrentDip = true
        } else if !below && settings.lowSpaceAlertSentForCurrentDip {
            settings.lowSpaceAlertSentForCurrentDip = false
        }
    }

    private func recordDailySnapshot(date: Date) {
        let byCategory = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0.totalBytes) })
        let snapshot = CacheDailySnapshot(
            date: date,
            freeBytes: volume.availableImportantBytes,
            totalBytes: volume.totalBytes,
            safeCacheBytes: results.filter { $0.definition.safetyLevel == .safe }.reduce(0) { $0 + $1.totalBytes },
            cautionCacheBytes: results.filter { $0.definition.safetyLevel == .caution }.reduce(0) { $0 + $1.totalBytes },
            protectedCacheBytes: results.filter { $0.definition.safetyLevel == .protected }.reduce(0) { $0 + $1.totalBytes },
            categoryBytes: byCategory
        )

        dailySnapshots.removeAll { $0.id == snapshot.id }
        dailySnapshots.append(snapshot)
        dailySnapshots.sort { $0.date < $1.date }
        if dailySnapshots.count > 30 {
            dailySnapshots = Array(dailySnapshots.suffix(30))
        }
        persistSnapshots()
    }

    private func sumCleanupBytes(monthOffset: Int, now: Date) -> Int64 {
        let cal = Calendar.current
        guard let targetDate = cal.date(byAdding: .month, value: monthOffset, to: now) else { return 0 }
        let targetComps = cal.dateComponents([.year, .month], from: targetDate)
        return cleanupHistory.reduce(Int64(0)) { partial, record in
            let c = cal.dateComponents([.year, .month], from: record.date)
            if c.year == targetComps.year && c.month == targetComps.month {
                return partial + record.freedBytes
            }
            return partial
        }
    }

    private func persistSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Keys.settings)
        }
    }

    private func persistSnapshots() {
        writeJSON(dailySnapshots, named: Keys.snapshotsFile)
    }

    private func persistHistory() {
        writeJSON(cleanupHistory, named: Keys.historyFile)
    }

    private func ensureStorageDir() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: storageDirectory.path) {
            try fm.createDirectory(
                at: storageDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } else {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: storageDirectory.path)
        }
    }

    private func loadJSON<T: Decodable>(_ type: T.Type, named filename: String) -> T? {
        let url = storageDirectory.appendingPathComponent(filename)
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    private func writeJSON<T: Encodable>(_ value: T, named filename: String) {
        do {
            try ensureStorageDir()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(value)
            try data.write(to: storageDirectory.appendingPathComponent(filename), options: [.atomic])
        } catch {
            // Non-fatal persistence failure; keep in-memory state intact.
        }
    }
}
