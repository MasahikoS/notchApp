import MacNoPocketCore
import SwiftUI

/// Compact Focus + DevStatus overview card plugged into Tab 1 (`ポケット`) right slot.
public struct PocketFocusDevCardView: View {
    @Bindable public var focusStore: FocusStore
    @Bindable public var devStore: DevStatusStore
    public let increaseContrast: Bool
    public let onOpenFocusTab: () -> Void
    public let onOpenDevTab: () -> Void
    public let onFeedback: () -> Void

    public init(
        focusStore: FocusStore,
        devStore: DevStatusStore,
        increaseContrast: Bool,
        onOpenFocusTab: @escaping () -> Void,
        onOpenDevTab: @escaping () -> Void,
        onFeedback: @escaping () -> Void
    ) {
        self.focusStore = focusStore
        self.devStore = devStore
        self.increaseContrast = increaseContrast
        self.onOpenFocusTab = onOpenFocusTab
        self.onOpenDevTab = onOpenDevTab
        self.onFeedback = onFeedback
    }

    public var body: some View {
        let phaseAccent = focusStore.phase.accentColor

        VStack(alignment: .leading, spacing: DesignTokens.s4) {
            HStack(spacing: DesignTokens.s4) {
                Circle()
                    .fill(phaseAccent)
                    .frame(width: 5, height: 5)
                Text("集中タイマー")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                Spacer(minLength: 0)
                Button {
                    focusStore.toggleStartPause()
                    onFeedback()
                } label: {
                    Image(systemName: focusStore.runState == .running ? "pause.fill" : "play.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(phaseAccent)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(phaseAccent.opacity(0.18)))
                }
                .buttonStyle(.plain)
                .help(focusStore.runState == .running ? "タイマーを一時停止" : "タイマーを開始")
            }

            Spacer(minLength: 0)

            Button(action: onOpenFocusTab) {
                VStack(spacing: 2) {
                    Text(focusStore.formattedRemaining)
                        .font(DesignTokens.timerLargeFont)
                        .foregroundStyle(phaseAccent)
                    Text(focusSubtitle)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            // Live local AI/IDE DevStatus badge (never fabricates usage/token stats per Spec §2.10).
            Button(action: onOpenDevTab) {
                let event = devStore.currentEvent
                HStack(spacing: 5) {
                    Circle()
                        .fill(event?.state.accentColor ?? DesignTokens.devBlue.opacity(0.65))
                        .frame(width: 5.5, height: 5.5)
                    Text(event?.state.localizedLabel ?? "待機中")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(event?.state.isActive == true ? Color(red: 0.64, green: 0.85, blue: 1.0) : (event?.state.accentColor ?? DesignTokens.devBlue))
                    Spacer(minLength: 0)
                    Text(event?.source ?? event?.title ?? "AI / IDE —")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.primaryText.opacity(0.90))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(
                            event?.state.isActive == true
                                ? DesignTokens.devBlue.opacity(increaseContrast ? 0.30 : 0.22)
                                : Color.white.opacity(increaseContrast ? 0.12 : 0.07)
                        )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            event?.state.isActive == true
                                ? DesignTokens.devBlue.opacity(0.45)
                                : Color.white.opacity(increaseContrast ? 0.28 : 0.12),
                            lineWidth: 0.65
                        )
                )
            }
            .buttonStyle(.plain)
            .help("開発ステータス・システム・音声タブを開く")
        }
        .padding(DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .concentricCardSurface(increaseContrast: increaseContrast)
    }

    private var focusSubtitle: String {
        switch focusStore.runState {
        case .idle: return "\(focusStore.phase.title)・待機中"
        case .running: return "\(focusStore.phase.title)中"
        case .paused: return "一時停止"
        }
    }
}
