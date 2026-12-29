import Foundation
import Observation

/// Resting visual trigger style for external/non-notched displays (where no physical notch exists).
public enum NonNotchedCollapsedStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case minimalHandle
    case hidden

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .minimalHandle:
            return "極小ハンドル（ステータスバー中央）"
        case .hidden:
            return "完全非表示（画面上端中央ホバーで展開）"
        }
    }
}

/// Local-only user preferences for Core appearance, tab visibility/ordering, and interaction behavior.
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
        static let nonNotchedCollapsedStyle = "MacNoPocket.nonNotchedCollapsedStyle"
        static let orderedTabs = "MacNoPocket.orderedTabs.v2"
        static let enabledTabs = "MacNoPocket.enabledTabs.v2"
    }

    private let defaults: UserDefaults
    @ObservationIgnored public var onVisibleTabsChanged: (([PocketTab]) -> Void)?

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

    /// Hover dwell delay strictly inside the physical notch rect before expanding (default: 0.08s).
    public var hoverOpenDelay: Double {
        didSet {
            let clamped = min(0.30, max(0.04, hoverOpenDelay))
            if clamped != hoverOpenDelay {
                hoverOpenDelay = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.hoverOpenDelay)
        }
    }

    /// Exit hysteresis before collapsing (default: 0.25s — within 200–300ms spec).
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

    public var nonNotchedCollapsedStyle: NonNotchedCollapsedStyle {
        didSet {
            defaults.set(nonNotchedCollapsedStyle.rawValue, forKey: Keys.nonNotchedCollapsedStyle)
        }
    }

    public var orderedTabs: [PocketTab] {
        didSet {
            persistTabs()
            onVisibleTabsChanged?(visibleTabs)
        }
    }

    public var enabledTabs: Set<PocketTab> {
        didSet {
            if enabledTabs.isEmpty {
                enabledTabs = [orderedTabs.first ?? .shelf]
                return
            }
            persistTabs()
            onVisibleTabsChanged?(visibleTabs)
        }
    }

    public var visibleTabs: [PocketTab] {
        let filtered = orderedTabs.filter { enabledTabs.contains($0) }
        return filtered.isEmpty ? [orderedTabs.first ?? .shelf] : filtered
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let storedSmoke = defaults.object(forKey: Keys.glassSmokeIntensity) as? Double ?? 0.56
        self.glassSmokeIntensity = DesignTokens.clampedSmokeIntensity(storedSmoke)

        self.preferClearGlassOnTahoe = defaults.object(forKey: Keys.preferClearGlassOnTahoe) as? Bool ?? false

        let storedDelay = defaults.object(forKey: Keys.hoverOpenDelay) as? Double ?? 0.08
        self.hoverOpenDelay = min(0.30, max(0.04, storedDelay))

        let storedHysteresis = defaults.object(forKey: Keys.hoverExitHysteresis) as? Double ?? 0.25
        self.hoverExitHysteresis = min(1.0, max(0.15, storedHysteresis))

        self.isHapticsEnabled = defaults.object(forKey: Keys.isHapticsEnabled) as? Bool ?? true

        let storedDisplay = defaults.string(forKey: Keys.displaySelectionMode)
            .flatMap(DisplaySelectionMode.init(rawValue:)) ?? .builtInPreferred
        self.displaySelectionMode = storedDisplay

        self.hideInFullScreen = defaults.object(forKey: Keys.hideInFullScreen) as? Bool ?? false

        let storedNonNotched = defaults.string(forKey: Keys.nonNotchedCollapsedStyle)
            .flatMap(NonNotchedCollapsedStyle.init(rawValue:)) ?? .minimalHandle
        self.nonNotchedCollapsedStyle = storedNonNotched

        // Load saved tab order (auto-append any newly introduced cases).
        var loadedOrder: [PocketTab] = []
        if let rawOrder = defaults.array(forKey: Keys.orderedTabs) as? [String] {
            for raw in rawOrder {
                if let tab = PocketTab(rawValue: raw), !loadedOrder.contains(tab) {
                    loadedOrder.append(tab)
                }
            }
        }
        for tab in PocketTab.allCases where !loadedOrder.contains(tab) {
            loadedOrder.append(tab)
        }
        self.orderedTabs = loadedOrder

        // Load saved enabled tab set (defaults strictly to the 5 core tabs).
        if let rawEnabled = defaults.array(forKey: Keys.enabledTabs) as? [String] {
            let parsed = Set(rawEnabled.compactMap(PocketTab.init(rawValue:)))
            self.enabledTabs = parsed.isEmpty ? Set(PocketTab.defaultVisibleTabs) : parsed
        } else {
            self.enabledTabs = Set(PocketTab.defaultVisibleTabs)
        }
    }

    public func isTabEnabled(_ tab: PocketTab) -> Bool {
        enabledTabs.contains(tab)
    }

    public func setTab(_ tab: PocketTab, enabled: Bool) {
        if enabled {
            enabledTabs.insert(tab)
        } else if enabledTabs.count > 1 {
            enabledTabs.remove(tab)
        }
    }

    public func ensureTabEnabled(_ tab: PocketTab) {
        if !enabledTabs.contains(tab) {
            enabledTabs.insert(tab)
        }
    }

    public func moveTab(_ tab: PocketTab, direction: Int) {
        guard let index = orderedTabs.firstIndex(of: tab) else { return }
        let target = index + direction
        guard target >= 0, target < orderedTabs.count else { return }
        orderedTabs.swapAt(index, target)
    }

    public func resetTabsToDefault() {
        orderedTabs = PocketTab.allCases
        enabledTabs = Set(PocketTab.defaultVisibleTabs)
    }

    private func persistTabs() {
        defaults.set(orderedTabs.map(\.rawValue), forKey: Keys.orderedTabs)
        defaults.set(orderedTabs.filter { enabledTabs.contains($0) }.map(\.rawValue), forKey: Keys.enabledTabs)
    }
}
