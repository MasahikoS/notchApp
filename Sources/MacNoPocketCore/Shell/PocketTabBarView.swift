import SwiftUI

/// Integrated Dynamic Island header strip.
/// - Notched displays: sits flush inside the left and right wings beside the hardware camera notch
///   (zero wasted vertical space below the notch).
/// - Non-notched floating pill displays: renders as a single compact 32pt top strip.
public struct PocketTabBarView: View {
    public let selectedTab: PocketTab
    public let isPinned: Bool
    public let isNotched: Bool
    public let notchWidth: CGFloat
    public let notchHeight: CGFloat
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    public let onSelectTab: (PocketTab) -> Void
    public let onTogglePin: () -> Void
    public let onOpenSettings: () -> Void

    public init(
        selectedTab: PocketTab,
        isPinned: Bool,
        isNotched: Bool = false,
        notchWidth: CGFloat = 0,
        notchHeight: CGFloat = DesignTokens.floatingExpandedHeaderHeight,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        onSelectTab: @escaping (PocketTab) -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.selectedTab = selectedTab
        self.isPinned = isPinned
        self.isNotched = isNotched
        self.notchWidth = notchWidth
        self.notchHeight = notchHeight
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.onSelectTab = onSelectTab
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        let stripHeight = isNotched ? max(notchHeight, 30) : DesignTokens.floatingExpandedHeaderHeight

        HStack(spacing: 0) {
            // Left wing: 5 compact SF Symbol tab buttons
            HStack(spacing: 2) {
                ForEach(PocketTab.allCases) { tab in
                    tabButton(for: tab)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isNotched {
                // Physical hardware notch clearance
                Color.clear
                    .frame(width: notchWidth + 8)
            } else {
                Spacer(minLength: DesignTokens.s8)
            }

            // Right wing: active tab label + Pin + Settings
            HStack(spacing: 4) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(selectedTab.accentColor)
                        .frame(width: 5, height: 5)
                    Text(selectedTab.title)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.06))
                )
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
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: stripHeight)
    }

    private func tabButton(for tab: PocketTab) -> some View {
        let isSelected = tab == selectedTab
        return Button {
            onSelectTab(tab)
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                    .frame(width: 26, height: 22)

                Circle()
                    .fill(tab.accentColor)
                    .frame(width: 4, height: 4)
                    .offset(x: -3, y: 2)
                    .opacity(isSelected ? 1.0 : 0.72)
            }
            .background(
                Capsule()
                    .fill(
                        isSelected
                            ? tab.accentColor.opacity(increaseContrast ? 0.34 : 0.24)
                            : Color.clear
                    )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected ? tab.accentColor.opacity(0.45) : Color.clear,
                        lineWidth: 0.6
                    )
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
                .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(tint)
                .frame(width: 24, height: 22)
                .background(
                    Circle()
                        .fill(isActive ? tint.opacity(0.22) : Color.white.opacity(0.05))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
    }
}
