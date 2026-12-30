import Foundation
import MacNoPocketCore
import SwiftUI

/// Safety classification for cache categories.
/// - `safe` (緑): Regenerable cache; eligible for previewed trash-only cleanup by default.
/// - `caution` (黄): Re-downloadable or recomputable cache; display-only by default, opt-in cleanable unless `isDisplayOnly`.
/// - `protected` (赤): Potentially irreplaceable user data; strictly display-only and NEVER cleanable.
public enum CacheSafetyLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case safe
    case caution
    case protected

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .safe: return "安全"
        case .caution: return "注意"
        case .protected: return "保護（表示のみ）"
        }
    }

    public var shortLabel: String {
        switch self {
        case .safe: return "安全"
        case .caution: return "注意"
        case .protected: return "表示のみ"
        }
    }

    public var color: Color {
        switch self {
        case .safe: return DesignTokens.shelfMint
        case .caution: return DesignTokens.focusAmber
        case .protected: return DesignTokens.errorRed
        }
    }

    public var description: String {
        switch self {
        case .safe: return "消しても再生成されるキャッシュのみ（プレビュー後にゴミ箱へ移動）"
        case .caution: return "消せますが再ダウンロード・再計算が発生（初期状態は表示のみ）"
        case .protected: return "大切なデータの可能性があるため表示のみ（絶対に削除しません）"
        }
    }
}

/// Menu bar appearance options for the storage watchdog.
public enum CacheMenuBarDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case iconAndCapacity
    case capacityOnly
    case iconOnly
    case off

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .iconAndCapacity: return "アイコン＋空き容量（例: 248GB）"
        case .capacityOnly: return "空き容量のみ（例: 248GB）"
        case .iconOnly: return "アイコンのみ"
        case .off: return "非表示（標準アイコンのみ）"
        }
    }
}

/// Background scan cadence (strictly low-frequency to protect battery life).
public enum CacheScanFrequency: String, Codable, CaseIterable, Identifiable, Sendable {
    case onLaunchOnly
    case daily

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .onLaunchOnly: return "起動時のみ"
        case .daily: return "1日1回（起動時＋24時間ごと）"
        }
    }
}

/// Read-only Full Disk Access status detected without triggering OS prompts.
public enum FullDiskAccessState: String, Codable, Sendable {
    case unknown
    case granted
    case restricted

    public var localizedLabel: String {
        switch self {
        case .unknown: return "未確認"
        case .granted: return "許可済み"
        case .restricted: return "一部制限あり（FDA 未許可）"
        }
    }
}

/// Decimal-GB (`10^9` bytes) formatting matching macOS Finder & Storage Settings.
public enum CacheByteFormatter {
    public static let bytesPerDecimalGB: Int64 = 1_000_000_000
    public static let displayMinimumThresholdBytes: Int64 = 100_000_000 // 0.1 GB

    nonisolated public static func toGB(_ bytes: Int64) -> Double {
        Double(max(0, bytes)) / Double(bytesPerDecimalGB)
    }

    nonisolated public static func formatGB(_ bytes: Int64, includeSpace: Bool = true) -> String {
        let clamped = max(0, bytes)
        let gb = Double(clamped) / Double(bytesPerDecimalGB)
        let sep = includeSpace ? " " : ""
        if gb >= 100 {
            return String(format: "%.0f%@GB", gb, sep)
        } else if gb >= 0.1 {
            return String(format: "%.1f%@GB", gb, sep)
        } else if clamped >= 1_000_000 {
            let mb = Int((Double(clamped) / 1_000_000.0).rounded())
            return "\(mb)\(sep)MB"
        } else if clamped == 0 {
            return "0.0\(sep)GB"
        } else {
            return "1\(sep)MB 未満"
        }
    }

    nonisolated public static func formatCompactIntegerGB(_ bytes: Int64) -> String {
        let gb = Int((Double(max(0, bytes)) / Double(bytesPerDecimalGB)).rounded())
        return "\(gb)GB"
    }

