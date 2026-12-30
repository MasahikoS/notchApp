import Darwin
import Foundation

/// Pure, `nonisolated` filesystem scanner and trash-only executor for 「キャッシュ見張り番」.
/// Safety guarantees:
/// - NEVER calls `removeItem`; cleanup moves eligible entries to Trash via `trashItem`.
/// - NEVER enumerates user document folders (`~/Desktop`, `~/Documents`, `~/Downloads`, `*.photoslibrary`).
/// - Skips symlinks when summing bytes and uses APFS allocated byte keys so sparse files report real disk usage.
/// - Re-validates every target URL's canonical path against registered category roots before trashing.
public enum CacheScanner {
    public struct RunningAppInfo: Equatable, Sendable {
        public let bundleIdentifier: String?
        public let localizedName: String?

        public init(bundleIdentifier: String?, localizedName: String?) {
            self.bundleIdentifier = bundleIdentifier
            self.localizedName = localizedName
        }
    }

    nonisolated public static func expandPath(_ path: String) -> String {
        (path as NSString).expandingTildeInPath
    }

    nonisolated public static func readVolumeCapacity(
        at url: URL = URL(fileURLWithPath: "/"),
        now: Date = Date()
    ) -> VolumeCapacityInfo {
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        guard let values = try? url.resourceValues(forKeys: keys) else {
            return VolumeCapacityInfo(
                totalBytes: 0,
                availableImportantBytes: 0,
                availableStandardBytes: 0,
                measuredAt: now
            )
        }
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let standard = Int64(values.volumeAvailableCapacity ?? 0)
        let important = values.volumeAvailableCapacityForImportantUsage ?? standard
        return VolumeCapacityInfo(
            totalBytes: total,
            availableImportantBytes: important,
            availableStandardBytes: standard,
            measuredAt: now
        )
    }

    /// Detects Full Disk Access quietly without triggering any macOS permission prompt.
    nonisolated public static func checkFullDiskAccess(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> FullDiskAccessState {
        let fm = FileManager()
        let probes = [
            homeDirectory.appendingPathComponent("Library/Safari", isDirectory: true),
            homeDirectory.appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true),
            homeDirectory.appendingPathComponent("Library/Mail", isDirectory: true)
        ]

        var sawExistingProbe = false
        for probe in probes {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: probe.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            sawExistingProbe = true
            do {
                _ = try fm.contentsOfDirectory(atPath: probe.path)
            } catch let error as NSError {
                if isPermissionDeniedError(error) {
                    return .restricted
                }
            }
        }
        return sawExistingProbe ? .granted : .unknown
    }

    nonisolated public static func scanAllCategories(
        catalog: [CacheCategoryDefinition],
        runningApps: [RunningAppInfo],
        recentExclusionDays: Int,
        includeTimeMachine: Bool = true,
        volume: VolumeCapacityInfo? = nil,
        now: Date = Date()
    ) -> [CacheCategoryScanResult] {
        catalog.map { definition in
            scanCategory(
                definition,
                runningApps: runningApps,
                recentExclusionDays: recentExclusionDays,
                includeTimeMachine: includeTimeMachine,
                volume: volume,
                now: now
            )
        }
        .sorted { $0.totalBytes > $1.totalBytes }
    }

