import AppKit
import Foundation

/// Subtle Force Touch feedback events mapped to AppKit feedback patterns (Spec §1.4).
public enum HapticEvent: Sendable {
    case hoverEnter
    case dropSuccess
    case stateChange
    case forcePreview
    case timerCompleted

    public var feedbackPattern: NSHapticFeedbackManager.FeedbackPattern {
        switch self {
        case .hoverEnter:
            return .generic
        case .dropSuccess:
            return .alignment
        case .stateChange, .forcePreview:
            return .levelChange
        case .timerCompleted:
            return .alignment
        }
    }
}

/// Abstraction over AppKit haptic delivery to enable deterministic cooldown checks.
@MainActor
public protocol HapticPerformer: AnyObject {
    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern)
}

@MainActor
public final class SystemHapticPerformer: HapticPerformer {
    public init() {}

    public func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .default)
    }
}

/// Debounced Force Touch haptic service enforcing 200–300ms cooldown and user toggle.
@MainActor
public final class HapticsService {
    public var isEnabled: Bool
    public var cooldownInterval: TimeInterval

    private let performer: HapticPerformer
    private let clock: () -> TimeInterval
    private var lastTriggerTimestamp: TimeInterval?

    public init(
        isEnabled: Bool = true,
        cooldownInterval: TimeInterval = 0.25,
        performer: HapticPerformer? = nil,
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.isEnabled = isEnabled
        self.cooldownInterval = max(0.20, cooldownInterval)
        self.performer = performer ?? SystemHapticPerformer()
        self.clock = clock
    }

    /// Triggers a subtle haptic pulse if enabled and outside the cooldown window.
    /// Returns `true` when feedback was actually dispatched.
    @discardableResult
    public func trigger(_ event: HapticEvent) -> Bool {
        guard isEnabled else { return false }

        let now = clock()
        if let last = lastTriggerTimestamp, (now - last) < cooldownInterval {
            return false
        }

        lastTriggerTimestamp = now
        performer.perform(event.feedbackPattern)
        return true
    }
}
