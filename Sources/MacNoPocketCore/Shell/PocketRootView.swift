import SwiftUI

/// Callbacks injected by OverlayPanelController into the single-instance SwiftUI root view.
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

/// Permanently mounted root view inside the fixed-frame transparent `NSPanel`.
///
/// Design invariants:
/// 1. Single persistent `GlassSurfaceView` instance (never unmounted/recreated on tab switch or collapse).
/// 2. Top-center anchored: glass expands strictly downward from the notch / menu bar.
/// 3. Staggered transitions: shell expands first -> content fades in (`0.06s` delay);
///    content fades out first -> shell retracts (`0.07s` delay).
/// 4. Completely invisible at rest on physical notched displays (zero dots, waveforms, or timers).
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
        let panelSize = geo.fixedPanelFrame().size
        let triggerRect = geo.collapsedTriggerRectInPanel()
        let cardSize = geo.expandedCardSize()
        let cardTopOffset = geo.expandedCardTopOffset()

        let collapsedGlassSize: CGSize = geo.isNotched
            ? CGSize(width: geo.notchWidth, height: geo.effectiveMenuBarHeight)
            : CGSize(width: min(120, cardSize.width), height: 18)

        let activeGlassSize = state.isShellExpanded ? cardSize : collapsedGlassSize

        let silhouette = OverlaySilhouetteShape(
            isNotched: geo.isNotched,
            isExpanded: true,
            notchWidth: geo.notchWidth,
            notchHeight: geo.notchHeight,
            shoulderRadius: geo.isNotched ? DesignTokens.expandedNotchShoulderRadius : 0,
            bottomCornerRadius: DesignTokens.expandedOuterRadius
        )

        ZStack(alignment: .top) {
            // Minimal hover/drag sensor strictly bounded to the physical notch or centered menu-bar trigger.
            PocketCollapsedView(
                geometry: geo,
                nonNotchedStyle: preferences.nonNotchedCollapsedStyle
            )
            .frame(width: triggerRect.width, height: triggerRect.height)
            .background(Color.black.opacity(0.002))
            .opacity(state.isShellExpanded ? 0.0 : 1.0)
            .animation(
                state.isShellExpanded
                    ? MotionTokens.contentFadeOut(reduceMotion: reduceMotion)
                    : MotionTokens.contentFadeIn(reduceMotion: reduceMotion),
                value: state.isShellExpanded
            )
            .onTapGesture {
                if !state.isExpanded {
                    actions.onToggleExpand()
                }
            }
            .allowsHitTesting(!state.isExpanded)

            // Permanently mounted single-instance Liquid Glass / NSVisualEffectView shell.
            ZStack(alignment: .top) {
                GlassSurfaceView(
                    silhouette: silhouette,
                    nativeCornerRadius: DesignTokens.expandedOuterRadius,
                    smokeIntensity: preferences.glassSmokeIntensity,
                    preferClearGlassOnTahoe: preferences.preferClearGlassOnTahoe,
                    reduceTransparency: accessibility.reduceTransparency,
                    increaseContrast: accessibility.increaseContrast,
                    isDragTargeted: state.isDraggingOverPanel
                )
                .frame(width: activeGlassSize.width, height: activeGlassSize.height)

                // Content keeps full expanded layout size (never squashed during retraction),
                // masked smoothly by the animated glass silhouette.
                PocketExpandedShellView(
                    state: state,
                    reduceTransparency: accessibility.reduceTransparency,
                    increaseContrast: accessibility.increaseContrast,
                    reduceMotion: reduceMotion,
                    slots: slots,
                    onSelectTab: { tab in actions.onSelectTab(tab) },
                    onTogglePin: { actions.onTogglePin() },
                    onOpenSettings: { actions.onOpenSettings() }
                )
                .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
                .opacity(state.isContentVisible ? 1.0 : 0.0)
                .offset(y: (reduceMotion || state.isContentVisible) ? 0 : -4)
                .animation(
                    state.isContentVisible
                        ? MotionTokens.contentFadeIn(reduceMotion: reduceMotion)
                        : MotionTokens.contentFadeOut(reduceMotion: reduceMotion),
                    value: state.isContentVisible
                )
                .allowsHitTesting(state.isContentVisible)
            }
            .frame(width: activeGlassSize.width, height: activeGlassSize.height, alignment: .top)
            .clipShape(silhouette)
            .opacity(state.isShellExpanded ? 1.0 : 0.0)
            .allowsHitTesting(state.isExpanded)
            .padding(.top, cardTopOffset)
            .animation(
                state.isShellExpanded
                    ? MotionTokens.expand(reduceMotion: reduceMotion)
                    : MotionTokens.collapse(reduceMotion: reduceMotion),
                value: state.isShellExpanded
            )
        }
        .frame(width: panelSize.width, height: panelSize.height, alignment: .top)
        .preferredColorScheme(.dark)
    }
}
