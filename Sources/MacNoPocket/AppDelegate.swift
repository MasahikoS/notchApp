import AppKit
import MacNoPocketCore
import MacNoPocketLiveSystem
import MacNoPocketProductivity
import SwiftUI

/// Bootstraps Core, Productivity, and Live & System services without requesting permissions,
/// polling the clipboard/media, or making any network calls on launch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var preferences: CorePreferences!
    private var accessibility: AccessibilityMonitor!
    private var powerMonitor: PowerEfficiencyMonitor!
    private var geometryProvider: NotchGeometryProvider!
    private var haptics: HapticsService!
    private var shellState: PocketShellState!
    private var productivity: ProductivityCoordinator!
    private var liveSystem: LiveSystemCoordinator!
    private var overlayController: OverlayPanelController!
    private var settingsController: SettingsWindowController!
    private var statusBarController: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let prefs = CorePreferences()
        let access = AccessibilityMonitor()
        let power = PowerEfficiencyMonitor()
        let geoProvider = NotchGeometryProvider(selectionMode: prefs.displaySelectionMode)
        let hapticService = HapticsService(isEnabled: prefs.isHapticsEnabled)
        let state = PocketShellState(geometry: geoProvider.currentGeometry)
        let prodCoordinator = ProductivityCoordinator(shellState: state, haptics: hapticService)
        let liveCoordinator = LiveSystemCoordinator(shellState: state, haptics: hapticService)

        let slots = PocketModuleSlots(
            pocketShelfCard: { [weak prodCoordinator, weak state, weak access] in
                guard let prodCoordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    ShelfCardView(
                        store: prodCoordinator.shelf,
                        shellState: state,
                        increaseContrast: access.increaseContrast,
                        onSendToOCR: { prodCoordinator.sendToOCR(url: $0) },
                        onSendToImageConverter: { prodCoordinator.sendToImageConverter(url: $0) },
                        onSendToPDFMerger: { prodCoordinator.sendToPDFMerger(url: $0) },
                        onDropFeedback: { prodCoordinator.triggerDropFeedback() }
                    )
                )
            },
            pocketMediaCard: { [weak liveCoordinator, weak access] in
                guard let liveCoordinator, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    PocketMediaCardView(
                        store: liveCoordinator.media,
                        increaseContrast: access.increaseContrast,
                        reduceMotion: access.reduceMotion,
                        onOpenMediaTab: { liveCoordinator.openTab(.media) },
                        onFeedback: { liveCoordinator.triggerFeedback() }
                    )
                )
            },
            pocketFocusDevCard: { [weak liveCoordinator, weak access] in
                guard let liveCoordinator, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    PocketFocusDevCardView(
                        focusStore: liveCoordinator.focus,
                        devStore: liveCoordinator.devStatus,
                        increaseContrast: access.increaseContrast,
                        onOpenFocusTab: { liveCoordinator.openTab(.focus) },
                        onOpenDevTab: { liveCoordinator.openTab(.dev) },
                        onFeedback: { liveCoordinator.triggerFeedback() }
                    )
                )
            },
            toolsTab: { [weak prodCoordinator, weak state, weak access] in
                guard let prodCoordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    ToolsTabView(
                        coordinator: prodCoordinator,
                        shellState: state,
                        increaseContrast: access.increaseContrast
                    )
                )
            },
            mediaTab: { [weak liveCoordinator, weak state, weak access] in
                guard let liveCoordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    MediaModuleView(
                        store: liveCoordinator.media,
                        shellState: state,
                        increaseContrast: access.increaseContrast,
                        reduceMotion: access.reduceMotion,
                        onFeedback: { liveCoordinator.triggerFeedback() }
                    )
                )
            },
            focusTab: { [weak liveCoordinator, weak access] in
                guard let liveCoordinator, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    FocusTabView(
                        focusStore: liveCoordinator.focus,
                        calendarStore: liveCoordinator.calendar,
                        weatherStore: liveCoordinator.weather,
                        increaseContrast: access.increaseContrast,
                        onFeedback: { liveCoordinator.triggerFeedback() }
                    )
                )
            },
            devTab: { [weak liveCoordinator, weak state, weak access] in
                guard let liveCoordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    DevSystemTabView(
                        coordinator: liveCoordinator,
                        shellState: state,
                        increaseContrast: access.increaseContrast
                    )
                )
            }
        )

        let settings = SettingsWindowController(
            preferences: prefs,
            shellState: state,
            geometryProvider: geoProvider,
            haptics: hapticService,
            accessibility: access,
            powerMonitor: power,
            clipboardStore: prodCoordinator.clipboard,
            focusStore: liveCoordinator.focus,
            calendarStore: liveCoordinator.calendar,
            devStatusStore: liveCoordinator.devStatus,
            weatherStore: liveCoordinator.weather
        )

        let overlay = OverlayPanelController(
            shellState: state,
            preferences: prefs,
            geometryProvider: geoProvider,
            haptics: hapticService,
            accessibility: access,
            slots: slots,
            onOpenSettings: { [weak settings] in
                settings?.showWindow()
            }
        )
        overlay.onFilesDropped = { [weak prodCoordinator] urls in
            prodCoordinator?.handleDroppedFiles(urls)
        }
        overlay.onExpandedChanged = { [weak liveCoordinator] expanded in
            liveCoordinator?.setOverlayExpanded(expanded)
        }
        overlay.onSelectedTabChanged = { [weak liveCoordinator] tab in
            liveCoordinator?.handleSelectedTabChanged(tab)
        }

        let statusBar = StatusBarController(
            onToggleExpand: { [weak overlay] in
                overlay?.toggleExpanded()
            },
            onTogglePin: { [weak overlay] in
                overlay?.togglePinned()
            },
            onOpenSettings: { [weak settings] in
                settings?.showWindow()
            },
            isPinnedProvider: { [weak state] in
                state?.isPinned ?? false
            }
        )

        self.preferences = prefs
        self.accessibility = access
        self.powerMonitor = power
        self.geometryProvider = geoProvider
        self.haptics = hapticService
        self.shellState = state
        self.productivity = prodCoordinator
        self.liveSystem = liveCoordinator
        self.overlayController = overlay
        self.settingsController = settings
        self.statusBarController = statusBar

        overlay.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        liveSystem?.shutdown()
        overlayController?.collapse(reason: .sleep, force: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
