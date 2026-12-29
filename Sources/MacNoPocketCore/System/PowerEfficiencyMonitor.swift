import AppKit
import Foundation
import Observation

/// Tracks macOS Low Power Mode, display sleep, system sleep, and fast-user-switch/lock states
/// so all background work can immediately suspend or coalesce timers with zero UI impact.
@Observable
@MainActor
public final class PowerEfficiencyMonitor {
    public private(set) var isLowPowerModeEnabled: Bool
    public private(set) var isScreenAsleep: Bool = false
    public private(set) var isSessionInactive: Bool = false

    @ObservationIgnored public var onPowerStateChanged: (() -> Void)?

    @ObservationIgnored nonisolated(unsafe) private var powerStateObserver: NSObjectProtocol?
    @ObservationIgnored nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []

    public init() {
        self.isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        installObservers()
    }

    deinit {
        if let powerStateObserver {
            NotificationCenter.default.removeObserver(powerStateObserver)
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
    }

    /// True whenever display is asleep or user session is locked/switched away.
    public var isPowerSuspended: Bool {
        isScreenAsleep || isSessionInactive
    }

    /// Computes a battery-friendly poll interval & kernel timer-coalescing tolerance.
    nonisolated public static func coalescedSleepParameters(
        normalSeconds: Double,
        lowPowerSeconds: Double,
        normalToleranceRatio: Double = 0.25,
        isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    ) -> (duration: Duration, tolerance: Duration) {
        let seconds = isLowPowerMode ? lowPowerSeconds : normalSeconds
        let toleranceSeconds = max(0.2, seconds * normalToleranceRatio)
        return (
            .milliseconds(Int((seconds * 1000).rounded())),
            .milliseconds(Int((toleranceSeconds * 1000).rounded()))
        )
    }

    private func installObservers() {
        powerStateObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
                self.onPowerStateChanged?()
            }
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let sleepNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification
        ]
        for name in sleepNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isScreenAsleep = true
                    self.onPowerStateChanged?()
                }
            }
            workspaceObservers.append(token)
        }

        let wakeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification
        ]
        for name in wakeNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isScreenAsleep = false
                    self.onPowerStateChanged?()
                }
            }
            workspaceObservers.append(token)
        }

        let resignToken = wsCenter.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSessionInactive = true
                self.onPowerStateChanged?()
            }
        }
        workspaceObservers.append(resignToken)

        let activeToken = wsCenter.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSessionInactive = false
                self.onPowerStateChanged?()
            }
        }
        workspaceObservers.append(activeToken)
    }
}
