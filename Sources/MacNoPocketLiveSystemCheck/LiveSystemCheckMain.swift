import Darwin
import Foundation
import MacNoPocketCore
import MacNoPocketLiveSystem

@main
enum LiveSystemCheckMain {
    nonisolated private static func log(_ message: String) {
        print(message)
        fflush(stdout)
    }

    static func main() async {
        let code = await runChecks()
        exit(code)
    }

    private static func runChecks() async -> Int32 {
        log("=== MacNoPocketLiveSystemCheck ===")
        var failures: [String] = []

        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() {
                failures.append(message)
                log("FAIL: \(message)")
            } else {
                log("PASS: \(message)")
            }
        }

        // 1. FocusStore Date-difference sleep immunity check
        log("STEP 1: FocusStore Date-difference check")
        let focusResult: [String] = await MainActor.run {
            var localFail: [String] = []
            func expectLocal(_ cond: @autoclosure () -> Bool, _ msg: String) {
                if !cond() {
                    localFail.append(msg)
                    log("FAIL: \(msg)")
                } else {
                    log("PASS: \(msg)")
                }
            }

            var fakeNow = Date(timeIntervalSince1970: 1_760_000_000)
            let ephemeralDefaults = UserDefaults(suiteName: "MacNoPocketLiveSystemCheck.\(UUID().uuidString)") ?? .standard
            let haptics = HapticsService(isEnabled: false)
            let focus = FocusStore(haptics: haptics, defaults: ephemeralDefaults, clock: { fakeNow })
            focus.settings.soundEnabled = false

            expectLocal(focus.phase == .work && focus.runState == .idle, "FocusStore initializes in idle work phase")
            expectLocal(focus.formattedRemaining == "25:00", "FocusStore default work duration is 25:00")

            focus.startOrResume()
            // Simulate a 10-minute system sleep jump without firing intermediate timers
            fakeNow = fakeNow.addingTimeInterval(600)
            focus.syncRemainingFromClock()
            expectLocal(focus.formattedRemaining == "15:00", "FocusStore remains accurate after 10m sleep jump (got \(focus.formattedRemaining))")

            focus.pause()
            fakeNow = fakeNow.addingTimeInterval(300)
            focus.syncRemainingFromClock()
            expectLocal(focus.formattedRemaining == "15:00", "Paused FocusStore does not advance while paused")

            focus.startOrResume()
            // Advance past end of work session -> must complete and transition to shortBreak
            fakeNow = fakeNow.addingTimeInterval(905)
            focus.syncRemainingFromClock()
            expectLocal(focus.phase == .shortBreak && focus.completedWorkSessions == 1, "FocusStore transitions to shortBreak after work completion (phase=\(focus.phase), count=\(focus.completedWorkSessions))")
            expectLocal(focus.runState == .idle, "FocusStore returns to idle after completing phase")
            return localFail
        }
        failures.append(contentsOf: focusResult)

        // 2. CalendarMeetingLinkExtractor checks
        log("STEP 2: CalendarMeetingLinkExtractor")
        let zoomURL = CalendarMeetingLinkExtractor.extractMeetingURL(
            eventURL: nil,
            location: "Online",
            notes: "Join here: https://us06web.zoom.us/j/12345678901?pwd=abc"
        )
        expect(zoomURL?.host?.contains("zoom.us") == true, "Extracts Zoom URL from notes (got \(zoomURL?.absoluteString ?? "nil"))")

        let meetURL = CalendarMeetingLinkExtractor.extractMeetingURL(
            eventURL: nil,
            location: "https://meet.google.com/abc-defg-hij",
            notes: nil
        )
        expect(meetURL?.host == "meet.google.com", "Extracts Google Meet URL from location")

        let nonMeeting = CalendarMeetingLinkExtractor.extractMeetingURL(
            eventURL: nil,
            location: "会議室 A",
            notes: "資料はローカルフォルダ参照"
        )
        expect(nonMeeting == nil, "Returns nil when no meeting link is present")

