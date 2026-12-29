import SwiftUI

/// Compact resting bar for both notched displays and detached non-notched floating pills.
/// Intentionally static at rest — zero looping animation or CPU-burning waveform timers (Spec §1.4).
public struct PocketCollapsedView: View {
    public let geometry: NotchDisplayGeometry
    public let status: PocketCollapsedStatus
    public let onTap: () -> Void

    public init(
        geometry: NotchDisplayGeometry,
        status: PocketCollapsedStatus = PocketCollapsedStatus(),
        onTap: @escaping () -> Void
    ) {
        self.geometry = geometry
        self.status = status
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .bottom) {
                if geometry.isNotched {
                    notchedContent
                } else {
                    floatingPillContent
                }

                // Subtle static progress bar along bottom edge while Focus timer is active (Spec §2.8)
                if let progress = status.focusProgress, progress > 0 {
                    GeometryReader { proxy in
                        let horizontalInset = geometry.isNotched
                            ? DesignTokens.collapsedNotchShoulderRadius + 10
                            : 12
                        let barHeight: CGFloat = geometry.isNotched ? 2 : 1.5
                        let bottomPad: CGFloat = geometry.isNotched ? 1.5 : 1
                        let trackWidth = max(0, proxy.size.width - horizontalInset * 2)
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.10))
                                .frame(width: trackWidth, height: barHeight)
                            Capsule()
                                .fill(DesignTokens.focusAmber.opacity(0.92))
                                .frame(width: trackWidth * min(1, max(0, progress)), height: barHeight)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, bottomPad)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel("Macのポケット")
        .accessibilityHint(geometry.isNotched ? "クリックまたはカーソルを合わせるとノッチから展開します" : "クリックまたはカーソルを合わせるとステータスバー中央から展開します")
        .accessibilityValue(status.focusRemainingText.map { "折りたたみ状態、集中残り \($0)" } ?? "折りたたみ状態")
    }

    private var notchedContent: some View {
        HStack(spacing: 0) {
            // Left wing: amber focus dot + remaining time (or idle --:--)
            HStack(spacing: DesignTokens.s4) {
                Circle()
                    .fill(status.isFocusRunning ? DesignTokens.focusAmber : DesignTokens.focusAmber.opacity(0.65))
                    .frame(width: 5.5, height: 5.5)
                Text(status.focusRemainingText ?? "--:--")
                    .font(DesignTokens.timerCompactFont)
                    .foregroundStyle(status.isFocusRunning ? DesignTokens.focusAmber : DesignTokens.primaryText.opacity(0.78))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 6)

            // Center spacer matches the physical hardware notch width.
            Color.clear
                .frame(width: geometry.notchWidth)

            // Right wing: dev activity dot (if running) + static minimal purple audio glyph
            HStack(spacing: 5) {
                StaticMiniWaveform(isActive: status.isMediaPlaying, compact: false)
                if status.isDevRunning {
                    Circle()
                        .fill(DesignTokens.devBlue)
                        .frame(width: 5.5, height: 5.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 6)
        }
        .padding(.horizontal, DesignTokens.collapsedNotchShoulderRadius + 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var floatingPillContent: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(status.isFocusRunning ? DesignTokens.focusAmber : DesignTokens.focusAmber.opacity(0.75))
                .frame(width: 5, height: 5)

            Text(status.focusRemainingText ?? status.mediaShortTitle ?? "ポケット")
                .font(status.focusRemainingText != nil ? DesignTokens.timerCompactFont : DesignTokens.microFont)
                .foregroundStyle(status.isFocusRunning ? DesignTokens.focusAmber : DesignTokens.primaryText.opacity(0.84))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: DesignTokens.s4)

            if status.isDevRunning {
                Circle()
                    .fill(DesignTokens.devBlue)
                    .frame(width: 5, height: 5)
            }

            StaticMiniWaveform(isActive: status.isMediaPlaying, compact: true)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Static 5-bar purple waveform emblem representing the Media module slot without idle CPU draw.
private struct StaticMiniWaveform: View {
    let isActive: Bool
    var compact: Bool = false

    private var heights: [CGFloat] {
        if compact {
            return isActive ? [4, 8, 6, 10, 5] : [3, 6, 4, 7, 3]
        }
        return isActive ? [5, 11, 8, 13, 6] : [4, 7, 5, 8, 4]
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                Capsule()
                    .fill(DesignTokens.mediaPurple.opacity(isActive ? 0.94 : 0.56))
                    .frame(width: 2, height: h)
            }
        }
        .accessibilityHidden(true)
    }
}