    nonisolated public static func formatDeltaGB(_ deltaBytes: Int64) -> String {
        let sign = deltaBytes >= 0 ? "+" : "-"
        let absGB = Double(abs(deltaBytes)) / Double(bytesPerDecimalGB)
        if absGB < 0.05 {
            return "±0.0 GB"
        }
        return String(format: "%@%.1f GB", sign, absGB)
    }
}

/// Volume free/total storage snapshot using decimal GB semantics.
public struct VolumeCapacityInfo: Codable, Equatable, Sendable {
    public let totalBytes: Int64
    public let availableImportantBytes: Int64
    public let availableStandardBytes: Int64
    public let measuredAt: Date

    public init(
        totalBytes: Int64,
        availableImportantBytes: Int64,
        availableStandardBytes: Int64,
        measuredAt: Date = Date()
    ) {
        self.totalBytes = max(0, totalBytes)
        self.availableImportantBytes = max(0, availableImportantBytes)
        self.availableStandardBytes = max(0, availableStandardBytes)
        self.measuredAt = measuredAt
    }

    public var usedBytes: Int64 {
        max(0, totalBytes - availableImportantBytes)
    }

    public var purgeableBytes: Int64 {
        max(0, availableImportantBytes - availableStandardBytes)
    }

    public var freeGB: Double {
        CacheByteFormatter.toGB(availableImportantBytes)
    }

    public var totalGB: Double {
        CacheByteFormatter.toGB(totalBytes)
    }

    public var formattedFreeCompact: String {
        CacheByteFormatter.formatCompactIntegerGB(availableImportantBytes)
    }

    public var formattedFreeSummary: String {
        let freeInt = Int((Double(availableImportantBytes) / Double(CacheByteFormatter.bytesPerDecimalGB)).rounded())
        let totalInt = Int((Double(totalBytes) / Double(CacheByteFormatter.bytesPerDecimalGB)).rounded())
        return "空き \(freeInt) GB / \(totalInt) GB"
    }

    public static let placeholder = VolumeCapacityInfo(
        totalBytes: 0,
        availableImportantBytes: 0,
        availableStandardBytes: 0
    )
}

