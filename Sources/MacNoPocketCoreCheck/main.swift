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

    // 6b. Dynamic Island tab-adaptive expanded sizing
    let pocketExpanded = primaryGeo.expandedPanelFrame(for: .pocket)
    let toolsExpanded = primaryGeo.expandedPanelFrame(for: .tools)
    expect(pocketExpanded.height < toolsExpanded.height, "Pocket tab is more compact vertically than Tools tab (\(pocketExpanded.height) < \(toolsExpanded.height))")
    expect(pocketExpanded.height == 38 + DesignTokens.compactExpandedBodySize.height, "Notched Pocket height equals notchHeight + compact body (got \(pocketExpanded.height))")
    expect(toolsExpanded.height == 38 + DesignTokens.toolsExpandedBodySize.height, "Notched Tools height equals notchHeight + tools body (got \(toolsExpanded.height))")

    // 7. Non-solid-black tint guard
    let smoke = DesignTokens.glassSmokeNSColor(smokeIntensity: 0.56, increaseContrast: false)
    expect(smoke.alphaComponent > 0.25 && smoke.alphaComponent < 0.78, "Smoke tint stays translucent (alpha=\(smoke.alphaComponent))")

    // 8. OverlaySilhouetteShape non-empty CGPath
    let collapsedShape = OverlaySilhouetteShape(
        isNotched: true,
        isExpanded: false,
        notchWidth: 200,
        notchHeight: 38,
        shoulderRadius: DesignTokens.collapsedNotchShoulderRadius,
        bottomCornerRadius: DesignTokens.collapsedNotchBottomRadius
    )
    let collapsedPath = collapsedShape.appKitCGPath(in: CGRect(x: 0, y: 0, width: 328, height: 38), isFlipped: false)
    expect(collapsedPath.contains(CGPoint(x: 164, y: 19)), "Collapsed notched silhouette contains center point")
    expect(!collapsedPath.contains(CGPoint(x: 2, y: 2)), "Collapsed notched silhouette excludes bottom-left outside corner for click-through")

    let expandedShape = OverlaySilhouetteShape(
        isNotched: true,
        isExpanded: true,
        notchWidth: 200,
        notchHeight: 38,
        shoulderRadius: DesignTokens.expandedNotchShoulderRadius,
        bottomCornerRadius: DesignTokens.expandedOuterRadius
    )
    let expandedPath = expandedShape.appKitCGPath(in: CGRect(x: 0, y: 0, width: 564, height: 200), isFlipped: false)
    expect(expandedPath.contains(CGPoint(x: 282, y: 100)), "Expanded notched silhouette contains panel interior")
    expect(expandedPath.contains(CGPoint(x: 60, y: 182)), "Expanded notched silhouette contains left notch-wing header area")
    expect(!expandedPath.contains(CGPoint(x: 2, y: 2)), "Expanded notched silhouette excludes bottom-left corner exterior for click-through")
    expect(!expandedPath.contains(CGPoint(x: 2, y: 100)), "Expanded notched silhouette excludes left exterior outside concave ear")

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