    nonisolated public static func scanCategory(
        _ definition: CacheCategoryDefinition,
        runningApps: [RunningAppInfo],
        recentExclusionDays: Int,
        includeTimeMachine: Bool = true,
        volume: VolumeCapacityInfo? = nil,
        now: Date = Date()
    ) -> CacheCategoryScanResult {
        if definition.isSpecialTimeMachine {
            return scanTimeMachineSnapshots(
                definition,
                includeTimeMachine: includeTimeMachine,
                volume: volume
            )
        }

        let fm = FileManager()
        let runningBlockingName = matchingRunningAppName(for: definition, runningApps: runningApps)
        let recentCutoff: Date? = recentExclusionDays > 0
            ? now.addingTimeInterval(-TimeInterval(recentExclusionDays) * 86_400)
            : nil

        var totalBytes: Int64 = 0
        var resolvedPaths: [String] = []
        var latestDate: Date?
        var cleanableEntries: [CacheCleanableEntry] = []
        var permissionDenied = false

        let roots = resolveCandidateURLs(for: definition, fileManager: fm, permissionDenied: &permissionDenied)
        for rootURL in roots {
            resolvedPaths.append(rootURL.standardizedFileURL.path)

            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDir) else {
                continue
            }

            if !isDir.boolValue {
                let measurement = measureSingleFile(
                    rootURL,
                    preferAllocatedSize: definition.usesSparseFileMeasurement || true
                )
                totalBytes += measurement.bytes
                if let m = measurement.lastModified {
                    latestDate = maxDate(latestDate, m)
                }
                if !definition.isDisplayOnly && definition.safetyLevel != .protected {
                    let isRecent = isProtectedByRecentRule(date: measurement.lastModified, cutoff: recentCutoff)
                    cleanableEntries.append(
                        CacheCleanableEntry(
                            url: rootURL,
                            sizeBytes: measurement.bytes,
                            lastModified: measurement.lastModified,
                            isRecentProtected: isRecent
                        )
                    )
                }
                continue
            }

            // Directory: enumerate top-level children so we can apply 7-day protection and trash granularly.
            let childKeys: [URLResourceKey] = [
                .isSymbolicLinkKey,
                .isDirectoryKey,
                .contentModificationDateKey,
                .totalFileAllocatedSizeKey,
                .fileAllocatedSizeKey,
                .fileSizeKey
            ]
            do {
                let children = try fm.contentsOfDirectory(
                    at: rootURL,
                    includingPropertiesForKeys: childKeys,
                    options: []
                )
                for child in children {
                    let vals = try? child.resourceValues(forKeys: Set(childKeys))
                    if vals?.isSymbolicLink == true {
                        continue
                    }
                    let measurement = measureURLRecursively(
                        child,
                        fileManager: fm,
                        preferAllocatedSize: definition.usesSparseFileMeasurement || true,
                        permissionDenied: &permissionDenied
                    )
                    let effectiveDate = maxDate(measurement.lastModified, vals?.contentModificationDate)
                    totalBytes += measurement.bytes
                    if let effectiveDate {
                        latestDate = maxDate(latestDate, effectiveDate)
                    }
                    if !definition.isDisplayOnly && definition.safetyLevel != .protected && measurement.bytes > 0 {
                        let isRecent = isProtectedByRecentRule(date: effectiveDate, cutoff: recentCutoff)
                        cleanableEntries.append(
                            CacheCleanableEntry(
                                url: child,
                                sizeBytes: measurement.bytes,
                                lastModified: effectiveDate,
                                isRecentProtected: isRecent
                            )
                        )
                    }
                }
            } catch let error as NSError {
                if isPermissionDeniedError(error) {
                    permissionDenied = true
                }
            }
        }

        let sortedEntries = cleanableEntries.sorted { $0.sizeBytes > $1.sizeBytes }
        let note: String? = permissionDenied
            ? "フルディスクアクセス未許可のため一部または全項目を読み取れませんでした。"
            : definition.displayOnlyGuidance

