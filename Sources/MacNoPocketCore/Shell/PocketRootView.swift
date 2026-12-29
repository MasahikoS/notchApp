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
/// 1. Single persistent opaque black `GlassSurfaceView` shell (zero `scaleEffect` on the outer shape).
/// 2. True Dynamic Island morph: animates `width`, `height`, concave ear `shoulderRadius`, and
///    `bottomCornerRadius` directly from the exact physical notch size (`notchWidth × notchHeight`).
/// 3. Inner content stays at full card dimensions inside the clipped black silhouette, applying
///    `opacity` + `scale` + `blur` + vertical settle on reveal/dissolve.
/// 4. Completely invisible at rest on physical notched displays (`isShellVisible == false`).
/// 5. `accessibilityReduceMotion`: disables all springs, scale, and blur in favor of `0.15s` fade.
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

        let collapsedEar: CGFloat = geo.isNotched ? DesignTokens.collapsedNotchShoulderRadius : 0
        let expandedEar: CGFloat = geo.isNotched ? DesignTokens.expandedNotchShoulderRadius : 0
        let collapsedSize: CGSize = geo.isNotched
            ? CGSize(width: geo.notchWidth + 2 * collapsedEar, height: geo.notchHeight)
            : CGSize(width: min(120, cardSize.width), height: 14)
        let collapsedBottomRadius: CGFloat = geo.isNotched ? DesignTokens.collapsedNotchBottomRadius : 7
        let expandedBottomRadius: CGFloat = DesignTokens.expandedOuterRadius

        let isMorphExpanded = reduceMotion || state.isShellExpanded
        let activeSize = isMorphExpanded ? cardSize : collapsedSize
        let activeEar = isMorphExpanded ? expandedEar : collapsedEar
        let activeBottomRadius = isMorphExpanded ? expandedBottomRadius : collapsedBottomRadius

        let silhouette = OverlaySilhouetteShape(
            isNotched: geo.isNotched,
            isExpanded: isMorphExpanded,
            notchWidth: geo.notchWidth,
            notchHeight: geo.notchHeight,
            shoulderRadius: activeEar,
            bottomCornerRadius: activeBottomRadius
        )

        ZStack(alignment: .top) {
            // Optional minimal handle on non-notched external displays only (notched displays stay Color.clear).
            if !geo.isNotched && !state.isShellVisible {
                PocketCollapsedView(
                    geometry: geo,
                    nonNotchedStyle: preferences.nonNotchedCollapsedStyle
                )
                .frame(width: triggerRect.width, height: triggerRect.height)
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            // Single permanently mounted pitch-black Dynamic Island morphing shell.
            ZStack(alignment: .top) {
                GlassSurfaceView(
                    silhouette: silhouette,
                    nativeCornerRadius: activeBottomRadius,
                    smokeIntensity: preferences.glassSmokeIntensity,
                    preferClearGlassOnTahoe: preferences.preferClearGlassOnTahoe,
                    reduceTransparency: accessibility.reduceTransparency,
                    increaseContrast: accessibility.increaseContrast,
                    isDragTargeted: state.isDraggingOverPanel
                )
                .frame(width: activeSize.width, height: activeSize.height)

                // Content preserves full expanded card geometry inside the clipped black silhouette
                // so text and buttons never squash while the shape morphs.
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
                .scaleEffect(
                    (reduceMotion || state.isContentVisible)
                        ? 1.0
                        : (state.isExpandingMotion ? 0.94 : 0.97),
                    anchor: .top
                )
                .blur(
                    radius: (reduceMotion || state.isContentVisible)
                        ? 0
                        : (state.isExpandingMotion ? 5 : 4)
                )
                .offset(
                    y: (reduceMotion || state.isContentVisible)
                        ? 0
                        : (state.isExpandingMotion ? -6 : -2)
                )
                .animation(
                    state.isContentVisible
                        ? MotionTokens.contentFadeIn(reduceMotion: reduceMotion)
                        : MotionTokens.contentFadeOut(reduceMotion: reduceMotion),
                    value: state.isContentVisible
                )
                .allowsHitTesting(state.isContentVisible)
            }
            .frame(width: activeSize.width, height: activeSize.height, alignment: .top)
            .clipShape(silhouette)
            .opacity(state.isShellVisible ? 1.0 : 0.0)
            .allowsHitTesting(state.isExpanded)
            .padding(.top, cardTopOffset)
            .animation(
                reduceMotion
                    ? MotionTokens.reduceMotionFade
                    : (state.isShellExpanded
                        ? MotionTokens.expand(reduceMotion: false)
                        : MotionTokens.collapse(reduceMotion: false)),
                value: state.isShellExpanded
            )
            .animation(
                reduceMotion ? MotionTokens.reduceMotionFade : nil,
                value: state.isShellVisible
            )
        }
        .frame(width: panelSize.width, height: panelSize.height, alignment: .top)
        .preferredColorScheme(.dark)
    }
}