/// Declarative definition of a monitored cache or protected storage category.
public struct CacheCategoryDefinition: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let safetyLevel: CacheSafetyLevel
    public let candidatePaths: [String]
    public let globSubdirectorySuffix: String?
    public let runningAppBundleIDs: [String]
    public let runningAppBundlePrefixes: [String]
    public let runningAppDisplayName: String?
    public let isDisplayOnly: Bool
    public let isSpecialTimeMachine: Bool
    public let usesSparseFileMeasurement: Bool
    public let displayOnlyGuidance: String?
    public let defaultThresholdGB: Int
    public let mayRequireFullDiskAccess: Bool

    public init(
        id: String,
        name: String,
        safetyLevel: CacheSafetyLevel,
        candidatePaths: [String],
        globSubdirectorySuffix: String? = nil,
        runningAppBundleIDs: [String] = [],
        runningAppBundlePrefixes: [String] = [],
        runningAppDisplayName: String? = nil,
        isDisplayOnly: Bool = false,
        isSpecialTimeMachine: Bool = false,
        usesSparseFileMeasurement: Bool = false,
        displayOnlyGuidance: String? = nil,
        defaultThresholdGB: Int = 10,
        mayRequireFullDiskAccess: Bool = false
    ) {
        self.id = id
        self.name = name
        self.safetyLevel = safetyLevel
        self.candidatePaths = candidatePaths
        self.globSubdirectorySuffix = globSubdirectorySuffix
        self.runningAppBundleIDs = runningAppBundleIDs
        self.runningAppBundlePrefixes = runningAppBundlePrefixes
        self.runningAppDisplayName = runningAppDisplayName
        self.isDisplayOnly = isDisplayOnly || safetyLevel == .protected
        self.isSpecialTimeMachine = isSpecialTimeMachine
        self.usesSparseFileMeasurement = usesSparseFileMeasurement
        self.displayOnlyGuidance = displayOnlyGuidance
        self.defaultThresholdGB = defaultThresholdGB
        self.mayRequireFullDiskAccess = mayRequireFullDiskAccess
    }

    public static let defaultCatalog: [CacheCategoryDefinition] = [
        // 🟢 Safe (6 categories — regenerable cache only)
        CacheCategoryDefinition(
            id: "davinci_resolve_cache",
            name: "DaVinci Resolve キャッシュ",
            safetyLevel: .safe,
            candidatePaths: [
                "~/Movies/CacheClip",
                "~/Library/Caches/Blackmagic Design/DaVinci Resolve"
            ],
            runningAppBundlePrefixes: ["com.blackmagic-design.DaVinciResolve"],
            runningAppDisplayName: "DaVinci Resolve",
            defaultThresholdGB: 20
        ),
        CacheCategoryDefinition(
            id: "xcode_derived_data",
            name: "Xcode DerivedData",
            safetyLevel: .safe,
            candidatePaths: [
                "~/Library/Developer/Xcode/DerivedData"
            ],
            runningAppBundleIDs: ["com.apple.dt.Xcode"],
            runningAppDisplayName: "Xcode",
            defaultThresholdGB: 15
        ),
        CacheCategoryDefinition(
            id: "adobe_media_cache",
            name: "Adobe Media Cache",
            safetyLevel: .safe,
            candidatePaths: [
                "~/Library/Application Support/Adobe/Common/Media Cache Files",
                "~/Library/Application Support/Adobe/Common/Media Cache",
                "~/Library/Application Support/Adobe/Common/Peak Files"
            ],
            runningAppBundlePrefixes: ["com.adobe."],
            runningAppDisplayName: "Adobe アプリ",
            defaultThresholdGB: 10
        ),
        CacheCategoryDefinition(
            id: "homebrew_cache",
            name: "Homebrew キャッシュ",
            safetyLevel: .safe,
            candidatePaths: [
                "~/Library/Caches/Homebrew"
            ],
            defaultThresholdGB: 5
        ),
        CacheCategoryDefinition(
            id: "package_manager_cache",
            name: "パッケージキャッシュ (npm/yarn/pip)",
            safetyLevel: .safe,
            candidatePaths: [
                "~/.npm/_cacache",
                "~/Library/Caches/Yarn",
                "~/Library/Caches/pip",
                "~/Library/Caches/CocoaPods",
                "~/Library/Caches/org.swift.swiftpm"
            ],
            defaultThresholdGB: 5
        ),
        CacheCategoryDefinition(
            id: "gradle_cache",
            name: "Gradle キャッシュ",
            safetyLevel: .safe,
            candidatePaths: [
                "~/.gradle/caches"
            ],
            runningAppBundleIDs: [
                "com.google.android.studio",
                "com.jetbrains.intellij",
                "com.jetbrains.intellij.ce"
            ],
            runningAppDisplayName: "Android Studio / IntelliJ",
            defaultThresholdGB: 5
        ),

        // 🟡 Caution (4 categories — display-only by default; opt-in cleanable except Docker)
        CacheCategoryDefinition(
            id: "browser_cache",
            name: "ブラウザキャッシュ (Chrome / Safari)",
            safetyLevel: .caution,
            candidatePaths: [
                "~/Library/Caches/Google/Chrome",
                "~/Library/Caches/com.apple.Safari"
            ],
            runningAppBundleIDs: ["com.google.Chrome", "com.apple.Safari"],
            runningAppDisplayName: "Chrome / Safari",
            defaultThresholdGB: 5,
            mayRequireFullDiskAccess: true
        ),
        CacheCategoryDefinition(
            id: "music_app_cache",
            name: "音楽アプリキャッシュ (Spotify)",
            safetyLevel: .caution,
            candidatePaths: [
                "~/Library/Caches/com.spotify.client",
                "~/Library/Application Support/Spotify/PersistentCache"
            ],
            runningAppBundleIDs: ["com.spotify.client"],
            runningAppDisplayName: "Spotify",
            defaultThresholdGB: 5
        ),
        CacheCategoryDefinition(
            id: "blender_temp",
            name: "Blender 一時ファイル",
            safetyLevel: .caution,
            candidatePaths: [
                "~/Library/Caches/Blender",
                "~/Library/Application Support/Blender/tmp"
            ],
            runningAppBundleIDs: ["org.blenderfoundation.blender"],
            runningAppDisplayName: "Blender",
            defaultThresholdGB: 5
        ),
        CacheCategoryDefinition(
            id: "docker_images",
            name: "Docker 未使用イメージ / VM",
            safetyLevel: .caution,
            candidatePaths: [
                "~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw",
                "~/.orbstack/data/data.img",
                "~/.colima/_lima"
            ],
            isDisplayOnly: true,
            usesSparseFileMeasurement: true,
            displayOnlyGuidance: "削除は Docker Desktop または docker system prune で実行してください。",
            defaultThresholdGB: 20
        ),

        // 🔴 Protected (4 categories — strictly display-only, NEVER cleanable)
        CacheCategoryDefinition(
            id: "ios_backups",
            name: "iPhone / iPad バックアップ",
            safetyLevel: .protected,
            candidatePaths: [
                "~/Library/Application Support/MobileSync/Backup"
            ],
            isDisplayOnly: true,
            displayOnlyGuidance: "大切な端末バックアップのため表示のみです（Finder / 設定から管理）。",
            defaultThresholdGB: 50,
            mayRequireFullDiskAccess: true
        ),
        CacheCategoryDefinition(
            id: "timemachine_snapshots",
            name: "Time Machine スナップショット",
            safetyLevel: .protected,
            candidatePaths: [],
            isDisplayOnly: true,
            isSpecialTimeMachine: true,
            displayOnlyGuidance: "APFS ローカルスナップショットは macOS が自動回収します（表示のみ）。",
            defaultThresholdGB: 30
        ),
        CacheCategoryDefinition(
            id: "lightroom_previews",
            name: "Lightroom カタログプレビュー",
            safetyLevel: .protected,
            candidatePaths: [
                "~/Pictures/Lightroom",
                "~/Library/Caches/Adobe/Lightroom"
            ],
            globSubdirectorySuffix: ".lrdata",
            isDisplayOnly: true,
            displayOnlyGuidance: "カタログ保護のため表示のみです（不要時は Lightroom 内で破棄）。",
            defaultThresholdGB: 20
        ),
        CacheCategoryDefinition(
            id: "xcode_archives",
            name: "Xcode Archives",
            safetyLevel: .protected,
            candidatePaths: [
                "~/Library/Developer/Xcode/Archives"
            ],
            isDisplayOnly: true,
            displayOnlyGuidance: "配布済みビルドの記録のため表示のみです（Organizer から管理）。",
            defaultThresholdGB: 15
        )
    ]
}

