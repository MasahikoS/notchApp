import SwiftUI

/// Callbacks injected by OverlayPanelController into the SwiftUI root view.
public struct PocketRootActions: Sendable {
    public var onToggleExpand: @MainActor () -> Void
    public var onSelectTab: @MainActor (PocketTab) -> Void
    public var onTogglePin: @MainActor () -> Void
    public var onOpenSettings: @MainActor () -> Void

    public init(
        onToggleExpand: @escaping @MainActor () -> Void = {},
        onSelectTab: @escaping @MainActor (PocketTab) -> Void = { _ in },
        onTogglePin: @escaping @MainActor () -> Void = {},
        onOpenSettings: @escaping @MainActor () -> Void = {}
    ) {
        self.onToggleExpand = onToggleExpand
        self.onSelectTab = onSelectTab
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
    }
}

/// Root view rendered inside the transparent borderless `NSPanel`.
/// Animates between collapsed resting bar/pill and expanded Liquid Glass shell anchored at top-center.
public struct PocketRootView: View {
    public let state: PocketShellState
    public let preferences: CorePreferences
    public let accessibility: AccessibilityMonitor
    public let actions: PocketRootActions
    public let slots: PocketModuleSlots

    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public init(
        state: PocketShellState,
        preferences: CorePreferences,
        accessibility: AccessibilityMonitor,
        actions: PocketRootActions,
        slots: PocketModuleSlots = PocketModuleSlots()
    ) {
        self.state = state
        self.preferences = preferences
        self.accessibility = accessibility
        self.actions = actions
        self.slots = slots
    }

    public var body: some View {
        let reduceMotion = accessibility.reduceMotion || envReduceMotion
        let geo = state.geometry
        let targetSize = state.isExpanded
            ? geo.expandedPanelFrame(for: state.selectedTab).size
            : geo.collapsedPanelFrame().size

        let nativeCornerRadius: CGFloat = state.isExpanded
            ? DesignTokens.expandedOuterRadius
            : DesignTokens.floatingPillCornerRadius

        let silhouette = OverlaySilhouetteShape(
            isNotched: geo.isNotched,
            isExpanded: state.isExpanded,
            notchWidth: geo.notchWidth,
            notchHeight: geo.notchHeight,
            shoulderRadius: geo.isNotched
                ? (state.isExpanded ? DesignTokens.expandedNotchShoulderRadius : DesignTokens.collapsedNotchShoulderRadius)
                : 0,
            bottomCornerRadius: state.isExpanded
                ? DesignTokens.expandedOuterRadius
                : (geo.isNotched ? DesignTokens.collapsedNotchBottomRadius : DesignTokens.floatingPillCornerRadius)
        )

        ZStack(alignment: .top) {
            ZStack {
                GlassSurfaceView(
                    silhouette: silhouette,
                    nativeCornerRadius: nativeCornerRadius,
                    smokeIntensity: preferences.glassSmokeIntensity,
                    preferClearGlassOnTahoe: preferences.preferClearGlassOnTahoe,
                    reduceTransparency: accessibility.reduceTransparency,
                    increaseContrast: accessibility.increaseContrast,
                    isDragTargeted: state.isDraggingOverPanel
                )

                if state.isExpanded {
                    PocketExpandedShellView(
                        state: state,
                        reduceTransparency: accessibility.reduceTransparency,
                        increaseContrast: accessibility.increaseContrast,
                        slots: slots,
                        onSelectTab: { tab in actions.onSelectTab(tab) },
                        onTogglePin: { actions.onTogglePin() },
                        onOpenSettings: { actions.onOpenSettings() }
                    )
                    .transition(.opacity)
                } else {
                    PocketCollapsedView(
                        geometry: geo,
                        status: state.collapsedStatus,
                        onTap: { actions.onToggleExpand() }
                    )
                    .transition(.opacity)
                }
            }
            .frame(width: targetSize.width, height: targetSize.height)
            .animation(
                state.isExpanded
                    ? DesignTokens.openAnimation(reduceMotion: reduceMotion)
                    : DesignTokens.closeAnimation(reduceMotion: reduceMotion),
                value: state.isExpanded
            )
            .animation(
                DesignTokens.tabAnimation(reduceMotion: reduceMotion),
                value: state.selectedTab
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }
}