        return CacheCategoryScanResult(
            definition: definition,
            totalBytes: totalBytes,
            resolvedPaths: resolvedPaths,
            lastModified: latestDate,
            cleanableEntries: sortedEntries,
            permissionDenied: permissionDenied,
            runningAppBlockingName: runningBlockingName,
            detailNote: note
        )
    }

    /// Builds a mandatory preview cleanup plan obeying all 6 safety devices.
    nonisolated public static func buildCleanPlan(
        results: [CacheCategoryScanResult],
        settings: CacheWatchSettings
    ) -> CacheCleanPlan {
        var items: [CacheCleanPlanItem] = []

        for result in results.sorted(by: { $0.totalBytes > $1.totalBytes }) {
            let def = result.definition

            // Hard Rule 1: Protected (red) and display-only categories NEVER enter a cleanup plan.
            guard def.safetyLevel != .protected && !def.isDisplayOnly else {
                continue
            }

            // Skip disabled categories.
            guard settings.isCategoryEnabled(def.id) else {
                continue
            }

            // Hard Rule 2: Caution (yellow) categories require explicit opt-in in Settings.
            if def.safetyLevel == .caution && !settings.yellowCleanEnabledCategoryIDs.contains(def.id) {
                continue
            }

            guard result.totalBytes > 0 || result.permissionDenied else {
                continue
            }

            if result.permissionDenied {
                items.append(
                    CacheCleanPlanItem(
                        id: def.id,
                        categoryName: def.name,
                        safetyLevel: def.safetyLevel,
                        targetEntries: [],
                        reclaimableBytes: 0,
                        exclusionReason: "読み取り権限がないため除外（FDA を確認）",
                        isSelected: false
                    )
                )
                continue
            }

            // Hard Rule 3: Exclude categories whose parent app is currently running.
            if let runningApp = result.runningAppBlockingName {
                items.append(
                    CacheCleanPlanItem(
                        id: def.id,
                        categoryName: def.name,
                        safetyLevel: def.safetyLevel,
                        targetEntries: [],
                        reclaimableBytes: 0,
                        exclusionReason: "\(runningApp) が起動中のため除外",
                        isSelected: false
                    )
                )
                continue
            }

            // Hard Rule 4: Exclude entries updated within `recentExclusionDays`.
            let staleEntries = result.cleanableEntries.filter { !$0.isRecentProtected }
            let recentEntries = result.cleanableEntries.filter { $0.isRecentProtected }
            let recentBytes = recentEntries.reduce(Int64(0)) { $0 + $1.sizeBytes }

            if staleEntries.isEmpty {
                let reason: String
                if !recentEntries.isEmpty && settings.recentExclusionDays > 0 {
                    reason = "直近 \(settings.recentExclusionDays) 日以内に更新されたため除外"
                } else {
                    reason = "掃除可能な個別項目がありません"
                }
                items.append(
                    CacheCleanPlanItem(
                        id: def.id,
                        categoryName: def.name,
                        safetyLevel: def.safetyLevel,
                        targetEntries: [],
                        reclaimableBytes: 0,
                        recentProtectedCount: recentEntries.count,
                        recentProtectedBytes: recentBytes,
                        exclusionReason: reason,
                        isSelected: false
                    )
                )
                continue
            }

            let reclaimable = staleEntries.reduce(Int64(0)) { $0 + $1.sizeBytes }
            items.append(
                CacheCleanPlanItem(
                    id: def.id,
                    categoryName: def.name,
                    safetyLevel: def.safetyLevel,
                    targetEntries: staleEntries,
                    reclaimableBytes: reclaimable,
                    recentProtectedCount: recentEntries.count,
                    recentProtectedBytes: recentBytes,
                    exclusionReason: nil,
                    isSelected: true
                )
            )
        }

        // Present eligible (cleanable) items first, then excluded items explaining why.
        let ordered = items.sorted { lhs, rhs in
            if lhs.isEligible != rhs.isEligible {
                return lhs.isEligible && !rhs.isEligible
            }
            return lhs.reclaimableBytes > rhs.reclaimableBytes
        }
        return CacheCleanPlan(items: ordered)
    }

    /// Executes a user-confirmed cleanup plan by moving eligible entries to Trash ONLY.
    /// Re-verifies every category against `catalog` and every URL against registered candidate roots.
    nonisolated public static func executeCleanPlan(
        _ plan: CacheCleanPlan,
        catalog: [CacheCategoryDefinition],
        trashHandler: ((URL) throws -> Void)? = nil,
        now: Date = Date()
    ) -> CacheCleanExecutionReport {
        let fm = FileManager()
        let catalogByID = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        let homePath = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        let libraryPath = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library").standardizedFileURL.path

        var freedBytes: Int64 = 0
        var trashedCount = 0
        var cleanedNames: [String] = []
        var skippedErrors: [String] = []

        for item in plan.items where item.isSelected && item.exclusionReason == nil {
            guard let def = catalogByID[item.id] else {
                skippedErrors.append("\(item.categoryName): 未登録カテゴリのためスキップ")
                continue
            }
            guard def.safetyLevel != .protected && !def.isDisplayOnly else {
                skippedErrors.append("\(item.categoryName): 保護カテゴリのためスキップ")
                continue
            }

            let allowedRoots = def.candidatePaths
                .map { URL(fileURLWithPath: expandPath($0)).standardizedFileURL.path }
                .filter { !$0.isEmpty && $0 != "/" && $0 != homePath && $0 != libraryPath }

            var categoryFreed: Int64 = 0
            var categoryTrashed = 0

            for entry in item.targetEntries {
                let targetPath = entry.url.standardizedFileURL.path
                guard isStrictlyInsideAnyRoot(targetPath: targetPath, allowedRoots: allowedRoots) else {
                    skippedErrors.append("\(entry.url.lastPathComponent): 許可ルート外のためスキップ")
                    continue
                }
                guard fm.fileExists(atPath: targetPath) else {
                    continue
                }
                do {
                    if let trashHandler {
                        try trashHandler(entry.url)
                    } else {
                        try fm.trashItem(at: entry.url, resultingItemURL: nil)
                    }
                    categoryFreed += entry.sizeBytes
                    categoryTrashed += 1
                } catch {
                    skippedErrors.append("\(entry.url.lastPathComponent): \(error.localizedDescription)")
                }
            }

            if categoryTrashed > 0 {
                freedBytes += categoryFreed
                trashedCount += categoryTrashed
                cleanedNames.append(item.categoryName)
            }
        }

        return CacheCleanExecutionReport(
            executedAt: now,
            freedBytes: freedBytes,
            trashedItemCount: trashedCount,
            cleanedCategoryNames: cleanedNames,
            skippedErrors: skippedErrors
        )
    }

    // MARK: - Private Helpers

    nonisolated private static func resolveCandidateURLs(
        for definition: CacheCategoryDefinition,
        fileManager: FileManager,
        permissionDenied: inout Bool
    ) -> [URL] {
        var resolved: [URL] = []

        for raw in definition.candidatePaths {
            let expanded = expandPath(raw)
            let url = URL(fileURLWithPath: expanded).standardizedFileURL
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir) else {
                continue
            }

            if let suffix = definition.globSubdirectorySuffix, isDir.boolValue {
                // Only inspect the specific subdirectory (e.g., ~/Pictures/Lightroom), never ~/Pictures itself.
                do {
                    let children = try fileManager.contentsOfDirectory(
                        at: url,
                        includingPropertiesForKeys: [.isDirectoryKey],
                        options: [.skipsHiddenFiles]
                    )
                    for child in children where child.lastPathComponent.hasSuffix(suffix) {
                        resolved.append(child.standardizedFileURL)
                    }
                } catch let error as NSError {
                    if isPermissionDeniedError(error) {
                        permissionDenied = true
                    }
                }
            } else {
                resolved.append(url)
            }
        }

        return resolved
    }

    nonisolated private static func scanTimeMachineSnapshots(
        _ definition: CacheCategoryDefinition,
        includeTimeMachine: Bool,
        volume: VolumeCapacityInfo?
    ) -> CacheCategoryScanResult {
        guard includeTimeMachine, FileManager().isExecutableFile(atPath: "/usr/bin/tmutil") else {
            return CacheCategoryScanResult(
                definition: definition,
                totalBytes: 0,
                resolvedPaths: [],
                lastModified: nil,
                cleanableEntries: [],
                detailNote: definition.displayOnlyGuidance
            )
        }

        let snapshotCount = readLocalSnapshotCount()
        let estimatedBytes: Int64 = (snapshotCount > 0) ? (volume?.purgeableBytes ?? 0) : 0
        let note: String
        if snapshotCount > 0 {
            note = "ローカルスナップショット \(snapshotCount) 件（容量は APFS パージ可能領域の目安・表示のみ）"
        } else {
            note = "検出されたローカルスナップショットはありません（表示のみ）。"
        }

        return CacheCategoryScanResult(
            definition: definition,
            totalBytes: estimatedBytes,
            resolvedPaths: [],
            lastModified: snapshotCount > 0 ? Date() : nil,
            cleanableEntries: [],
            detailNote: note
        )
    }

    nonisolated private static func readLocalSnapshotCount() -> Int {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        process.arguments = ["listlocalsnapshots", "/"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return 0
        }

        let deadline = Date().addingTimeInterval(2.0)
        while process.isRunning && Date() < deadline {
            usleep(50_000)
        }
        if process.isRunning {
            process.terminate()
            return 0
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else {
            return 0
        }
        return output
            .split(whereSeparator: \.isNewline)
            .filter { $0.contains("com.apple.TimeMachine.") }
            .count
    }

    nonisolated private static func matchingRunningAppName(
        for definition: CacheCategoryDefinition,
        runningApps: [RunningAppInfo]
    ) -> String? {
        guard !definition.runningAppBundleIDs.isEmpty || !definition.runningAppBundlePrefixes.isEmpty else {
            return nil
        }
        for app in runningApps {
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty else { continue }
            if definition.runningAppBundleIDs.contains(bundleID) {
                return definition.runningAppDisplayName ?? app.localizedName ?? bundleID
            }
            if definition.runningAppBundlePrefixes.contains(where: { bundleID.hasPrefix($0) }) {
                return definition.runningAppDisplayName ?? app.localizedName ?? bundleID
            }
        }
        return nil
    }

    nonisolated private static func measureSingleFile(
        _ url: URL,
        preferAllocatedSize: Bool
    ) -> (bytes: Int64, lastModified: Date?) {
        let keys: Set<URLResourceKey> = [
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .isSymbolicLinkKey
        ]
        guard let vals = try? url.resourceValues(forKeys: keys),
              vals.isSymbolicLink != true else {
            return (0, nil)
        }
        let size: Int64
        if preferAllocatedSize {
            size = Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
        } else {
            size = Int64(vals.fileSize ?? vals.totalFileAllocatedSize ?? 0)
        }
        return (max(0, size), vals.contentModificationDate)
    }

    nonisolated private static func measureURLRecursively(
        _ root: URL,
        fileManager: FileManager,
        preferAllocatedSize: Bool,
        permissionDenied: inout Bool
    ) -> (bytes: Int64, lastModified: Date?) {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: root.path, isDirectory: &isDir) else {
            return (0, nil)
        }
        if !isDir.boolValue {
            return measureSingleFile(root, preferAllocatedSize: preferAllocatedSize)
        }

        let keys: [URLResourceKey] = [
            .isSymbolicLinkKey,
            .isRegularFileKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]
        let keySet = Set(keys)
        var total: Int64 = 0
        var latest: Date?
        var hitPermissionError = false

        let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, error in
                if isPermissionDeniedError(error as NSError) {
                    hitPermissionError = true
                }
                return true
            }
        )

        while let itemURL = enumerator?.nextObject() as? URL {
            guard let vals = try? itemURL.resourceValues(forKeys: keySet) else { continue }
            if vals.isSymbolicLink == true {
                enumerator?.skipDescendants()
                continue
            }
            if let m = vals.contentModificationDate {
                latest = maxDate(latest, m)
            }
            if vals.isRegularFile == true {
                let sz: Int64
                if preferAllocatedSize {
                    sz = Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
                } else {
                    sz = Int64(vals.fileSize ?? vals.totalFileAllocatedSize ?? 0)
                }
                total += max(0, sz)
            }
        }

        if hitPermissionError {
            permissionDenied = true
        }
        return (total, latest)
    }

    nonisolated private static func isProtectedByRecentRule(date: Date?, cutoff: Date?) -> Bool {
        guard let cutoff, let date else { return false }
        return date >= cutoff
    }

    nonisolated private static func isPermissionDeniedError(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError {
            return true
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)) {
            return true
        }
        return false
    }

    nonisolated private static func maxDate(_ lhs: Date?, _ rhs: Date?) -> Date? {
        switch (lhs, rhs) {
        case let (l?, r?): return max(l, r)
        case let (l?, nil): return l
        case let (nil, r?): return r
        case (nil, nil): return nil
        }
    }

    nonisolated static func isStrictlyInsideAnyRoot(targetPath: String, allowedRoots: [String]) -> Bool {
        let normalizedTarget = URL(fileURLWithPath: targetPath).standardizedFileURL.path
        for root in allowedRoots {
            let normalizedRoot = URL(fileURLWithPath: root).standardizedFileURL.path
            let prefix = normalizedRoot.hasSuffix("/") ? normalizedRoot : normalizedRoot + "/"
            if normalizedTarget.hasPrefix(prefix) && normalizedTarget != normalizedRoot {
                return true
            }
        }
        return false
    }
}
