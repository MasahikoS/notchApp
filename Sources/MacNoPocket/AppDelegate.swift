import AppKit
import MacNoPocketCore
import MacNoPocketProductivity
import SwiftUI

/// Bootstraps Core and Productivity services without requesting permissions,
/// polling the clipboard, or making any network calls on launch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var preferences: CorePreferences!
    private var accessibility: AccessibilityMonitor!
    private var geometryProvider: NotchGeometryProvider!
    private var haptics: HapticsService!
    private var shellState: PocketShellState!
    private var productivity: ProductivityCoordinator!
    private var overlayController: OverlayPanelController!
    private var settingsController: SettingsWindowController!
    private var statusBarController: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let prefs = CorePreferences()
        let access = AccessibilityMonitor()
        let geoProvider = NotchGeometryProvider(selectionMode: prefs.displaySelectionMode)
        let hapticService = HapticsService(isEnabled: prefs.isHapticsEnabled)
        let state = PocketShellState(geometry: geoProvider.currentGeometry)
        let coordinator = ProductivityCoordinator(shellState: state, haptics: hapticService)

        let slots = PocketModuleSlots(
            pocketShelfCard: { [weak coordinator, weak state, weak access] in
                guard let coordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    ShelfCardView(
                        store: coordinator.shelf,
                        shellState: state,
                        increaseContrast: access.increaseContrast,
                        onSendToOCR: { coordinator.sendToOCR(url: $0) },
                        onSendToImageConverter: { coordinator.sendToImageConverter(url: $0) },
                        onSendToPDFMerger: { coordinator.sendToPDFMerger(url: $0) },
                        onDropFeedback: { coordinator.triggerDropFeedback() }
                    )
                )
            },
            toolsTab: { [weak coordinator, weak state, weak access] in
                guard let coordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return AnyView(
                    ToolsTabView(
                        coordinator: coordinator,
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
            clipboardStore: coordinator.clipboard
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
        overlay.onFilesDropped = { [weak coordinator] urls in
            coordinator?.handleDroppedFiles(urls)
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
        self.geometryProvider = geoProvider
        self.haptics = hapticService
        self.shellState = state
        self.productivity = coordinator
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
