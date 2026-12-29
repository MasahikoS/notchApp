import AppKit
import Foundation
import MacNoPocketCore

@MainActor
private final class RecordingHapticPerformer: HapticPerformer {
    var recorded: [NSHapticFeedbackManager.FeedbackPattern] = []

    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        recorded.append(pattern)
    }
}

@MainActor
private func runChecks() {
    var failures: [String] = []

    func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            failures.append(message)
            print("FAIL: \(message)")
        } else {
            print("PASS: \(message)")
        }
    }

    print("=== MacNoPocketCoreCheck ===")

    // 1. Primary notched built-in display (global coordinates, origin x=0)
    let primaryNotched = ScreenSnapshot(
        displayID: 1,
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
        safeAreaTop: 32,
        auxiliaryTopLeftArea: CGRect(x: 0, y: 944, width: 656, height: 38),
        auxiliaryTopRightArea: CGRect(x: 856, y: 944, width: 656, height: 38),
        backingScaleFactor: 2.0,
        isBuiltIn: true,
        localizedName: "Built-in Liquid Retina XDR"
    )
    let primaryGeo = NotchGeometryProvider.computeGeometry(from: primaryNotched)
    expect(primaryGeo.isNotched, "Primary display with auxiliaryTop areas detected as notched")
    expect(primaryGeo.notchWidth == 200, "Primary notch width == 200 (got \(primaryGeo.notchWidth))")
    expect(primaryGeo.notchHeight == 38, "Primary notch height == 38 (got \(primaryGeo.notchHeight))")
    let primaryCollapsed = primaryGeo.collapsedPanelFrame()
    expect(primaryCollapsed.maxY == 982, "Primary collapsed bar anchored flush at top bezel")
    expect(primaryCollapsed.minY >= 982 - primaryGeo.menuBarHeight, "Primary collapsed bar never protrudes below OS status bar (minY=\(primaryCollapsed.minY), barBottom=\(982 - primaryGeo.menuBarHeight))")

    // 1b. 32pt notched display (e.g. More Space scaling) must also stay strictly <= 32pt
    let compactNotched = ScreenSnapshot(
        displayID: 11,
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
        safeAreaTop: 32,
        auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 656, height: 32),
        auxiliaryTopRightArea: CGRect(x: 856, y: 950, width: 656, height: 32),
        backingScaleFactor: 2.0,
        isBuiltIn: true,
        localizedName: "MacBook Pro 32pt Bar"
    )
    let compactNotchedGeo = NotchGeometryProvider.computeGeometry(from: compactNotched)
    let compactCollapsed = compactNotchedGeo.collapsedPanelFrame()
    expect(compactCollapsed.height == 32 && compactCollapsed.minY >= 950, "32pt notched collapsed bar fits flush within 32pt status bar (got height=\(compactCollapsed.height), minY=\(compactCollapsed.minY))")

    // 2. Secondary notched display with NEGATIVE global X coordinate
    let secondaryNotched = ScreenSnapshot(
        displayID: 2,
        frame: CGRect(x: -1512, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: -1512, y: 0, width: 1512, height: 944),
        safeAreaTop: 32,
        auxiliaryTopLeftArea: CGRect(x: -1512, y: 944, width: 656, height: 38),
        auxiliaryTopRightArea: CGRect(x: -656, y: 944, width: 656, height: 38),
        backingScaleFactor: 2.0,
        isBuiltIn: true,
        localizedName: "Built-in Negative X"
    )
    let secondaryGeo = NotchGeometryProvider.computeGeometry(from: secondaryNotched)
    if case .notched(let rect) = secondaryGeo.presentationMode {
        expect(rect.minX == -856, "Negative-X notch global minX == -856 (got \(rect.minX))")
        expect(rect.width == 200, "Negative-X notch width == 200 (got \(rect.width))")
    } else {
        expect(false, "Negative-X notched display must resolve as .notched")
    }

    // 3. Non-notched external display -> Collapsed pill strictly inside 24pt OS menu bar (zero downward protrusion)
    let externalFlat = ScreenSnapshot(
        displayID: 3,
        frame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
        visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1416),
        safeAreaTop: 0,
        auxiliaryTopLeftArea: nil,
        auxiliaryTopRightArea: nil,
        backingScaleFactor: 2.0,
        isBuiltIn: false,
        localizedName: "External 27"
    )
    let flatGeo = NotchGeometryProvider.computeGeometry(from: externalFlat)
    expect(!flatGeo.isNotched, "External display without auxiliary areas detected as non-notched")
    let pillFrame = flatGeo.collapsedPanelFrame()
    expect(pillFrame.maxY <= 1440 && pillFrame.minY >= 1416, "Non-notched collapsed pill stays strictly within 24pt OS status bar (minY=\(pillFrame.minY), maxY=\(pillFrame.maxY))")
    expect(pillFrame.midX == 1280, "Floating pill centered horizontally on screen")

    // 4. HapticsService cooldown & disable toggle
    var fakeTime: TimeInterval = 10.0
    let performer = RecordingHapticPerformer()
    let haptics = HapticsService(
        isEnabled: true,
        cooldownInterval: 0.25,
        performer: performer,
        clock: { fakeTime }
    )
    expect(haptics.trigger(.hoverEnter), "First haptic trigger dispatches")
    fakeTime += 0.10
    expect(!haptics.trigger(.dropSuccess), "Second haptic within 250ms cooldown is suppressed")
    fakeTime += 0.16
    expect(haptics.trigger(.dropSuccess), "Haptic after 260ms dispatches again")
    haptics.isEnabled = false
    fakeTime += 1.0
    expect(!haptics.trigger(.stateChange), "Disabled haptics service suppresses all events")
    expect(performer.recorded == [.generic, .alignment], "Recorded exact expected haptic patterns")

    // 5. Auto-collapse guard (Spec §1.4)
    let state = PocketShellState(geometry: primaryGeo)
    expect(!state.shouldPreventAutoCollapse, "Default shell allows auto-collapse")
    state.isPinned = true
    expect(state.shouldPreventAutoCollapse, "Pinned state prevents auto-collapse")
    state.isPinned = false
    state.isTextInputActive = true
    expect(state.shouldPreventAutoCollapse, "Active text input prevents auto-collapse")
    state.isTextInputActive = false
    state.isPopoverOrMenuPresented = true
    expect(state.shouldPreventAutoCollapse, "Presented popover/menu prevents auto-collapse")
    state.isPopoverOrMenuPresented = false
    state.isDraggingOverPanel = true
    expect(state.shouldPreventAutoCollapse, "Active drag prevents auto-collapse")

    // 6. Concentric corner math
    expect(DesignTokens.concentricRadius(outer: 22, inset: 10) == 12, "Concentric radius 22 - 10 == 12")
    expect(DesignTokens.concentricRadius(outer: 16, inset: 10) == 10, "Concentric radius clamps to minimum 10")

    // 6b. Unified fixed panel size & top-center anchor across ALL 13 tabs
    let expectedFixedFrame = primaryGeo.fixedPanelFrame()
    var allSizesIdentical = true
    var allTopAnchored = true
    for tab in PocketTab.allCases {
        let f = primaryGeo.expandedPanelFrame(for: tab)
        if f != expectedFixedFrame { allSizesIdentical = false }
        if f.maxY != primaryGeo.screenFrame.maxY { allTopAnchored = false }
    }
    expect(allSizesIdentical, "All 13 tabs share the exact same unified fixed panel frame")
    expect(allTopAnchored, "All expanded panels remain anchored flush to top bezel")
    expect(primaryGeo.topSafeInset() > primaryGeo.notchHeight, "Top Safe Inset strictly clears physical notch height")
    expect(primaryCollapsed.width == primaryGeo.notchWidth, "Notched collapsed trigger strictly matches physical notch width (zero protruding wings)")

    // 6c. CorePreferences default 5 tabs, persistence, disable guard, reorder & reset
    let prefSuite = "MacNoPocketCoreCheck.Prefs.\(UUID().uuidString)"
    let testDefaults = UserDefaults(suiteName: prefSuite) ?? .standard
    let testPrefs = CorePreferences(defaults: testDefaults)
    let expectedDefaults: [PocketTab] = [.shelf, .media, .pdfMerger, .imageConverter, .clipboard]
    expect(testPrefs.visibleTabs == expectedDefaults, "Default visibleTabs strictly equals the 5 core tabs (got \(testPrefs.visibleTabs.map(\.rawValue)))")
    testPrefs.setTab(.snippets, enabled: true)
    expect(testPrefs.isTabEnabled(.snippets) && testPrefs.visibleTabs.count == 6, "Enabling Snippets adds it to visibleTabs")
    testPrefs.moveTab(.snippets, direction: -1)
    let reloadedPrefs = CorePreferences(defaults: testDefaults)
    expect(reloadedPrefs.isTabEnabled(.snippets) && reloadedPrefs.orderedTabs == testPrefs.orderedTabs, "Tab visibility & order persist across reload")
    for tab in PocketTab.allCases {
        reloadedPrefs.setTab(tab, enabled: false)
    }
    expect(reloadedPrefs.enabledTabs.count == 1, "At least one tab always remains enabled")
    reloadedPrefs.resetTabsToDefault()
    expect(reloadedPrefs.visibleTabs == expectedDefaults, "resetTabsToDefault restores exact 5 core tabs")
    testDefaults.removePersistentDomain(forName: prefSuite)

    // 6d. PocketShellState navigates strictly within visibleTabs
    state.visibleTabs = [.shelf, .media, .clipboard]
    state.selectedTab = .shelf
    state.selectNextTab()
    expect(state.selectedTab == .media, "selectNextTab moves within visibleTabs")
    state.selectTab(shortcutDigit: 3)
    expect(state.selectedTab == .clipboard, "⌘3 maps to 3rd visible tab")
    state.selectPreviousTab()
    expect(state.selectedTab == .media, "selectPreviousTab moves back within visibleTabs")
    state.visibleTabs = [.shelf, .pdfMerger]
    expect(state.selectedTab == .shelf, "Removing selected tab from visibleTabs falls back safely to first visible tab")

    // 7. Non-solid-black tint guard
    let smoke = DesignTokens.glassSmokeNSColor(smokeIntensity: 0.56, increaseContrast: false)
    expect(smoke.alphaComponent > 0.25 && smoke.alphaComponent < 0.78, "Smoke tint stays translucent (alpha=\(smoke.alphaComponent))")

    // 8. OverlaySilhouetteShape non-empty CGPath
    let expandedShape = OverlaySilhouetteShape(
        isNotched: true,
        isExpanded: true,
        notchWidth: 200,
        notchHeight: 38,
        shoulderRadius: DesignTokens.expandedNotchShoulderRadius,
        bottomCornerRadius: DesignTokens.expandedOuterRadius
    )
    let expandedPath = expandedShape.appKitCGPath(in: CGRect(x: 0, y: 0, width: 588, height: 292), isFlipped: false)
    expect(expandedPath.contains(CGPoint(x: 294, y: 146)), "Expanded notched silhouette contains panel interior")
    expect(!expandedPath.contains(CGPoint(x: 2, y: 2)), "Expanded notched silhouette excludes bottom-left corner exterior for click-through")
    expect(!expandedPath.contains(CGPoint(x: 2, y: 146)), "Expanded notched silhouette excludes left exterior outside concave ear")

    if failures.isEmpty {
        print("All MacNoPocketCoreCheck assertions passed.")
        exit(0)
    } else {
        print("MacNoPocketCoreCheck failed with \(failures.count) error(s).")
        exit(1)
    }
}

MainActor.assumeIsolated {
    runChecks()
}