/// A single top-level child directory/file inside a cache root, allowing granular 7-day protection and trashing.
public struct CacheCleanableEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let url: URL
    public let sizeBytes: Int64
    public let lastModified: Date?
    public let isRecentProtected: Bool

    public init(
        url: URL,
        sizeBytes: Int64,
        lastModified: Date?,
        isRecentProtected: Bool
    ) {
        self.id = url.standardizedFileURL.path
        self.url = url
        self.sizeBytes = max(0, sizeBytes)
        self.lastModified = lastModified
        self.isRecentProtected = isRecentProtected
    }
}

/// Result of scanning one cache category.
public struct CacheCategoryScanResult: Identifiable, Equatable, Sendable {
    public let id: String
    public let definition: CacheCategoryDefinition
    public let totalBytes: Int64
    public let resolvedPaths: [String]
    public let lastModified: Date?
    public let cleanableEntries: [CacheCleanableEntry]
    public let permissionDenied: Bool
    public let runningAppBlockingName: String?
    public let detailNote: String?

    public init(
        definition: CacheCategoryDefinition,
        totalBytes: Int64,
        resolvedPaths: [String],
        lastModified: Date?,
        cleanableEntries: [CacheCleanableEntry],
        permissionDenied: Bool = false,
        runningAppBlockingName: String? = nil,
        detailNote: String? = nil
    ) {
        self.id = definition.id
        self.definition = definition
        self.totalBytes = max(0, totalBytes)
        self.resolvedPaths = resolvedPaths
        self.lastModified = lastModified
        self.cleanableEntries = cleanableEntries
        self.permissionDenied = permissionDenied
        self.runningAppBlockingName = runningAppBlockingName
        self.detailNote = detailNote
    }