        // 2b. CalendarStore 42-day month grid & per-day lookup
        log("STEP 2b: CalendarStore month grid & event lookup")
        let calFailures: [String] = await MainActor.run {
            var localFail: [String] = []
            func expectLocal(_ cond: @autoclosure () -> Bool, _ msg: String) {
                if !cond() {
                    localFail.append(msg)
                    log("FAIL: \(msg)")
                } else {
                    log("PASS: \(msg)")
                }
            }

            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            let feb2026 = cal.date(from: DateComponents(year: 2026, month: 2, day: 15)) ?? Date()
            let dec2026 = cal.date(from: DateComponents(year: 2026, month: 12, day: 29)) ?? Date()
            let febGrid = CalendarStore.monthGridDays(for: feb2026, calendar: cal)
            let decGrid = CalendarStore.monthGridDays(for: dec2026, calendar: cal)
            expectLocal(febGrid.count == 42 && cal.component(.weekday, from: febGrid[0]) == 1, "Feb 2026 grid has 42 dates starting on Sunday")
            expectLocal(decGrid.count == 42 && cal.component(.weekday, from: decGrid[0]) == 1, "Dec 2026 grid has 42 dates starting on Sunday")

            let dayA = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10)) ?? dec2026
            let dayB = cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 15)) ?? dec2026
            let emptyDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 9)) ?? dec2026
            let store = CalendarStore(now: dec2026)
            store.loadPreviewEvents(
                [
                    UpcomingCalendarEvent(id: "a1", title: "定例A", startDate: dayA, endDate: dayA.addingTimeInterval(3600)),
                    UpcomingCalendarEvent(id: "b1", title: "レビューB", startDate: dayB, endDate: dayB.addingTimeInterval(1800))
                ],
                selectedDate: dayA,
                displayedMonth: dec2026,
                calendar: cal
            )
            expectLocal(store.hasEvents(on: dayA, calendar: cal) && store.hasEvents(on: dayB, calendar: cal), "CalendarStore marks event dates in eventDayKeys")
            expectLocal(!store.hasEvents(on: emptyDay, calendar: cal), "CalendarStore leaves empty date without dot")
            expectLocal(store.events(on: dayA, calendar: cal).map(\.id) == ["a1"], "CalendarStore events(on:) returns matching events for dayA")
            expectLocal(store.events(on: emptyDay, calendar: cal).isEmpty, "CalendarStore events(on:) returns empty list for emptyDay")
            return localFail
        }
        failures.append(contentsOf: calFailures)

        // 3. DevStatusParser validation (64KB cap, UTF-8, invalid JSON, valid payload)
        log("STEP 3: DevStatusParser & Unix Domain Socket")
        let validJSON = Data(#"{"state":"running","source":"Claude Code","title":"Build","message":"Compiling","progress":68}"#.utf8)
        do {
            let parsed = try DevStatusParser.parse(validJSON)
            expect(parsed.state == .running && parsed.source == "Claude Code" && parsed.progress == 68, "DevStatusParser parses valid JSON payload accurately")
        } catch {
            expect(false, "DevStatusParser failed on valid payload: \(error)")
        }

        let oversized = Data(repeating: 0x20, count: DevStatusParser.maxPayloadBytes + 1)
        do {
            _ = try DevStatusParser.parse(oversized)
            expect(false, "DevStatusParser must reject >64KB payload")
        } catch DevStatusParseError.payloadTooLarge {
            expect(true, "DevStatusParser rejects >64KB payload safely")
        } catch {
            expect(false, "Unexpected error on oversized payload: \(error)")
        }

        let badUTF8 = Data([0xFF, 0xFE, 0xFD])
        do {
            _ = try DevStatusParser.parse(badUTF8)
            expect(false, "DevStatusParser must reject invalid UTF-8")
        } catch DevStatusParseError.invalidUTF8 {
            expect(true, "DevStatusParser rejects invalid UTF-8 safely")
        } catch {
            expect(false, "Unexpected error on bad UTF-8: \(error)")
        }

        let malformedJSON = Data("{not json".utf8)
        do {
            _ = try DevStatusParser.parse(malformedJSON)
            expect(false, "DevStatusParser must reject malformed JSON")
        } catch DevStatusParseError.invalidJSON {
            expect(true, "DevStatusParser rejects malformed JSON safely")
        } catch {
            expect(false, "Unexpected error on malformed JSON: \(error)")
        }

        // 3b. Real Unix Domain Socket round-trip + 0700/0600 permissions
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mnp-sock-\(UUID().uuidString.prefix(8))", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let devStore = await MainActor.run {
            DevStatusStore(baseDirectory: tempDir, autoStartServer: true)
        }
        let isListening = await MainActor.run { devStore.isListening }
        let sockPath = await MainActor.run { devStore.socketPath }
        expect(isListening, "DevStatusStore started Unix Domain Socket listener")

        if let dirAttrs = try? FileManager.default.attributesOfItem(atPath: tempDir.path),
           let dirPerms = (dirAttrs[.posixPermissions] as? NSNumber)?.intValue {
            expect(dirPerms == 0o700, "DevStatus socket parent dir has 0700 permissions (got \(String(dirPerms, radix: 8)))")
        } else {
            expect(false, "Could not inspect DevStatus parent dir permissions")
        }

        if let sockAttrs = try? FileManager.default.attributesOfItem(atPath: sockPath),
           let sockPerms = (sockAttrs[.posixPermissions] as? NSNumber)?.intValue {
            expect(sockPerms == 0o600, "DevStatus socket file has 0600 permissions (got \(String(sockPerms, radix: 8)))")
        } else {
            expect(false, "Could not inspect DevStatus socket permissions")
        }

        let sendOK = sendToUnixSocket(
            path: sockPath,
            payload: Data(#"{"state":"completed","source":"Xcode","title":"Release","progress":100}"#.utf8)
        )
        expect(sendOK, "Sent JSON payload over AF_UNIX stream socket")

        // Also send invalid JSON to confirm server survives and preserves last valid event
        _ = sendToUnixSocket(path: sockPath, payload: Data("{corrupted".utf8))
        try? await Task.sleep(nanoseconds: 250_000_000)

        let receivedEvent = await MainActor.run { devStore.currentEvent }
        expect(
            receivedEvent?.state == .completed && receivedEvent?.source == "Xcode" && receivedEvent?.progress == 100,
            "DevStatusStore received valid socket event and ignored corrupted JSON (got \(String(describing: receivedEvent)))"
        )
        await MainActor.run { devStore.stopListening() }

        // 4. Media models & palette determinism
        log("STEP 4: Media models & palette")
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let sampleTrack = MediaTrackSnapshot(
            source: .appleMusic,
            title: "Midnight City",
            artist: "M83",
            album: "Hurry Up, We're Dreaming",
            duration: 243,
            position: 60,
            isPlaying: true,
            sampledAt: baseDate
        )
        let est = sampleTrack.estimatedPosition(at: baseDate.addingTimeInterval(24))
        expect(abs(est - 84) < 0.01, "MediaTrackSnapshot interpolates position while playing (got \(est))")
        expect(MediaTrackSnapshot.formatTimestamp(84) == "1:24", "MediaTrackSnapshot formats 84s as 1:24")
        let pausedTrack = MediaTrackSnapshot(
            source: .appleMusic,
            title: "Midnight City",
            artist: "M83",
            album: "Hurry Up, We're Dreaming",
            duration: 243,
            position: 60,
            isPlaying: false,
            sampledAt: baseDate
        )
        let pausedEst = pausedTrack.estimatedPosition(at: baseDate.addingTimeInterval(45))
        expect(abs(pausedEst - 60) < 0.01, "MediaTrackSnapshot stays fixed while paused (got \(pausedEst))")
        let p1 = MediaPalette.forTrack(sampleTrack)
        let p2 = MediaPalette.forTrack(sampleTrack)
        expect(p1 == p2, "MediaPalette is deterministic for identical track metadata")

        // 5. System IOKit power & CoreAudio output inspection (must run safely on headless runners)
        log("STEP 5: SystemPowerService & SystemAudioService")
        let battery = SystemPowerService.currentBatteryInfo()
        log("INFO: SystemPowerService battery = \(battery.statusDescription)")
        expect(!battery.statusDescription.isEmpty, "SystemPowerService returns valid description")

        let outputs = SystemAudioService.outputDevices()
        log("INFO: SystemAudioService output devices count = \(outputs.count)")
        expect(outputs.count >= 0, "SystemAudioService enumerates CoreAudio outputs safely without crashing")

        // 6. WeatherStore default OFF, zero-network guarantee, Open-Meteo JSON parsing, and TTL cache
        log("STEP 6: WeatherStore (default OFF & parser & TTL cache)")
        let weatherSuite = "MacNoPocketLiveSystemCheck.Weather.\(UUID().uuidString)"
        final class LockedDateBox: @unchecked Sendable {
            private let lock = NSLock()
            private var current: Date
            init(_ date: Date) { self.current = date }
            func get() -> Date {
                lock.lock()
                defer { lock.unlock() }
                return current
            }
            func advance(by seconds: TimeInterval) {
                lock.lock()
                defer { lock.unlock() }
                current = current.addingTimeInterval(seconds)
            }
        }
        let weatherClock = LockedDateBox(Date(timeIntervalSince1970: 1_760_000_000))
        final class FetchCounter: @unchecked Sendable {
            private let lock = NSLock()
            private var value = 0
            func increment() -> Int {
                lock.lock()
                defer { lock.unlock() }
                value += 1
                return value
            }
            var count: Int {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
        }
        let fetchCounter = FetchCounter()
        let weatherStore = await MainActor.run {
            let defaults = UserDefaults(suiteName: weatherSuite) ?? .standard
            return WeatherStore(
                defaults: defaults,
                clock: { weatherClock.get() },
                fetcher: { query in
                    _ = fetchCounter.increment()
                    return WeatherSnapshot(
                        locationName: query,
                        temperatureCelsius: 18.4,
                        highCelsius: 21.0,
                        lowCelsius: 12.2,
                        weatherCode: 1,
                        isDay: true,
                        fetchedAt: Date(timeIntervalSince1970: 1_760_000_000)
                    )
                }
            )
        }
        let defaultWeatherEnabled = await MainActor.run { weatherStore.settings.isEnabled }
        expect(!defaultWeatherEnabled, "WeatherStore defaults strictly to OFF on launch")
        await weatherStore.refreshIfNeeded(force: true)
        expect(fetchCounter.count == 0, "WeatherStore performs ZERO network calls while disabled")

        await MainActor.run {
            weatherStore.settings.isEnabled = true
            weatherStore.settings.locationQuery = "東京"
        }
        await weatherStore.refreshIfNeeded(force: false)
        expect(fetchCounter.count == 1, "WeatherStore fetches once when explicitly enabled with a city")
        // Within 30 min TTL -> zero redundant network fetch
        weatherClock.advance(by: 15 * 60)
        await weatherStore.refreshIfNeeded(force: false)
        expect(fetchCounter.count == 1, "WeatherStore reuses 30-min cache without redundant network call")
        // After 31 min in normal mode -> cache expires; in Low Power Mode (60 min TTL) -> still fresh
        let probeDate = weatherClock.get().addingTimeInterval(16 * 60)
        let isFreshNormal = await MainActor.run { weatherStore.isCacheFresh(now: probeDate, isLowPowerMode: false) }
        let isFreshLowPower = await MainActor.run { weatherStore.isCacheFresh(now: probeDate, isLowPowerMode: true) }
        expect(!isFreshNormal && isFreshLowPower, "WeatherStore TTL is 30m normal and 60m in Low Power Mode")

        let sampleGeoJSON = Data(#"{"results":[{"name":"東京","latitude":35.6895,"longitude":139.6917}]}"#.utf8)
        let parsedGeo = try? OpenMeteoWeatherClient.parseGeocodeResponse(sampleGeoJSON)
        expect(parsedGeo?.name == "東京", "OpenMeteoWeatherClient parses geocode JSON")

        let sampleForecastJSON = Data(#"{"current":{"temperature_2m":19.2,"apparent_temperature":18.5,"weather_code":2,"is_day":1},"daily":{"temperature_2m_max":[22.4],"temperature_2m_min":[13.1]}}"#.utf8)
        let parsedForecast = try? OpenMeteoWeatherClient.parseForecastResponse(sampleForecastJSON, locationName: "東京")
        expect(
            parsedForecast?.formattedTemperature == "19°C" && parsedForecast?.conditionDescription == "晴れ時々くもり",
            "OpenMeteoWeatherClient parses forecast JSON & WMO weather code accurately"
        )
        UserDefaults.standard.removePersistentDomain(forName: weatherSuite)

        // 7. PowerEfficiencyMonitor coalescing math
        log("STEP 7: PowerEfficiencyMonitor coalescing parameters")
        let normalSpec = PowerEfficiencyMonitor.coalescedSleepParameters(normalSeconds: 3.0, lowPowerSeconds: 5.0, isLowPowerMode: false)
        let lowPowerSpec = PowerEfficiencyMonitor.coalescedSleepParameters(normalSeconds: 3.0, lowPowerSeconds: 5.0, isLowPowerMode: true)
        expect(lowPowerSpec.duration > normalSpec.duration, "Low Power Mode extends coalesced sleep interval")
        expect(normalSpec.tolerance >= .milliseconds(200), "Kernel timer coalescing tolerance >= 200ms")

        // 8. CacheWatch scanner, safety guards, trash-only execution & persistence
        log("STEP 8: CacheWatchScanner, safety guards & persistence")
        let cacheWatchFailures: [String] = await {
            var localFail: [String] = []
            func expectCW(_ cond: @autoclosure () -> Bool, _ msg: String) {
                if !cond() {
                    localFail.append(msg)
                    log("FAIL: \(msg)")
                } else {
                    log("PASS: \(msg)")
                }
            }

            let fm = FileManager.default
            let fixtureRoot = fm.temporaryDirectory
                .appendingPathComponent("mnp-cache-check-\(UUID().uuidString.prefix(8))", isDirectory: true)
            let storeDir = fixtureRoot.appendingPathComponent("store", isDirectory: true)
            let safeDir = fixtureRoot.appendingPathComponent("safe_davinci", isDirectory: true)
            let smallDir = fixtureRoot.appendingPathComponent("safe_small", isDirectory: true)
            let cautionDir = fixtureRoot.appendingPathComponent("caution_blender", isDirectory: true)
            let dockerDir = fixtureRoot.appendingPathComponent("caution_docker", isDirectory: true)
            let redDir = fixtureRoot.appendingPathComponent("red_backup", isDirectory: true)
            defer { try? fm.removeItem(at: fixtureRoot) }

            for d in [storeDir, safeDir, smallDir, cautionDir, dockerDir, redDir] {
                try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            }

            let baseNow = Date(timeIntervalSince1970: 1_767_000_000)
            let staleDate = baseNow.addingTimeInterval(-14 * 86_400)
            let recentDate = baseNow.addingTimeInterval(-2 * 86_400)

            let staleFile = safeDir.appendingPathComponent("old_cache.bin")
            let recentFile = safeDir.appendingPathComponent("recent_cache.bin")
            let smallFile = smallDir.appendingPathComponent("tiny.bin")
            let cautionFile = cautionDir.appendingPathComponent("temp.blend")
            let dockerFile = dockerDir.appendingPathComponent("Docker.raw")
            let redFile = redDir.appendingPathComponent("Manifest.db")

            try? Data(repeating: 0x11, count: 2 * 1024 * 1024).write(to: staleFile)
            try? Data(repeating: 0x22, count: 1 * 1024 * 1024).write(to: recentFile)
            try? Data(repeating: 0x33, count: 512 * 1024).write(to: smallFile)
            try? Data(repeating: 0x44, count: 1 * 1024 * 1024).write(to: cautionFile)
            try? Data(repeating: 0x55, count: 1 * 1024 * 1024).write(to: dockerFile)
            try? Data(repeating: 0x66, count: 1 * 1024 * 1024).write(to: redFile)

            try? fm.setAttributes([.modificationDate: staleDate], ofItemAtPath: staleFile.path)
            try? fm.setAttributes([.modificationDate: recentDate], ofItemAtPath: recentFile.path)
            try? fm.setAttributes([.modificationDate: staleDate], ofItemAtPath: smallFile.path)
            try? fm.setAttributes([.modificationDate: staleDate], ofItemAtPath: cautionFile.path)
            try? fm.setAttributes([.modificationDate: staleDate], ofItemAtPath: dockerFile.path)
            try? fm.setAttributes([.modificationDate: staleDate], ofItemAtPath: redFile.path)

            let testCatalog: [CacheCategoryDefinition] = [
                CacheCategoryDefinition(
                    id: "test_davinci",
                    name: "DaVinci Resolve キャッシュ",
                    safetyLevel: .safe,
                    candidatePaths: [safeDir.path],
                    runningAppBundlePrefixes: ["com.blackmagic-design.DaVinciResolve"],
                    runningAppDisplayName: "DaVinci Resolve"
                ),
                CacheCategoryDefinition(
                    id: "test_small",
                    name: "小さいキャッシュ",
                    safetyLevel: .safe,
                    candidatePaths: [smallDir.path]
                ),
                CacheCategoryDefinition(
                    id: "test_blender",
                    name: "Blender 一時ファイル",
                    safetyLevel: .caution,
                    candidatePaths: [cautionDir.path]
                ),
                CacheCategoryDefinition(
                    id: "test_docker",
                    name: "Docker VM",
                    safetyLevel: .caution,
                    candidatePaths: [dockerDir.path],
                    isDisplayOnly: true
                ),
                CacheCategoryDefinition(
                    id: "test_red",
                    name: "iPhone バックアップ",
                    safetyLevel: .protected,
                    candidatePaths: [redDir.path],
                    isDisplayOnly: true
                )
            ]

            // 8a. Running app excludes DaVinci Resolve
            let runningResults = CacheScanner.scanAllCategories(
                catalog: testCatalog,
                runningApps: [CacheScanner.RunningAppInfo(bundleIdentifier: "com.blackmagic-design.DaVinciResolve", localizedName: "DaVinci Resolve")],
                recentExclusionDays: 7,
                includeTimeMachine: false,
                now: baseNow
            )
            let runningSettings = CacheWatchSettings(recentExclusionDays: 7)
            let runningPlan = CacheScanner.buildCleanPlan(results: runningResults, settings: runningSettings)
            let davinciRunningItem = runningPlan.items.first(where: { $0.id == "test_davinci" })
            expectCW(
                davinciRunningItem?.isSelected == false && davinciRunningItem?.exclusionReason == "DaVinci Resolve が起動中のため除外",
                "Running DaVinci Resolve excludes its cache with exact reason"
            )
            expectCW(
                !runningPlan.items.contains(where: { $0.id == "test_red" }),
                "Protected (red) category never enters CacheCleanPlan"
            )
            expectCW(
                !runningPlan.items.contains(where: { $0.id == "test_docker" }),
                "Display-only Docker category never enters CacheCleanPlan"
            )
            expectCW(
                !runningPlan.items.contains(where: { $0.id == "test_blender" }),
                "Caution (yellow) category is excluded by default"
            )

            // 8b. Idle apps: only stale entry staged, recent entry protected
            let idleResults = CacheScanner.scanAllCategories(
                catalog: testCatalog,
                runningApps: [],
                recentExclusionDays: 7,
                includeTimeMachine: false,
                now: baseNow
            )
            let idlePlan = CacheScanner.buildCleanPlan(results: idleResults, settings: runningSettings)
            let davinciIdleItem = idlePlan.items.first(where: { $0.id == "test_davinci" })
            expectCW(
                davinciIdleItem?.isSelected == true
                    && davinciIdleItem?.targetEntries.map(\.url.lastPathComponent) == ["old_cache.bin"]
                    && davinciIdleItem?.recentProtectedCount == 1,
                "7-day recent rule stages only old_cache.bin and protects recent_cache.bin"
            )

            // 8c. Direct injection of red entry into executeCleanPlan must be refused
            let forgedPlan = CacheCleanPlan(items: [
                CacheCleanPlanItem(
                    id: "test_red",
                    categoryName: "iPhone バックアップ",
                    safetyLevel: .protected,
                    targetEntries: [CacheCleanableEntry(url: redFile, sizeBytes: 1024, lastModified: staleDate, isRecentProtected: false)],
                    reclaimableBytes: 1024,
                    isSelected: true
                ),
                davinciIdleItem!
            ])
            var trashedNames: [String] = []
            let report = CacheScanner.executeCleanPlan(
                forgedPlan,
                catalog: testCatalog,
                trashHandler: { url in
                    trashedNames.append(url.lastPathComponent)
                },
                now: baseNow
            )
            expectCW(
                trashedNames == ["old_cache.bin"] && report.trashedItemCount == 1,
                "executeCleanPlan trashes ONLY old_cache.bin and refuses protected red item (trashed=\(trashedNames))"
            )
            expectCW(
                !report.skippedErrors.isEmpty,
                "executeCleanPlan records skip error for refused protected category"
            )

            // 8d. CacheWatchStore aggregations (sub-0.1 GB その他, 7-day delta, monthly history persistence)
            let cwSuite = "MacNoPocketLiveSystemCheck.CacheWatch.\(UUID().uuidString)"
            let cwDefaults = UserDefaults(suiteName: cwSuite) ?? .standard
            let mainFailures: [String] = await MainActor.run {
                var localMainFail: [String] = []
                func expectMain(_ cond: @autoclosure () -> Bool, _ msg: String) {
                    if !cond() {
                        localMainFail.append(msg)
                        log("FAIL: \(msg)")
                    } else {
                        log("PASS: \(msg)")
                    }
                }

                let store = CacheWatchStore(
                    defaults: cwDefaults,
                    baseDirectory: storeDir,
                    catalog: testCatalog,
                    autoScanOnInit: false,
                    includeTimeMachine: false,
                    nowProvider: { baseNow }
                )
                let fakeResults = [
                    CacheCategoryScanResult(definition: testCatalog[0], totalBytes: 18_400_000_000, resolvedPaths: [safeDir.path], lastModified: staleDate, cleanableEntries: []),
                    CacheCategoryScanResult(definition: testCatalog[1], totalBytes: 60_000_000, resolvedPaths: [smallDir.path], lastModified: staleDate, cleanableEntries: [])
                ]
                let prevMonthDate = Calendar.current.date(byAdding: .month, value: -1, to: baseNow) ?? baseNow
                let snapshots = [
                    CacheDailySnapshot(date: baseNow.addingTimeInterval(-7 * 86_400), freeBytes: 251_000_000_000, totalBytes: 512_000_000_000, safeCacheBytes: 15_000_000_000, cautionCacheBytes: 0, protectedCacheBytes: 0),
                    CacheDailySnapshot(date: baseNow, freeBytes: 248_000_000_000, totalBytes: 512_000_000_000, safeCacheBytes: 18_200_000_000, cautionCacheBytes: 0, protectedCacheBytes: 0)
                ]
                let history = [
                    CacheCleanupRecord(date: prevMonthDate, categoryNames: ["Xcode DerivedData"], freedBytes: 32_000_000_000, itemCount: 4)
                ]
                store.loadPreviewState(
                    volume: VolumeCapacityInfo(totalBytes: 512_000_000_000, availableImportantBytes: 248_000_000_000, availableStandardBytes: 240_000_000_000, measuredAt: baseNow),
                    results: fakeResults,
                    snapshots: snapshots,
                    history: history
                )
                expectMain(
                    store.primaryDisplayRows.count == 1 && store.otherBucketResults.count == 1 && store.otherBucketBytes == 60_000_000,
                    "Categories under 0.1 GB aggregate into その他 bucket"
                )
                expectMain(
                    store.weeklyDeltaBytes == 3_200_000_000 && store.weeklyDeltaLabel.contains("+3.2 GB"),
                    "Weekly delta computes +3.2 GB accurately (got \(store.weeklyDeltaLabel))"
                )
                expectMain(
                    store.monthlyCleanupSummary.contains("32.0 GB"),
                    "Monthly cleanup summary reports last month 32.0 GB (got \(store.monthlyCleanupSummary))"
                )
                // Verify yellow opt-in cannot enable display-only Docker
                store.setYellowCleanEnabled("test_docker", enabled: true)
                expectMain(
                    !store.settings.yellowCleanEnabledCategoryIDs.contains("test_docker"),
                    "Display-only Docker cannot be opted in for cleanup"
                )
                store.setYellowCleanEnabled("test_blender", enabled: true)
                expectMain(
                    store.settings.yellowCleanEnabledCategoryIDs.contains("test_blender"),
                    "Cleanable yellow category can be opted in explicitly"
                )
                return localMainFail
            }
            localFail.append(contentsOf: mainFailures)
            UserDefaults.standard.removePersistentDomain(forName: cwSuite)
            return localFail
        }()
        failures.append(contentsOf: cacheWatchFailures)

        if failures.isEmpty {
            log("All MacNoPocketLiveSystemCheck assertions passed.")
            return 0
        } else {
            log("MacNoPocketLiveSystemCheck failed with \(failures.count) error(s).")
            return 1
        }
    }

    nonisolated private static func sendToUnixSocket(path: String, payload: Data) -> Bool {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return false }
        withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
            rawBuf.copyBytes(from: pathBytes.map { UInt8(bitPattern: $0) })
        }

        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { return false }

        return payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            let written = Darwin.write(fd, base, payload.count)
            return written == payload.count
        }
    }
}
