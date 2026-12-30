import Foundation
import MacNoPocketCore
import Observation

/// Coordinates all Live & System modules with strict power discipline:
/// - Zero network calls, zero permission prompts, zero polling on launch.
/// - Media polling & live timers run ONLY while expanded on `.media`.
/// - On-demand refreshes fire ONLY for the currently active tab.
@Observable
@MainActor
public final class LiveSystemCoordinator {
    public let media: MediaStore
    public let focus: FocusStore
    public let calendar: CalendarStore
    public let devStatus: DevStatusStore
    public let systemStatus: SystemStatusStore
    public let voice: VoiceStore
    public let weather: WeatherStore
    public let cacheWatch: CacheWatchStore

    private let shellState: PocketShellState
    private let haptics: HapticsService

    public init(
        shellState: PocketShellState,
        haptics: HapticsService,
        devStatusDirectory: URL? = nil,
        autoStartDevSocket: Bool = true,
        autoStartCacheWatch: Bool = true
    ) {
        self.shellState = shellState
        self.haptics = haptics
        self.media = MediaStore()
        self.focus = FocusStore(haptics: haptics)
        self.calendar = CalendarStore()
        self.devStatus = DevStatusStore(baseDirectory: devStatusDirectory, autoStartServer: autoStartDevSocket)
        self.systemStatus = SystemStatusStore()
        self.voice = VoiceStore()
        self.weather = WeatherStore()
        self.cacheWatch = CacheWatchStore(autoScanOnInit: autoStartCacheWatch)
    }

    public func triggerFeedback() {
        haptics.trigger(.stateChange)
    }

    public func setOverlayExpanded(_ expanded: Bool) {
        media.setPanelVisible(expanded, selectedTab: shellState.selectedTab)
        if !expanded && voice.isRecording {
            voice.stopRecording()
        }
        if expanded {
            refreshActiveTabOnDemand(shellState.selectedTab)
        }
    }

    public func handleSelectedTabChanged(_ tab: PocketTab) {
        media.setPanelVisible(shellState.isExpanded, selectedTab: tab)
        if shellState.isExpanded {
            refreshActiveTabOnDemand(tab)
        }
    }

    public func openTab(_ tab: PocketTab) {
        shellState.selectedTab = tab
    }

    public func shutdown() {
        devStatus.stopListening()
        cacheWatch.stopTimers()
        media.setPanelVisible(false, selectedTab: shellState.selectedTab)
        if voice.isRecording {
            voice.stopRecording()
        }
    }

    private func refreshActiveTabOnDemand(_ tab: PocketTab) {
        switch tab {
        case .calendar:
            calendar.refreshAuthorizationStatusOnly()
            if calendar.authState == .authorized {
                calendar.fetchUpcomingEvents()
            }
        case .system:
            systemStatus.refresh()
        case .devStatus:
            devStatus.reloadJSONFileIfPresent()
        case .weather:
            if weather.settings.canFetch {
                Task { await weather.refreshIfNeeded(force: false) }
            }
        case .cacheWatch:
            cacheWatch.refreshVolumeOnly()
            if cacheWatch.lastScanDate == nil && !cacheWatch.isScanning {
                Task { await cacheWatch.scanNow(force: false) }
            }
        default:
            break
        }
    }
}
