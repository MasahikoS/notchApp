import AppKit
import MacNoPocketCore

/// Bootstraps Core services without requesting any permissions or making any network calls on launch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var preferences: CorePreferences!
    private var accessibility: AccessibilityMonitor!
    private var geometryProvider: NotchGeometryProvider!
    private var haptics: HapticsService!
    private var shellState: PocketShellState!
    private var overlayController: OverlayPanelController!
    private var settingsController: SettingsWindowController!
    private var statusBarController: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let prefs = CorePreferences()
        let access = AccessibilityMonitor()
        let geoProvider = NotchGeometryProvider(selectionMode: prefs.displaySelectionMode)
        let hapticService = HapticsService(isEnabled: prefs.isHapticsEnabled)
        let state = PocketShellState(geometry: geoProvider.currentGeometry)

        let settings = SettingsWindowController(
            preferences: prefs,
            shellState: state,
            geometryProvider: geoProvider,
            haptics: hapticService,
            accessibility: access
        )

        let overlay = OverlayPanelController(
            shellState: state,
            preferences: prefs,
            geometryProvider: geoProvider,
            haptics: hapticService,
            accessibility: access,
            onOpenSettings: { [weak settings] in
                settings?.showWindow()
            }
        )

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
        self.geometryProvider = geoProvider
        self.haptics = hapticService
        self.shellState = state
        self.overlayController = overlay
        self.settingsController = settings
        self.statusBarController = statusBar

        overlay.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlayController?.collapse(reason: .sleep, force: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
