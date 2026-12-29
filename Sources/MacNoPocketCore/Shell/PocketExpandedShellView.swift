import SwiftUI

/// Single closure-based view provider decoupling Core shell from module targets.
public struct PocketModuleSlots: Sendable {
    public var contentForTab: (@MainActor (PocketTab) -> AnyView)?

    public init(contentForTab: (@MainActor (PocketTab) -> AnyView)? = nil) {
        self.contentForTab = contentForTab
    }
}

/// Expanded shell enforcing a strict Top Safe Inset (physical notch clearance + padding)
/// and fixed card body height so NO tab can ever expand upward into the notch or resize the island.
public struct PocketExpandedShellView: View {
    public let state: PocketShellState
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    public let reduceMotion: Bool
    public let slots: PocketModuleSlots
    public let onSelectTab: (PocketTab) -> Void
    public let onTogglePin: () -> Void
    public let onOpenSettings: () -> Void

    public init(
        state: PocketShellState,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        reduceMotion: Bool = false,
        slots: PocketModuleSlots = PocketModuleSlots(),
        onSelectTab: @escaping (PocketTab) -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.state = state
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.reduceMotion = reduceMotion
        self.slots = slots
        self.onSelectTab = onSelectTab
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        let geo = state.geometry
        let cardSize = geo.expandedCardSize()
        let topSafeInset = geo.topSafeInset()
        let bodyHeight = geo.expandedBodyContentHeight()
        let sideInset = (geo.isNotched ? DesignTokens.expandedNotchShoulderRadius : 0) + DesignTokens.innerCardPadding
        let innerCardWidth = max(200, cardSize.width - 2 * sideInset)
        let innerRadius = DesignTokens.concentricRadius(
            outer: DesignTokens.expandedOuterRadius,
            inset: DesignTokens.innerCardPadding
        )

        VStack(spacing: 0) {
            // Hard Top Safe Inset: guarantees zero intrusion into the hardware notch for EVERY tab.
            Color.clear
                .frame(height: topSafeInset)
                .allowsHitTesting(false)

            PocketTabBarView(
                visibleTabs: state.visibleTabs,
                selectedTab: state.selectedTab,
                isPinned: state.isPinned,
                increaseContrast: increaseContrast,
                reduceMotion: reduceMotion,
                onSelectTab: onSelectTab,
                onTogglePin: onTogglePin,
                onOpenSettings: onOpenSettings
            )
            .frame(width: innerCardWidth, height: DesignTokens.tabBarHeight, alignment: .center)

            Spacer()
                .frame(height: DesignTokens.tabBarToCardSpacing)

            ZStack(alignment: .topLeading) {
                tabBody(for: state.selectedTab)
                    .frame(width: innerCardWidth, height: bodyHeight, alignment: .topLeading)
                    .clipped()
                    .transition(.opacity)
            }
            .frame(width: innerCardWidth, height: bodyHeight, alignment: .topLeading)
            .clipped()
            .concentricCardSurface(increaseContrast: increaseContrast)
            .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
            .animation(MotionTokens.contentFadeIn(reduceMotion: reduceMotion), value: state.selectedTab)

            Spacer()
                .frame(height: DesignTokens.expandedBottomPadding)
        }
        .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
        .clipped()
        .modifier(ConcentricContainerShapeModifier(cornerRadius: DesignTokens.expandedOuterRadius))
    }

    @ViewBuilder
    private func tabBody(for tab: PocketTab) -> some View {
        if let content = slots.contentForTab?(tab) {
            content
        } else {
            ModuleStateView(
                state: .empty,
                title: tab.title,
                message: tab.subtitle,
                systemImage: tab.systemImage,
                accentColor: tab.accentColor
            )
        }
    }
}

/// Applies SwiftUI's `containerShape(_:)` on macOS 26+ so inner `ConcentricRectangle` shapes
/// derive concentric corner radii automatically.
private struct ConcentricContainerShapeModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .containerShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
        }
        #else
        content
        #endif
    }
}
