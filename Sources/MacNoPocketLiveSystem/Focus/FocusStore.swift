import AppKit
import Foundation
import MacNoPocketCore
import Observation
import SwiftUI

public enum FocusPhase: String, CaseIterable, Codable, Identifiable, Sendable {
    case work
    case shortBreak
    case longBreak

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .work: return "集中"
        case .shortBreak: return "短休憩"
        case .longBreak: return "長休憩"
        }
    }

    public var accentColor: Color {
        switch self {
        case .work: return DesignTokens.focusAmber
        case .shortBreak: return DesignTokens.shelfMint
        case .longBreak: return DesignTokens.devBlue
        }
    }
}

public enum FocusRunState: Equatable, Sendable {
    case idle
    case running
    case paused
}

public struct FocusSettings: Codable, Equatable, Sendable {
    public var workMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var sessionsBeforeLongBreak: Int
    public var soundEnabled: Bool

    public init(
        workMinutes: Int = 25,
        shortBreakMinutes: Int = 5,
        longBreakMinutes: Int = 15,
        sessionsBeforeLongBreak: Int = 4,
        soundEnabled: Bool = true
    ) {
        self.workMinutes = max(1, min(120, workMinutes))
        self.shortBreakMinutes = max(1, min(60, shortBreakMinutes))
        self.longBreakMinutes = max(1, min(60, longBreakMinutes))
        self.sessionsBeforeLongBreak = max(1, min(8, sessionsBeforeLongBreak))
        self.soundEnabled = soundEnabled
    }

    public func duration(for phase: FocusPhase) -> TimeInterval {
        switch phase {
        case .work: return TimeInterval(workMinutes * 60)
        case .shortBreak: return TimeInterval(shortBreakMinutes * 60)
        case .longBreak: return TimeInterval(longBreakMinutes * 60)
        }
    }
}

/// Date-difference Pomodoro timer immune to sleep drift with zero timers running while idle/paused (Spec §2.8).
@Observable
@MainActor
public final class FocusStore {
    public var settings: FocusSettings {
        didSet {
            if runState == .idle {
                remainingSeconds = settings.duration(for: phase)
            }
            persistSettings()
            notifyCollapsedStatus()
        }
    }
    public private(set) var phase: FocusPhase = .work
    public private(set) var runState: FocusRunState = .idle
    public private(set) var remainingSeconds: TimeInterval
    public private(set) var completedWorkSessions: Int = 0
    public private(set) var lastCompletedBanner: String?

    @ObservationIgnored public var onCollapsedStatusChanged: ((String?, Double?, Bool) -> Void)?

    @ObservationIgnored private var targetEndDate: Date?
    @ObservationIgnored nonisolated(unsafe) private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var isPowerSuspended: Bool = false
    @ObservationIgnored private let haptics: HapticsService
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []

    private static let settingsKey = "MacNoPocket.FocusSettings.v1"

    public init(
        haptics: HapticsService = HapticsService(),
        defaults: UserDefaults = .standard,
        clock: @escaping () -> Date = Date.init
    ) {
        self.haptics = haptics
        self.defaults = defaults
        self.clock = clock
        let loaded: FocusSettings
        if let data = defaults.data(forKey: Self.settingsKey),
           let decoded = try? JSONDecoder().decode(FocusSettings.self, from: data) {
            loaded = decoded
        } else {
            loaded = FocusSettings()
        }
        self.settings = loaded
        self.remainingSeconds = loaded.duration(for: .work)
        installWakeObserver()
    }

    deinit {
        tickTask?.cancel()
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
    }

    public var totalPhaseDuration: TimeInterval {
        max(1, settings.duration(for: phase))
    }

    public var progress: Double {
        guard runState != .idle else { return 0 }
        let elapsed = max(0, totalPhaseDuration - remainingSeconds)
        return min(1, max(0, elapsed / totalPhaseDuration))
    }

    public var formattedRemaining: String {
        Self.formatMMSS(remainingSeconds)
    }

