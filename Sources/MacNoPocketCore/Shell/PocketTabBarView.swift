import SwiftUI

private struct TabStripWidthPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Integrated Dynamic Island tab header rendered strictly below the common Top Safe Inset.
/// Centers the tab group horizontally while keeping Pin + Settings anchored to the trailing edge,
/// gracefully falling back to horizontal scrolling when many tabs are enabled.
public struct PocketTabBarView: View {
    public let visibleTabs: [PocketTab]
    public let selectedTab: PocketTab
    public let isPinned: Bool
    public let increaseContrast: Bool
    public let reduceMotion: Bool
    public let onSelectTab: (PocketTab) -> Void
    public let onTogglePin: () -> Void
    public let onOpenSettings: () -> Void

    @Namespace private var tabIndicatorNamespace
    @State private var hoveredTab: PocketTab?
    @State private var hoveredAction: String?
    @State private var measuredTabsWidth: CGFloat = 0

    private let trailingClusterWidth: CGFloat = 52

    public init(
        visibleTabs: [PocketTab],
        selectedTab: PocketTab,
        isPinned: Bool,
        increaseContrast: Bool,
        reduceMotion: Bool,
        onSelectTab: @escaping (PocketTab) -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.visibleTabs = visibleTabs
        self.selectedTab = selectedTab
        self.isPinned = isPinned
        self.increaseContrast = increaseContrast
        self.reduceMotion = reduceMotion
        self.onSelectTab = onSelectTab
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        let symmetricPad = trailingClusterWidth + DesignTokens.s8

        GeometryReader { proxy in
            let scrollWidth = max(0, proxy.size.width - trailingClusterWidth - DesignTokens.s8)
            let maxSymmetricWidth = max(0, scrollWidth - symmetricPad)
            let isSymmetric = measuredTabsWidth > 0
                ? (measuredTabsWidth <= maxSymmetricWidth)
                : (visibleTabs.count <= 6)
            let fitsWithoutScroll = measuredTabsWidth > 0
                ? (measuredTabsWidth <= scrollWidth)
                : (visibleTabs.count <= 7)

            HStack(spacing: DesignTokens.s8) {
                ScrollViewReader { scrollProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: DesignTokens.s4) {
                            ForEach(Array(visibleTabs.enumerated()), id: \.element.id) { index, tab in
                                tabButton(for: tab, shortcutIndex: index + 1)
                                    .id(tab)
                            }
                        }
                        .background(
                            GeometryReader { innerProxy in
                                Color.clear.preference(
                                    key: TabStripWidthPreferenceKey.self,
                                    value: innerProxy.size.width
                                )
                            }
                        )
                        .padding(.leading, isSymmetric ? symmetricPad : 0)
                        .frame(
                            minWidth: scrollWidth,
                            minHeight: DesignTokens.tabBarHeight,
                            alignment: fitsWithoutScroll ? .center : .leading
                        )
                        .animation(MotionTokens.tabSwitch(reduceMotion: reduceMotion), value: selectedTab)
                    }
                    .scrollDisabled(fitsWithoutScroll)
                    .frame(width: scrollWidth, height: DesignTokens.tabBarHeight)
                    .onChange(of: selectedTab) { _, newTab in
                        guard !fitsWithoutScroll else { return }
                        withAnimation(MotionTokens.tabSwitch(reduceMotion: reduceMotion)) {
                            scrollProxy.scrollTo(newTab, anchor: .center)
                        }
                    }
                }

                HStack(spacing: DesignTokens.s4) {
                    iconActionButton(
                        id: "pin",
                        systemImage: isPinned ? "pin.fill" : "pin",
                        tint: isPinned ? DesignTokens.focusAmber : DesignTokens.secondaryText,
                        isActive: isPinned,
                        helpText: isPinned ? "ピン留めを解除" : "展開状態をピン留め",
                        accessibilityLabel: isPinned ? "ピン留め解除" : "ピン留め",
                        accessibilityHint: "有効中はカーソルが離れても自動的に閉じません",
                        action: onTogglePin
                    )

                    iconActionButton(
                        id: "settings",
                        systemImage: "gearshape",
                        tint: DesignTokens.secondaryText,
                        isActive: false,
                        helpText: "設定を開く（⌘,）",
                        accessibilityLabel: "設定",
                        accessibilityHint: "表示タブや外観を変更する設定ウインドウを開きます",
                        action: onOpenSettings
                    )
                }
                .frame(width: trailingClusterWidth, height: DesignTokens.tabBarHeight, alignment: .trailing)
            }
            .frame(width: proxy.size.width, height: DesignTokens.tabBarHeight, alignment: .center)
            .onPreferenceChange(TabStripWidthPreferenceKey.self) { width in
                if abs(width - measuredTabsWidth) > 0.5 {
                    measuredTabsWidth = width
                }
            }
        }
        .frame(height: DesignTokens.tabBarHeight)
    }

    private func tabButton(for tab: PocketTab, shortcutIndex: Int) -> some View {
        let isSelected = tab == selectedTab
        let isHovered = hoveredTab == tab

        return Button {
            onSelectTab(tab)
        } label: {
            HStack(spacing: DesignTokens.s4) {
                Image(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? tab.accentColor : DesignTokens.secondaryText)
                    .frame(width: 13, height: 13, alignment: .center)

                ZStack {
                    Text(tab.shortTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .opacity(0)
                        .accessibilityHidden(true)

                    Text(tab.shortTitle)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, DesignTokens.s8)
            .frame(height: 24)
            .background {
                ZStack {
                    if isSelected {
                        Capsule()
                            .fill(tab.accentColor.opacity(increaseContrast ? 0.28 : 0.18))
                            .overlay(
                                Group {
                                    if increaseContrast {
                                        Capsule()
                                            .strokeBorder(tab.accentColor.opacity(0.62), lineWidth: 0.75)
                                    }
                                }
                            )
                            .matchedGeometryEffect(
                                id: "activeTabIndicator",
                                in: tabIndicatorNamespace,
                                properties: .frame,
                                isSource: true
                            )
                    } else if isHovered {
                        Capsule()
                            .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.08))
                    }
                }
            }
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
        }
        .help(shortcutIndex <= 9 ? "\(tab.title)（⌘\(shortcutIndex)）— \(tab.subtitle)" : "\(tab.title) — \(tab.subtitle)")
        .accessibilityLabel(tab.title)
        .accessibilityHint(shortcutIndex <= 9 ? "\(tab.subtitle)。コマンド+\(shortcutIndex)で切替" : tab.subtitle)
        .accessibilityValue(isSelected ? "選択中" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func iconActionButton(
        id: String,
        systemImage: String,
        tint: Color,
        isActive: Bool,
        helpText: String,
        accessibilityLabel: String,
        accessibilityHint: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredAction == id
        let backgroundFill: Color = {
            if isActive {
                return tint.opacity(isHovered ? 0.28 : 0.20)
            }
            return isHovered ? Color.white.opacity(increaseContrast ? 0.16 : 0.09) : .clear
        }()

        return Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isHovered && !isActive ? DesignTokens.primaryText : tint)
                .frame(width: 24, height: 24)
                .background(Circle().fill(backgroundFill))
                .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredAction = hovering ? id : (hoveredAction == id ? nil : hoveredAction)
        }
        .help(helpText)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }
}
