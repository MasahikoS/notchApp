import AppKit
import Foundation
import MacNoPocketCore
import SwiftUI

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
    // safeAreaTop (32) < auxHeight (38) -> physicalNotchHeight strictly caps to 32 and topSafeInset sits tightly below notchHeight (4pt clearance)!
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
    expect(primaryGeo.notchHeight == 32, "Primary physical notch height caps to safeAreaTop == 32 (got \(primaryGeo.notchHeight))")
    expect(
        primaryGeo.topSafeInset() == primaryGeo.notchHeight + DesignTokens.expandedTopNotchExtraClearance &&
            primaryGeo.topSafeInset() > primaryGeo.notchHeight,
        "Top Safe Inset sits strictly above tab bar and tightly below notchHeight (got \(primaryGeo.topSafeInset()))"
    )

    let primaryCollapsed = primaryGeo.collapsedPanelFrame()
    expect(primaryCollapsed.maxY == 982, "Primary collapsed bar anchored flush at top bezel")
    expect(primaryCollapsed.minY >= 982 - primaryGeo.menuBarHeight, "Primary collapsed bar never protrudes below OS status bar")
    expect(primaryCollapsed.width == primaryGeo.notchWidth, "Notched collapsed trigger strictly matches physical notch width")

    // Strict global collapsed hit rect checks (primary, x = 0..1512)
    let primaryHit = primaryGeo.collapsedGlobalHitRect(tolerance: 1.0)
    expect(primaryHit.contains(CGPoint(x: 756, y: 966)), "Primary collapsedGlobalHitRect contains notch center")
    expect(!primaryHit.contains(CGPoint(x: 653, y: 966)), "Primary collapsedGlobalHitRect excludes 3pt left of notch")
    expect(!primaryHit.contains(CGPoint(x: 859, y: 966)), "Primary collapsedGlobalHitRect excludes 3pt right of notch")
    expect(!primaryHit.contains(CGPoint(x: 756, y: 947)), "Primary collapsedGlobalHitRect excludes 3pt below physical notch")
    expect(!primaryHit.contains(CGPoint(x: 756, y: 862)), "Primary collapsedGlobalHitRect excludes expanded panel interior")

    // 1b. 32pt notched display (e.g. More Space scaling)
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
    expect(compactCollapsed.height == 32 && compactCollapsed.minY >= 950, "32pt notched collapsed bar fits flush within 32pt status bar")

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
    let secondaryHit = secondaryGeo.collapsedGlobalHitRect(tolerance: 1.0)
    expect(secondaryHit.contains(CGPoint(x: -756, y: 966)), "Negative-X collapsedGlobalHitRect contains notch center")
    expect(!secondaryHit.contains(CGPoint(x: -859, y: 966)), "Negative-X collapsedGlobalHitRect excludes 3pt left of notch")
    expect(!secondaryHit.contains(CGPoint(x: -653, y: 966)), "Negative-X collapsedGlobalHitRect excludes 3pt right of notch")
    expect(!secondaryHit.contains(CGPoint(x: -756, y: 947)), "Negative-X collapsedGlobalHitRect excludes 3pt below physical notch")
    expect(!secondaryHit.contains(CGPoint(x: -756, y: 862)), "Negative-X collapsedGlobalHitRect excludes expanded panel interior")

    // 3. Non-notched external display -> Collapsed pill strictly inside 24pt OS menu bar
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
    expect(pillFrame.maxY <= 1440 && pillFrame.minY >= 1416, "Non-notched collapsed pill stays strictly within 24pt OS status bar")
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

    // 5. Auto-collapse guard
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
    state.isDraggingOverPanel = false
    state.isInlinePreviewPresented = true
    expect(state.shouldPreventAutoCollapse, "Inline Clipboard preview prevents auto-collapse")
    state.isInlinePreviewPresented = false
    expect(HapticEvent.forcePreview.feedbackPattern == .levelChange, "HapticEvent.forcePreview maps to .levelChange")

    var beginCalled = false
    var endRestored = false
    var endTab: PocketTab?
    state.onBeginModalPanelSuspension = {
        beginCalled = true
        state.isSuspendedForModalPanel = true
        return true
    }
    state.onEndModalPanelSuspension = { restore, tab in
        endRestored = restore
        endTab = tab
        state.isSuspendedForModalPanel = false
    }
    let wasExp = state.onBeginModalPanelSuspension?() ?? false
    expect(beginCalled && state.isSuspendedForModalPanel && wasExp, "Modal suspension hook suspends overlay panel state")
    state.onEndModalPanelSuspension?(wasExp, .pdfMerger)
    expect(!state.isSuspendedForModalPanel && endRestored && endTab == .pdfMerger, "Modal resume hook restores expanded state and target tab")
    state.onSpaceKeyPressed = { true }
    state.onEscapeKeyPressed = { true }
    expect(state.onSpaceKeyPressed?() == true && state.onEscapeKeyPressed?() == true, "Space and Escape preview hooks route cleanly")
    state.onSpaceKeyPressed = nil
    state.onEscapeKeyPressed = nil

    // 6. Concentric corner math & unified toolbar height
    expect(DesignTokens.concentricRadius(outer: 22, inset: 10) == 12, "Concentric radius 22 - 10 == 12")
    expect(DesignTokens.concentricRadius(outer: 16, inset: 10) == 10, "Concentric radius clamps to minimum 10")
    expect(DesignTokens.innerCardRadius == 16, "Concentric innerCardRadius (24 - 8) == 16")
    expect(DesignTokens.nestedControlRadius == 8, "Concentric nestedControlRadius (16 - 8) == 8")
    expect(DesignTokens.nestedThumbnailRadius == 4, "Concentric nestedThumbnailRadius (8 - 4) == 4")
    expect(DesignTokens.moduleToolbarHeight == 36, "Unified module toolbar height == 36pt")
    expect(PocketTab.pdfMerger.systemImage == "doc.on.doc", "PDF merger unselected icon uses doc.on.doc")
    expect(PocketTab.pdfMerger.selectedSystemImage == "doc.on.doc.fill", "PDF merger selected icon uses doc.on.doc.fill")

    // 6b. Unified fixed panel frame with overshoot margins (+24 width, +12 bottom) & top-center anchor across ALL 13 tabs
    let expectedFixedFrame = primaryGeo.fixedPanelFrame()
    let expectedCardRect = primaryGeo.expandedGlobalHitRect()
    expect(
        expectedFixedFrame.width == expectedCardRect.width + 2 * DesignTokens.morphOvershootHorizontalMargin,
        "fixedPanelFrame adds left/right overshoot margins (+24pt total)"
    )
    expect(
        expectedFixedFrame.height == expectedCardRect.height + DesignTokens.morphOvershootBottomMargin,
        "fixedPanelFrame adds bottom overshoot margin (+12pt)"
    )
    expect(expectedFixedFrame.midX == expectedCardRect.midX, "fixedPanelFrame centered symmetrically on notch")

    var allSizesIdentical = true
    var allTopAnchored = true
    for tab in PocketTab.allCases {
        let f = primaryGeo.expandedPanelFrame(for: tab)
        if f != expectedFixedFrame { allSizesIdentical = false }
        if f.maxY != primaryGeo.screenFrame.maxY { allTopAnchored = false }
    }
    expect(allSizesIdentical, "All \(PocketTab.allCases.count) tabs share the exact same unified fixed panel frame")
    expect(allTopAnchored, "All expanded panels remain anchored flush to top bezel")
    expect(PocketTab.cacheWatch.shortTitle == "容量", "cacheWatch shortTitle is 容量")
    expect(PocketTab.cacheWatch.systemImage == "internaldrive", "cacheWatch icon is internaldrive")
    expect(PocketTab.cacheWatch.selectedSystemImage == "internaldrive.fill", "cacheWatch selected icon is internaldrive.fill")

    // 6c. CorePreferences default 5 tabs, hover dwell (0.06..0.10s), persistence, disable guard, reorder & reset
    let prefSuite = "MacNoPocketCoreCheck.Prefs.\(UUID().uuidString)"
    let testDefaults = UserDefaults(suiteName: prefSuite) ?? .standard
    let testPrefs = CorePreferences(defaults: testDefaults)
    expect(testPrefs.hoverOpenDelay >= 0.06 && testPrefs.hoverOpenDelay <= 0.10, "Default hoverOpenDelay in 0.06..0.10s (got \(testPrefs.hoverOpenDelay))")
    let expectedDefaults: [PocketTab] = [.shelf, .media, .pdfMerger, .imageConverter, .clipboard]
    expect(testPrefs.visibleTabs == expectedDefaults, "Default visibleTabs strictly equals the 5 core tabs")
    expect(!testPrefs.isTabEnabled(.cacheWatch), "cacheWatch is OFF by default in Dynamic Island tab bar")
    testPrefs.setTab(.cacheWatch, enabled: true)
    testPrefs.setTab(.snippets, enabled: true)
    expect(testPrefs.isTabEnabled(.snippets) && testPrefs.isTabEnabled(.cacheWatch) && testPrefs.visibleTabs.count == 7, "Enabling Snippets and CacheWatch adds them to visibleTabs")
    testPrefs.moveTab(.snippets, direction: -1)
    let reloadedPrefs = CorePreferences(defaults: testDefaults)
    expect(reloadedPrefs.isTabEnabled(.snippets) && reloadedPrefs.isTabEnabled(.cacheWatch) && reloadedPrefs.orderedTabs == testPrefs.orderedTabs, "Tab visibility & order persist across reload")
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

    // 7. Pure-black notch surface & rim highlight guard
    expect(DesignTokens.notchSurfaceFill == Color.black, "Outer Dynamic Island surface unified to pure Color.black")
    expect(DesignTokens.rimLineWidth(increaseContrast: true) > DesignTokens.rimLineWidth(increaseContrast: false), "Increase Contrast widens outer silhouette rim")

    // 8. OverlaySilhouetteShape animatableData & CGPath click-through checks
    var expandedShape = OverlaySilhouetteShape(
        isNotched: true,
        isExpanded: true,
        notchWidth: 200,
        notchHeight: 32,
        shoulderRadius: DesignTokens.expandedNotchShoulderRadius,
        bottomCornerRadius: DesignTokens.expandedOuterRadius
    )
    expect(expandedShape.animatableData.first == DesignTokens.expandedNotchShoulderRadius, "animatableData.first tracks shoulderRadius")
    expect(expandedShape.animatableData.second == DesignTokens.expandedOuterRadius, "animatableData.second tracks bottomCornerRadius")
    expandedShape.animatableData = AnimatablePair(8, 10)
    expect(expandedShape.shoulderRadius == 8 && expandedShape.bottomCornerRadius == 10, "animatableData setter updates radii cleanly")

    expandedShape.animatableData = AnimatablePair(DesignTokens.expandedNotchShoulderRadius, DesignTokens.expandedOuterRadius)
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
