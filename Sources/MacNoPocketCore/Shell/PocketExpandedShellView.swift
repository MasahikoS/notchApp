import SwiftUI

/// Optional injected views allowing feature modules (Productivity, Live & System)
/// to plug cleanly into the Core shell without coupling Core to module implementations.
public struct PocketModuleSlots: Sendable {
    public var pocketShelfCard: (@MainActor () -> AnyView)?
    public var pocketMediaCard: (@MainActor () -> AnyView)?
    public var pocketFocusDevCard: (@MainActor () -> AnyView)?
    public var toolsTab: (@MainActor () -> AnyView)?
    public var mediaTab: (@MainActor () -> AnyView)?
    public var focusTab: (@MainActor () -> AnyView)?
    public var devTab: (@MainActor () -> AnyView)?

    public init(
        pocketShelfCard: (@MainActor () -> AnyView)? = nil,
        pocketMediaCard: (@MainActor () -> AnyView)? = nil,
        pocketFocusDevCard: (@MainActor () -> AnyView)? = nil,
        toolsTab: (@MainActor () -> AnyView)? = nil,
        mediaTab: (@MainActor () -> AnyView)? = nil,
        focusTab: (@MainActor () -> AnyView)? = nil,
        devTab: (@MainActor () -> AnyView)? = nil
    ) {
        self.pocketShelfCard = pocketShelfCard
        self.pocketMediaCard = pocketMediaCard
        self.pocketFocusDevCard = pocketFocusDevCard
        self.toolsTab = toolsTab
        self.mediaTab = mediaTab
        self.focusTab = focusTab
        self.devTab = devTab
    }
}

/// Expanded shell matching the layout & color restraint in `expanded_liquid_glass.jpg`.
/// Concrete module implementations plug into each slot in Stages 2–4.
public struct PocketExpandedShellView: View {
    public let state: PocketShellState
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    public let slots: PocketModuleSlots
    public let onSelectTab: (PocketTab) -> Void
    public let onTogglePin: () -> Void
    public let onOpenSettings: () -> Void

