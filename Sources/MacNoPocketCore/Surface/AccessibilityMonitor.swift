import AppKit
import Foundation
import Observation

/// Tracks macOS accessibility display options via NSWorkspace.shared.notificationCenter.
@Observable
@MainActor
public final class AccessibilityMonitor {
    public private(set) var reduceTransparency: Bool
    public private(set) var increaseContrast: Bool
    public private(set) var reduceMotion: Bool

    @ObservationIgnored nonisolated(unsafe) private var observer: NSObjectProtocol?

    public init() {
        self.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        self.increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        self.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        // Must observe on NSWorkspace.shared.notificationCenter (not NotificationCenter.default).
        self.observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    public func refresh() {
        reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}
