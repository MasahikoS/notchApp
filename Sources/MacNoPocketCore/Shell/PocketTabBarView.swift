import SwiftUI

/// Top floating tab bar inside the expanded panel echoing `expanded_liquid_glass.jpg`.
/// Uses SF Symbols + minimal module accent dots + Pin toggle + Settings button.
public struct PocketTabBarView: View {
    public let selectedTab: PocketTab
    public let isPinned: Bool
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    public let onSelectTab: (PocketTab) -> Void
    public let onTogglePin: () -> Void
    public let onOpenSettings: () -> Void

    public init(
        selectedTab: PocketTab,
        isPinned: Bool,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        onSelectTab: @escaping (PocketTab) -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.selectedTab = selectedTab
        self.isPinned = isPinned
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.onSelectTab = onSelectTab
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        GlassControlGroup(
            reduceTransparency: reduceTransparency,
            increaseContrast: increaseContrast
        ) {
            HStack(spacing: DesignTokens.s4) {
                ForEach(PocketTab.allCases) { tab in
                    tabButton(for: tab)
                }

                Rectangle()
                    .fill(Color.white.opacity(increaseContrast ? 0.34 : 0.16))
                    .frame(width: 1, height: 18)
                    .padding(.horizontal, DesignTokens.s4)
                    .accessibilityHidden(true)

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
                    accessibilityHint: "独立した設定ウインドウを開きます",
                    action: onOpenSettings
                )
            }
        }
    }

    private func tabButton(for tab: PocketTab) -> some View {
        let isSelected = tab == selectedTab
        return Button {
            onSelectTab(tab)
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                    .frame(width: 34, height: 28)

                Circle()
                    .fill(tab.accentColor)
                    .frame(width: 5, height: 5)
                    .offset(x: -5, y: 4)
            }
            .background(
                Capsule()
                    .fill(isSelected ? Color.white.opacity(increaseContrast ? 0.24 : 0.14) : Color.clear)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("\(tab.title)（⌘\(tab.shortcutDigit)）— \(tab.subtitle)")
        .accessibilityLabel(tab.title)
        .accessibilityHint("\(tab.subtitle)。コマンド+\(tab.shortcutDigit)で切替")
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
                .font(.system(size: 13, weight: isActive ? .semibold : .medium))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(isActive ? tint.opacity(0.18) : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }
}