    public init(
        state: PocketShellState,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        slots: PocketModuleSlots = PocketModuleSlots(),
        onSelectTab: @escaping (PocketTab) -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.state = state
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.slots = slots
        self.onSelectTab = onSelectTab
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        let isNotched = state.geometry.isNotched
        let sideInset = (isNotched ? DesignTokens.expandedNotchShoulderRadius : 0) + DesignTokens.innerCardPadding

        VStack(spacing: DesignTokens.s4) {
            PocketTabBarView(
                selectedTab: state.selectedTab,
                isPinned: state.isPinned,
                isNotched: isNotched,
                notchWidth: state.geometry.notchWidth,
                notchHeight: state.geometry.notchHeight,
                reduceTransparency: reduceTransparency,
                increaseContrast: increaseContrast,
                onSelectTab: onSelectTab,
                onTogglePin: onTogglePin,
                onOpenSettings: onOpenSettings
            )

            tabBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, isNotched ? 0 : DesignTokens.s4)
        .padding(.horizontal, sideInset)
        .padding(.bottom, DesignTokens.innerCardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(ConcentricContainerShapeModifier(cornerRadius: DesignTokens.expandedOuterRadius))
    }

    @ViewBuilder
    private var tabBody: some View {
        switch state.selectedTab {
        case .pocket:
            pocketOverviewShell
        case .tools:
            if let toolsTab = slots.toolsTab {
                toolsTab()
            } else {
                emptyTabCard(
                    tab: .tools,
                    message: "クリップボード履歴・定型文・OCR・画像形式変換・PDF 結合"
                )
            }
        case .media:
            if let mediaTab = slots.mediaTab {
                mediaTab()
            } else {
                emptyTabCard(
                    tab: .media,
                    message: "段階 3 で Apple Music / Spotify の公開 API 再生コントロールを追加予定です。"
                )
            }
        case .focus:
            if let focusTab = slots.focusTab {
                focusTab()
            } else {
                emptyTabCard(
                    tab: .focus,
                    message: "段階 3 でポモドーロタイマーと EventKit カレンダー予定表示を追加予定です。"
                )
            }
        case .dev:
            if let devTab = slots.devTab {
                devTab()
            } else {
                emptyTabCard(
                    tab: .dev,
                    message: "段階 3 でローカル Unix Socket / JSON 連携（AI/IDE 状態）・システム状態・オンデバイス音声文字起こしを追加予定です。"
                )
            }
        }
    }

    /// Compact 3-column concentric card overview with slightly wider Shelf column for readable filenames.
    private var pocketOverviewShell: some View {
        HStack(spacing: DesignTokens.s8) {
            if let shelfCard = slots.pocketShelfCard {
                shelfCard()
                    .frame(minWidth: 186, maxWidth: .infinity, maxHeight: .infinity)
            } else {
                shelfPlaceholderCard
                    .frame(minWidth: 186, maxWidth: .infinity, maxHeight: .infinity)
            }

            if let mediaCard = slots.pocketMediaCard {
                mediaCard()
                    .frame(width: 148)
                    .frame(maxHeight: .infinity)
            } else {
                mediaPlaceholderCard
                    .frame(width: 148)
                    .frame(maxHeight: .infinity)
            }

            if let focusDevCard = slots.pocketFocusDevCard {
                focusDevCard()
                    .frame(width: 162)
                    .frame(maxHeight: .infinity)
            } else {
                focusAndDevPlaceholderCard
                    .frame(width: 162)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private var shelfPlaceholderCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s4) {
            cardHeader(title: "一時置き場", color: DesignTokens.shelfMint)

            VStack(spacing: DesignTokens.s4) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(state.isDraggingOverPanel ? DesignTokens.shelfMint : DesignTokens.secondaryText)
                Text(state.isDraggingOverPanel ? "ここにドロップ（参照）" : "空のシェルフ")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(state.isDraggingOverPanel ? DesignTokens.shelfMint : DesignTokens.secondaryText)
                    .multilineTextAlignment(.center)
                Text("元ファイルは移動しません")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
            .padding(DesignTokens.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(
                RoundedRectangle(
                    cornerRadius: DesignTokens.concentricRadius(
                        outer: DesignTokens.expandedOuterRadius - DesignTokens.innerCardPadding,
                        inset: DesignTokens.s4,
                        minimum: 8
                    ),
                    style: .continuous
                )
                .strokeBorder(
                    state.isDraggingOverPanel
                        ? DesignTokens.shelfMint.opacity(0.85)
                        : Color.white.opacity(increaseContrast ? 0.28 : 0.16),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                )
            )
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .concentricCardSurface(increaseContrast: increaseContrast)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("ファイル一時置き場。空の状態。元ファイルは移動・削除されません")
    }

    private var mediaPlaceholderCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s4) {
            cardHeader(title: "音楽", color: DesignTokens.mediaPurple)

            Spacer(minLength: 0)

            VStack(spacing: DesignTokens.s4) {
                Image(systemName: "music.note")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(DesignTokens.mediaPurple.opacity(0.85))
                Text("未接続")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                Text("公開 API（段階 3）")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .concentricCardSurface(increaseContrast: increaseContrast)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("音楽コントロール。未接続。段階3で実装予定")
    }

    private var focusAndDevPlaceholderCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s4) {
            cardHeader(title: "集中タイマー", color: DesignTokens.focusAmber)

            Spacer(minLength: 0)

            VStack(spacing: 2) {
                Text("25:00")
                    .font(DesignTokens.timerLargeFont)
                    .foregroundStyle(DesignTokens.focusAmber)
                Text("待機中")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.secondaryText)
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)

            // Dev status badge (never fabricates usage/token stats per Spec §2.10).
            HStack(spacing: DesignTokens.s4) {
                Text("待機中")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.devBlue)
                Spacer(minLength: 0)
                Circle()
                    .fill(DesignTokens.devBlue.opacity(0.65))
                    .frame(width: 5, height: 5)
                Text("AI / IDE —")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.secondaryText)
            }
            .padding(.horizontal, DesignTokens.s8)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.06))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        Color.white.opacity(increaseContrast ? 0.28 : 0.12),
                        lineWidth: 0.65
                    )
            )
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .concentricCardSurface(increaseContrast: increaseContrast)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("集中タイマー 25分 待機中。開発ステータス 待機中 データなし")
    }

    private func cardHeader(title: String, color: Color) -> some View {
        HStack(spacing: DesignTokens.s4) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text(title)
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.secondaryText)
            Spacer(minLength: 0)
        }
    }

    private func emptyTabCard(tab: PocketTab, message: String) -> some View {
        ModuleStateView(
            state: .empty,
            title: "\(tab.title)（準備中）",
            message: message,
            systemImage: tab.systemImage,
            accentColor: tab.accentColor
        )
        .concentricCardSurface(increaseContrast: increaseContrast)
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