    public var displayPaths: [String] {
        resolvedPaths.isEmpty ? definition.candidatePaths : resolvedPaths
    }

    public var formattedSize: String {
        CacheByteFormatter.formatGB(totalBytes)
    }

    public var formattedLastModified: String {
        guard let lastModified else { return "不明" }
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: lastModified)
        let y = comps.year ?? 0
        let m = comps.month ?? 0
        let d = comps.day ?? 0
        let hh = comps.hour ?? 0
        let mm = comps.minute ?? 0
        return String(format: "%04d/%02d/%02d %02d:%02d", y, m, d, hh, mm)
    }
}

/// One line item inside a mandatory pre-cleanup preview.
public struct CacheCleanPlanItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let categoryName: String
    public let safetyLevel: CacheSafetyLevel
    public let targetEntries: [CacheCleanableEntry]
    public let reclaimableBytes: Int64
    public let recentProtectedCount: Int
    public let recentProtectedBytes: Int64
    public let exclusionReason: String?
    public var isSelected: Bool

    public init(
        id: String,
        categoryName: String,
        safetyLevel: CacheSafetyLevel,
        targetEntries: [CacheCleanableEntry],
        reclaimableBytes: Int64,
        recentProtectedCount: Int = 0,
        recentProtectedBytes: Int64 = 0,
        exclusionReason: String? = nil,
        isSelected: Bool
    ) {
        self.id = id
        self.categoryName = categoryName
        self.safetyLevel = safetyLevel
        self.targetEntries = targetEntries
        self.reclaimableBytes = max(0, reclaimableBytes)
        self.recentProtectedCount = recentProtectedCount
        self.recentProtectedBytes = max(0, recentProtectedBytes)
        self.exclusionReason = exclusionReason
        self.isSelected = (exclusionReason == nil) ? isSelected : false
    }

    public var isEligible: Bool {
        exclusionReason == nil && !targetEntries.isEmpty
    }
}

/// Complete previewed cleanup plan shown before moving anything to Trash.
public struct CacheCleanPlan: Equatable, Sendable {
    public let createdAt: Date
    public var items: [CacheCleanPlanItem]

    public init(createdAt: Date = Date(), items: [CacheCleanPlanItem]) {
        self.createdAt = createdAt
        self.items = items
    }

    public var eligibleItems: [CacheCleanPlanItem] {
        items.filter { $0.isEligible }
    }

    public var excludedItems: [CacheCleanPlanItem] {
        items.filter { !$0.isEligible }
    }

    public var selectedItems: [CacheCleanPlanItem] {
        items.filter { $0.isEligible && $0.isSelected }
    }

    public var selectedReclaimableBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.reclaimableBytes }
    }
}

/// Result summary returned after moving selected entries to Trash.
public struct CacheCleanExecutionReport: Equatable, Sendable {
    public let executedAt: Date
    public let freedBytes: Int64
    public let trashedItemCount: Int
    public let cleanedCategoryNames: [String]
    public let skippedErrors: [String]

    public init(
        executedAt: Date = Date(),
        freedBytes: Int64,
        trashedItemCount: Int,
        cleanedCategoryNames: [String],
        skippedErrors: [String]
    ) {
        self.executedAt = executedAt
        self.freedBytes = max(0, freedBytes)
        self.trashedItemCount = trashedItemCount
        self.cleanedCategoryNames = cleanedCategoryNames
        self.skippedErrors = skippedErrors
    }
}

/// Daily historical snapshot powering 7-day delta and 30-day stacked bar chart.
public struct CacheDailySnapshot: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let date: Date
    public let freeBytes: Int64
    public let totalBytes: Int64
    public let safeCacheBytes: Int64
    public let cautionCacheBytes: Int64
    public let protectedCacheBytes: Int64
    public let categoryBytes: [String: Int64]

    public init(
        date: Date,
        freeBytes: Int64,
        totalBytes: Int64,
        safeCacheBytes: Int64,
        cautionCacheBytes: Int64,
        protectedCacheBytes: Int64,
        categoryBytes: [String: Int64] = [:],
        calendar: Calendar = .current
    ) {
        self.id = Self.dayKey(for: date, calendar: calendar)
        self.date = date
        self.freeBytes = max(0, freeBytes)
        self.totalBytes = max(0, totalBytes)
        self.safeCacheBytes = max(0, safeCacheBytes)
        self.cautionCacheBytes = max(0, cautionCacheBytes)
        self.protectedCacheBytes = max(0, protectedCacheBytes)
        self.categoryBytes = categoryBytes
    }

    public var totalTrackedCacheBytes: Int64 {
        safeCacheBytes + cautionCacheBytes + protectedCacheBytes
    }

    nonisolated public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Persistent audit log entry for every completed trash cleanup.
