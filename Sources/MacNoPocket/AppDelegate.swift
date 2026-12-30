import AppKit
import MacNoPocketCore
import MacNoPocketLiveSystem
import MacNoPocketProductivity
import SwiftUI

/// Bootstraps Core, Productivity, and Live & System services with:
/// - Zero permission prompts, polling, or network calls on launch.
/// - Single permanently mounted fixed-frame NSPanel.
/// - Customizable tab visibility/order (defaults strictly to 5 core tabs).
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
    private var cacheWatchDetailController: CacheWatchDetailWindowController!
    private var statusBarController: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let prefs = CorePreferences()
        let access = AccessibilityMonitor()
        let power = PowerEfficiencyMonitor()
        let geoProvider = NotchGeometryProvider(selectionMode: prefs.displaySelectionMode)
        let hapticService = HapticsService(isEnabled: prefs.isHapticsEnabled)
        let state = PocketShellState(
            geometry: geoProvider.currentGeometry,
            visibleTabs: prefs.visibleTabs
        )
        let prodCoordinator = ProductivityCoordinator(shellState: state, haptics: hapticService)
        let liveCoordinator = LiveSystemCoordinator(shellState: state, haptics: hapticService)
        let cacheDetail = CacheWatchDetailWindowController(cacheWatchStore: liveCoordinator.cacheWatch)

        let slots = PocketModuleSlots(
            contentForTab: { [weak prodCoordinator, weak liveCoordinator, weak state, weak access, weak cacheDetail] tab in
                guard let prodCoordinator, let liveCoordinator, let state, let access else {
                    return AnyView(EmptyView())
                }
                return Self.view(
                    for: tab,
                    productivity: prodCoordinator,
                    liveSystem: liveCoordinator,
                    shellState: state,
                    increaseContrast: access.increaseContrast,
                    reduceMotion: access.reduceMotion,
                    onOpenCacheWatchDetail: { [weak cacheDetail] initialTab in
                        cacheDetail?.showWindow(initialTab: initialTab)
                    }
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
            weatherStore: liveCoordinator.weather,
            cacheWatchStore: liveCoordinator.cacheWatch,
            onOpenCacheWatchDetail: { [weak cacheDetail] initialTab in
                cacheDetail?.showWindow(initialTab: initialTab)
            }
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

        prefs.onVisibleTabsChanged = { [weak state, weak access] updatedTabs in
            guard let state else { return }
            let rm = access?.reduceMotion ?? false
            withAnimation(MotionTokens.tabSwitch(reduceMotion: rm)) {
                state.visibleTabs = updatedTabs
            }
        }

        prodCoordinator.onRequestOpenTab = { [weak prefs, weak overlay] targetTab in
            prefs?.ensureTabEnabled(targetTab)
            overlay?.setSelectedTab(targetTab)
        }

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
            onOpenCacheWatchDetail: { [weak cacheDetail] in
                cacheDetail?.showWindow(initialTab: .trend)
            },
            onScanCacheNow: { [weak liveCoordinator] in
                Task { await liveCoordinator?.cacheWatch.scanNow(force: true) }
            },
            isPinnedProvider: { [weak state] in
                state?.isPinned ?? false
            }
        )

        let syncMenuBar: () -> Void = { [weak liveCoordinator, weak statusBar] in
            guard let cw = liveCoordinator?.cacheWatch, let statusBar else { return }
            statusBar.updateStorageDisplay(
                mode: cw.settings.menuBarDisplayMode,
                freeCompact: cw.volume.formattedFreeCompact,
                freeSummary: cw.volume.formattedFreeSummary,
                safeCleanableBytes: cw.safeCleanableBytes,
                hasVolumeData: cw.volume.totalBytes > 0,
                isBelowThreshold: cw.isBelowFreeSpaceThreshold,
                isCritical: cw.isCriticallyLowFreeSpace
            )
        }

        liveCoordinator.cacheWatch.onMenuBarDisplayChanged = syncMenuBar
        liveCoordinator.cacheWatch.onNotificationTapped = { [weak prefs, weak overlay, weak cacheDetail] in
            if prefs?.isTabEnabled(.cacheWatch) == true {
                overlay?.setSelectedTab(.cacheWatch)
                overlay?.expand(reason: .menu)
            } else {
                cacheDetail?.showWindow(initialTab: .trend)
            }
        }
        syncMenuBar()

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
        self.cacheWatchDetailController = cacheDetail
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

    private static func view(
        for tab: PocketTab,
        productivity: ProductivityCoordinator,
        liveSystem: LiveSystemCoordinator,
        shellState: PocketShellState,
        increaseContrast: Bool,
        reduceMotion: Bool,
        onOpenCacheWatchDetail: @escaping (CacheWatchDetailTab) -> Void
    ) -> AnyView {
        switch tab {
        case .shelf:
            return AnyView(
                ShelfCardView(
                    store: productivity.shelf,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onSendToOCR: { productivity.sendToOCR(url: $0) },
                    onSendToImageConverter: { productivity.sendToImageConverter(url: $0) },
                    onSendToPDFMerger: { productivity.sendToPDFMerger(url: $0) },
                    onDropFeedback: { productivity.triggerDropFeedback() }
                )
            )
        case .media:
            return AnyView(
                MediaModuleView(
                    store: liveSystem.media,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    reduceMotion: reduceMotion,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .pdfMerger:
            return AnyView(
                PDFMergerModuleView(
                    store: productivity.pdfMerger,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onFeedback: { productivity.triggerFeedback() }
                )
            )
        case .imageConverter:
            return AnyView(
                ImageConverterModuleView(
                    store: productivity.imageConverter,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onFeedback: { productivity.triggerFeedback() }
                )
            )
        case .clipboard:
            return AnyView(
                ClipboardModuleView(
                    store: productivity.clipboard,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onForcePreviewHaptic: { productivity.triggerForcePreviewHaptic() },
                    onFeedback: { productivity.triggerFeedback() }
                )
            )
        case .snippets:
            return AnyView(
                SnippetModuleView(
                    store: productivity.snippets,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onFeedback: { productivity.triggerFeedback() }
                )
            )
        case .ocr:
            return AnyView(
                OCRModuleView(
                    store: productivity.ocr,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onSaveAsSnippet: { productivity.saveOCRResultAsSnippet(text: $0) },
                    onFeedback: { productivity.triggerFeedback() }
                )
            )
        case .focus:
            return AnyView(
                FocusModuleView(
                    store: liveSystem.focus,
                    increaseContrast: increaseContrast,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .calendar:
            return AnyView(
                CalendarModuleView(
                    store: liveSystem.calendar,
                    increaseContrast: increaseContrast,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .devStatus:
            return AnyView(
                DevStatusModuleView(
                    store: liveSystem.devStatus,
                    increaseContrast: increaseContrast,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .system:
            return AnyView(
                SystemStatusModuleView(
                    store: liveSystem.systemStatus,
                    increaseContrast: increaseContrast,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .voice:
            return AnyView(
                VoiceModuleView(
                    store: liveSystem.voice,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .weather:
            return AnyView(
                WeatherModuleView(
                    store: liveSystem.weather,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        case .cacheWatch:
            return AnyView(
                CacheWatchModuleView(
                    store: liveSystem.cacheWatch,
                    shellState: shellState,
                    increaseContrast: increaseContrast,
                    onOpenDetail: { onOpenCacheWatchDetail(.trend) },
                    onOpenFDA: { onOpenCacheWatchDetail(.permissions) },
                    onFeedback: { liveSystem.triggerFeedback() }
                )
            )
        }
    }
}