    public static func formatMMSS(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(ceil(seconds)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    /// Deterministic preview helper (zero running timers).
    public func loadPreviewState(phase: FocusPhase, remaining: TimeInterval, completedSessions: Int, isRunning: Bool) {
        tickTask?.cancel()
        tickTask = nil
        self.phase = phase
        self.remainingSeconds = remaining
        self.completedWorkSessions = completedSessions
        self.runState = isRunning ? .running : .idle
        self.targetEndDate = isRunning ? clock().addingTimeInterval(remaining) : nil
        notifyCollapsedStatus()
    }

    public func toggleStartPause() {
        switch runState {
        case .idle, .paused:
            startOrResume()
        case .running:
            pause()
        }
    }

    public func startOrResume() {
        lastCompletedBanner = nil
        if runState == .idle {
            remainingSeconds = settings.duration(for: phase)
        }
        targetEndDate = clock().addingTimeInterval(max(1, remainingSeconds))
        runState = .running
        haptics.trigger(.stateChange)
        startTickLoop()
        notifyCollapsedStatus()
    }

    public func pause() {
        guard runState == .running else { return }
        syncRemainingFromClock()
        targetEndDate = nil
        runState = .paused
        tickTask?.cancel()
        tickTask = nil
        haptics.trigger(.stateChange)
        notifyCollapsedStatus()
    }

    public func reset() {
        tickTask?.cancel()
        tickTask = nil
        targetEndDate = nil
        runState = .idle
        remainingSeconds = settings.duration(for: phase)
        lastCompletedBanner = nil
        haptics.trigger(.stateChange)
        notifyCollapsedStatus()
    }

    public func selectPhase(_ newPhase: FocusPhase) {
        tickTask?.cancel()
        tickTask = nil
        targetEndDate = nil
        phase = newPhase
        runState = .idle
        remainingSeconds = settings.duration(for: newPhase)
        lastCompletedBanner = nil
        notifyCollapsedStatus()
    }

    public func skipToNextPhase() {
        completeCurrentPhase(triggerAlerts: false)
    }

    /// Recomputes remaining time purely from wall clock (`targetEndDate - now`).
    /// Safe after system sleep/wake with zero accumulated timer drift.
    public func syncRemainingFromClock() {
        guard runState == .running, let endDate = targetEndDate else { return }
        let left = endDate.timeIntervalSince(clock())
        if left <= 0 {
            completeCurrentPhase(triggerAlerts: true)
        } else {
            remainingSeconds = left
            notifyCollapsedStatus()
        }
    }

    private func completeCurrentPhase(triggerAlerts: Bool) {
        tickTask?.cancel()
        tickTask = nil
        targetEndDate = nil
        runState = .idle

        let finishedPhase = phase
        if finishedPhase == .work {
            completedWorkSessions += 1
            if completedWorkSessions % settings.sessionsBeforeLongBreak == 0 {
                phase = .longBreak
            } else {
                phase = .shortBreak
            }
        } else {
            phase = .work
        }
        remainingSeconds = settings.duration(for: phase)

        if triggerAlerts {
            lastCompletedBanner = "\(finishedPhase.title)が完了しました → 次は\(phase.title)"
            haptics.trigger(.timerCompleted)
            if settings.soundEnabled {
                NSSound(named: NSSound.Name("Glass"))?.play()
            }
        }

        notifyCollapsedStatus()
    }

    private func startTickLoop() {
        tickTask?.cancel()
        tickTask = nil
        guard !isPowerSuspended, runState == .running else { return }

        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(250), clock: .continuous)
                guard !Task.isCancelled, let self, self.runState == .running, !self.isPowerSuspended else { break }
                self.syncRemainingFromClock()
            }
        }
    }

    private func notifyCollapsedStatus() {
        switch runState {
        case .idle:
            onCollapsedStatusChanged?(nil, nil, false)
        case .running:
            onCollapsedStatusChanged?(formattedRemaining, progress, true)
        case .paused:
            onCollapsedStatusChanged?(formattedRemaining, progress, false)
        }
    }

    private func persistSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.settingsKey)
        }
    }

    private func installWakeObserver() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let suspendNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in suspendNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isPowerSuspended = true
                    self.tickTask?.cancel()
                    self.tickTask = nil
                }
            }
            workspaceObservers.append(token)
        }

        let resumeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in resumeNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isPowerSuspended = false
                    self.syncRemainingFromClock()
                    if self.runState == .running {
                        self.startTickLoop()
                    }
                }
            }
            workspaceObservers.append(token)
        }
    }
}
