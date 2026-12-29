import SwiftUI

/// Integrated Dynamic Island tab header rendered strictly below the common Top Safe Inset.
/// Uses a single `matchedGeometryEffect` indicator pill that slides smoothly across visible tabs.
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
        HStack(spacing: DesignTokens.s8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DesignTokens.s4) {
                    ForEach(Array(visibleTabs.enumerated()), id: \.element.id) { index, tab in
                        tabButton(for: tab, shortcutIndex: index + 1)
                    }
                }
                .padding(.vertical, 2)
                .animation(MotionTokens.tabSwitch(reduceMotion: reduceMotion), value: selectedTab)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: DesignTokens.s4) {
                iconActionButton(
                    systemImage: isPinned ? "pin.fill" : "pin",
                    tint: isPinned ? DesignTokens.focusAmber : DesignTokens.secondaryText,
                    isActive: isPinned,
                    helpText: isPinned ? "ピン留めを解除" : "展開状態をピン留め",
                    accessibilityLabel: isPinned ? "ピン留め解除" : "ピン留め",
                    accessibilityHint: "有効中はカーソルが離れても自動的に閉じません",
                    action: onTogglePin
                )

                iconActionButton(
                    systemImage: "gearshape",
                    tint: DesignTokens.secondaryText,
                    isActive: false,
                    helpText: "設定を開く（⌘,）",
                    accessibilityLabel: "設定",
                    accessibilityHint: "表示タブや外観を変更する設定ウインドウを開きます",
                    action: onOpenSettings
                )
            }
            .fixedSize()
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
                Image(systemName: tab.systemImage)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? tab.accentColor : DesignTokens.secondaryText)

                Text(tab.shortTitle)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                    .lineLimit(1)
            }
            .padding(.horizontal, DesignTokens.s8)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    if isSelected {
                        Capsule()
                            .fill(tab.accentColor.opacity(increaseContrast ? 0.30 : 0.22))
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        tab.accentColor.opacity(increaseContrast ? 0.65 : 0.42),
                                        lineWidth: 0.7
                                    )
                            )
                            .matchedGeometryEffect(
                                id: "activeTabIndicator",
                                in: tabIndicatorNamespace,
                                properties: .frame,
                                isSource: true
                            )
                    } else if isHovered {
                        Capsule()
                            .fill(Color.white.opacity(increaseContrast ? 0.16 : 0.08))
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
        systemImage: String,
        tint: Color,
        isActive: Bool,
        helpText: String,
        accessibilityLabel: String,
        accessibilityHint: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isActive ? tint.opacity(0.24) : Color.white.opacity(0.08))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }
}