public struct CacheCleanupRecord: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let date: Date
    public let categoryNames: [String]
    public let freedBytes: Int64
    public let itemCount: Int

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        categoryNames: [String],
        freedBytes: Int64,
        itemCount: Int
    ) {
        self.id = id
        self.date = date
        self.categoryNames = categoryNames
        self.freedBytes = max(0, freedBytes)
        self.itemCount = max(0, itemCount)
    }

    public var formattedDate: String {
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04d/%02d/%02d %02d:%02d",
            comps.year ?? 0,
            comps.month ?? 0,
            comps.day ?? 0,
            comps.hour ?? 0,
            comps.minute ?? 0
        )
    }
}

/// Persisted user preferences for 「キャッシュ見張り番」.
public struct CacheWatchSettings: Codable, Equatable, Sendable {
    public var menuBarDisplayMode: CacheMenuBarDisplayMode
    public var scanFrequency: CacheScanFrequency
    public var freeSpaceThresholdGB: Int
    public var recentExclusionDays: Int
    public var weeklyDigestEnabled: Bool
    public var weeklyDigestWeekday: Int // 1 = Sunday ... 7 = Saturday
    public var weeklyDigestHour: Int    // 0 ... 23
    public var lowSpaceAlertEnabled: Bool
    public var lowSpaceAlertSentForCurrentDip: Bool
    public var disabledCategoryIDs: Set<String>
    public var yellowCleanEnabledCategoryIDs: Set<String>
    public var categoryThresholdsGB: [String: Int]
    public var hasDismissedFDABanner: Bool

    public init(
        menuBarDisplayMode: CacheMenuBarDisplayMode = .iconAndCapacity,
        scanFrequency: CacheScanFrequency = .daily,
        freeSpaceThresholdGB: Int = 100,
        recentExclusionDays: Int = 7,
        weeklyDigestEnabled: Bool = false,
        weeklyDigestWeekday: Int = 1,
        weeklyDigestHour: Int = 20,
        lowSpaceAlertEnabled: Bool = false,
        lowSpaceAlertSentForCurrentDip: Bool = false,
        disabledCategoryIDs: Set<String> = [],
        yellowCleanEnabledCategoryIDs: Set<String> = [],
        categoryThresholdsGB: [String: Int] = [:],
        hasDismissedFDABanner: Bool = false
    ) {
        self.menuBarDisplayMode = menuBarDisplayMode
        self.scanFrequency = scanFrequency
        self.freeSpaceThresholdGB = min(500, max(20, freeSpaceThresholdGB))
        self.recentExclusionDays = max(0, recentExclusionDays)
        self.weeklyDigestEnabled = weeklyDigestEnabled
        self.weeklyDigestWeekday = min(7, max(1, weeklyDigestWeekday))
        self.weeklyDigestHour = min(23, max(0, weeklyDigestHour))
        self.lowSpaceAlertEnabled = lowSpaceAlertEnabled
        self.lowSpaceAlertSentForCurrentDip = lowSpaceAlertSentForCurrentDip
        self.disabledCategoryIDs = disabledCategoryIDs
        self.yellowCleanEnabledCategoryIDs = yellowCleanEnabledCategoryIDs
        self.categoryThresholdsGB = categoryThresholdsGB
        self.hasDismissedFDABanner = hasDismissedFDABanner
    }

    public func isCategoryEnabled(_ id: String) -> Bool {
        !disabledCategoryIDs.contains(id)
    }

    public func thresholdGB(for definition: CacheCategoryDefinition) -> Int {
        categoryThresholdsGB[definition.id] ?? definition.defaultThresholdGB
    }
}
