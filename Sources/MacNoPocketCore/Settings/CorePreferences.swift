import Foundation
import Observation

/// Local-only user preferences for Core appearance and interaction behavior.
@Observable
@MainActor
public final class CorePreferences {
    private enum Keys {
        static let glassSmokeIntensity = "MacNoPocket.glassSmokeIntensity"
        static let preferClearGlassOnTahoe = "MacNoPocket.preferClearGlassOnTahoe"
        static let hoverOpenDelay = "MacNoPocket.hoverOpenDelay"
        static let hoverExitHysteresis = "MacNoPocket.hoverExitHysteresis"
        static let isHapticsEnabled = "MacNoPocket.isHapticsEnabled"
        static let displaySelectionMode = "MacNoPocket.displaySelectionMode"
        static let hideInFullScreen = "MacNoPocket.hideInFullScreen"
    }

    private let defaults: UserDefaults

    public var glassSmokeIntensity: Double {
        didSet {
            let clamped = DesignTokens.clampedSmokeIntensity(glassSmokeIntensity)
            if clamped != glassSmokeIntensity {
                glassSmokeIntensity = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.glassSmokeIntensity)
        }
    }

    public var preferClearGlassOnTahoe: Bool {
        didSet {
            defaults.set(preferClearGlassOnTahoe, forKey: Keys.preferClearGlassOnTahoe)
        }
    }

    /// Hover enter delay before expanding (Spec §4 default: 0.1–0.15s).
    public var hoverOpenDelay: Double {
        didSet {
            let clamped = min(0.50, max(0.05, hoverOpenDelay))
            if clamped != hoverOpenDelay {
                hoverOpenDelay = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.hoverOpenDelay)
        }
    }

    /// Exit hysteresis before collapsing (Spec §4 default: ~300ms).
    public var hoverExitHysteresis: Double {
        didSet {
            let clamped = min(1.0, max(0.15, hoverExitHysteresis))
            if clamped != hoverExitHysteresis {
                hoverExitHysteresis = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.hoverExitHysteresis)
        }
    }

    public var isHapticsEnabled: Bool {
        didSet {
            defaults.set(isHapticsEnabled, forKey: Keys.isHapticsEnabled)
        }
    }

    public var displaySelectionMode: DisplaySelectionMode {
        didSet {
            defaults.set(displaySelectionMode.rawValue, forKey: Keys.displaySelectionMode)
        }
    }

    public var hideInFullScreen: Bool {
        didSet {
            defaults.set(hideInFullScreen, forKey: Keys.hideInFullScreen)
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedSmoke = defaults.object(forKey: Keys.glassSmokeIntensity) as? Double ?? 0.34
        self.glassSmokeIntensity = DesignTokens.clampedSmokeIntensity(storedSmoke)

        self.preferClearGlassOnTahoe = defaults.object(forKey: Keys.preferClearGlassOnTahoe) as? Bool ?? false

        let storedDelay = defaults.object(forKey: Keys.hoverOpenDelay) as? Double ?? 0.12
        self.hoverOpenDelay = min(0.50, max(0.05, storedDelay))

        let storedHysteresis = defaults.object(forKey: Keys.hoverExitHysteresis) as? Double ?? 0.30
        self.hoverExitHysteresis = min(1.0, max(0.15, storedHysteresis))

        self.isHapticsEnabled = defaults.object(forKey: Keys.isHapticsEnabled) as? Bool ?? true

        let storedDisplay = defaults.string(forKey: Keys.displaySelectionMode)
            .flatMap(DisplaySelectionMode.init(rawValue:)) ?? .builtInPreferred
        self.displaySelectionMode = storedDisplay

        self.hideInFullScreen = defaults.object(forKey: Keys.hideInFullScreen) as? Bool ?? false
    }
}
