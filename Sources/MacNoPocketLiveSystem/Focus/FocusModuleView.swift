import MacNoPocketCore
import SwiftUI

/// Standalone Pomodoro timer tab (`集中`).
/// Strictly bounded inside the fixed expanded card height so it never pushes into the notch.
public struct FocusModuleView: View {
    @Bindable public var store: FocusStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    public init(
        store: FocusStore,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        let accent = store.phase.accentColor

        HStack(spacing: DesignTokens.s24) {
            // Left: Ring + crisp monospaced countdown
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(increaseContrast ? 0.18 : 0.10), lineWidth: 5)

                Circle()
                    .trim(from: 0, to: store.runState == .idle ? 1.0 : max(0.01, 1.0 - store.progress))
                    .stroke(
                        accent.opacity(store.runState == .idle ? 0.35 : 0.95),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 2) {
                    Text(store.formattedRemaining)
                        .font(.system(size: 28, weight: .bold).monospacedDigit())
                        .foregroundStyle(accent)
                    Text(statusSubtitle)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                }
            }
            .frame(width: 128, height: 128)

            // Right: Phase pills, sound toggle, session count & transport buttons
            VStack(alignment: .leading, spacing: DesignTokens.s12) {
                HStack(spacing: DesignTokens.s4) {
                    ForEach(FocusPhase.allCases) { phase in
                        let isSelected = store.phase == phase
                        Button {
                            store.selectPhase(phase)
                            onFeedback()
                        } label: {
                            Text(phase.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                                .padding(.horizontal, DesignTokens.s8)
                                .padding(.vertical, DesignTokens.s4)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? phase.accentColor.opacity(increaseContrast ? 0.28 : 0.20) : .clear)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 0)

                    Button {
                        store.settings.soundEnabled.toggle()
                        onFeedback()
                    } label: {
                        Image(systemName: store.settings.soundEnabled ? "bell.fill" : "bell.slash")
                            .font(.system(size: 12))
                            .foregroundStyle(store.settings.soundEnabled ? DesignTokens.focusAmber : DesignTokens.tertiaryText)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help(store.settings.soundEnabled ? "完了サウンド ON" : "完了サウンド OFF")
                }

                VStack(alignment: .leading, spacing: DesignTokens.s4) {
                    Text("スリープ中も正確に計測（待機時は自動停止）")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.tertiaryText)
                    Text("本日の完了セッション: \(store.completedWorkSessions) 回")
                        .font(DesignTokens.captionFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                    if let banner = store.lastCompletedBanner {
                        Text(banner)
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.shelfMint)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: DesignTokens.s8) {
                    Button {
                        store.reset()
                    } label: {
                        Label("リセット", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))

                    Button {
                        store.toggleStartPause()
                    } label: {
                        Label(
                            store.runState == .running ? "一時停止" : "開始",
                            systemImage: store.runState == .running ? "pause.fill" : "play.fill"
                        )
                    }
                    .buttonStyle(PocketAccentButtonStyle(accent: accent, increaseContrast: increaseContrast))

                    Button {
                        store.skipToNextPhase()
                        onFeedback()
                    } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .frame(width: 28, height: DesignTokens.toolbarButtonHeight)
                            .background(
                                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                                    .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("次のフェーズへスキップ")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DesignTokens.s24)
        .padding(.vertical, DesignTokens.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .clipped()
    }

    private var statusSubtitle: String {
        switch store.runState {
        case .idle: return "\(store.phase.title)・待機中"
        case .running: return "\(store.phase.title)中"
        case .paused: return "一時停止"
        }
    }
}
