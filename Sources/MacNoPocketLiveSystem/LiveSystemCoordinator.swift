import Foundation
import MacNoPocketCore
import Observation

/// Coordinates all 6 Live & System modules and keeps `PocketShellState.collapsedStatus` synced
/// without launching any permissions, network calls, or idle polling on launch.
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

    public var activeDevSubTab: DevSystemSubTab = .devStatus

    private let shellState: PocketShellState
    private let haptics: HapticsService

    public init(
        shellState: PocketShellState,
        haptics: HapticsService,
        devStatusDirectory: URL? = nil,
        autoStartDevSocket: Bool = true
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

        wireCollapsedStatusCallbacks()
    }

    public func triggerFeedback() {
        haptics.trigger(.stateChange)
    }

    public func setOverlayExpanded(_ expanded: Bool) {
        media.setPanelVisible(expanded, selectedTab: shellState.selectedTab)
        if !expanded && voice.isRecording {
            voice.stopRecording()
        }
        if expanded && shellState.selectedTab == .focus && weather.settings.canFetch {
            Task { await weather.refreshIfNeeded(force: false) }
        }
    }

    public func handleSelectedTabChanged(_ tab: PocketTab) {
        media.setPanelVisible(shellState.isExpanded, selectedTab: tab)
        if shellState.isExpanded && tab == .focus && weather.settings.canFetch {
            Task { await weather.refreshIfNeeded(force: false) }
        }
    }

    public func openTab(_ tab: PocketTab) {
        shellState.selectedTab = tab
    }

    public func shutdown() {
        devStatus.stopListening()
        media.setPanelVisible(false, selectedTab: shellState.selectedTab)
        if voice.isRecording {
            voice.stopRecording()
        }
    }

    private func wireCollapsedStatusCallbacks() {
        focus.onCollapsedStatusChanged = { [weak self] remaining, progress, isRunning in
            guard let self else { return }
            self.shellState.collapsedStatus.focusRemainingText = remaining
            self.shellState.collapsedStatus.focusProgress = progress
            self.shellState.collapsedStatus.isFocusRunning = isRunning
        }

        media.onStatusChanged = { [weak self] isPlaying, shortTitle in
            guard let self else { return }
            self.shellState.collapsedStatus.isMediaPlaying = isPlaying
            self.shellState.collapsedStatus.mediaShortTitle = shortTitle
        }

        devStatus.onActiveChanged = { [weak self] isActive in
            guard let self else { return }
            self.shellState.collapsedStatus.isDevRunning = isActive
        }
    }
}
