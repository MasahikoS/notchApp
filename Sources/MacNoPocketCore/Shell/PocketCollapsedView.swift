import SwiftUI

/// Compact resting bar for both notched displays and detached non-notched floating pills.
/// Intentionally static at rest — zero looping animation or CPU-burning waveform timers (Spec §1.4).
public struct PocketCollapsedView: View {
    public let geometry: NotchDisplayGeometry
    public let onTap: () -> Void

    public init(geometry: NotchDisplayGeometry, onTap: @escaping () -> Void) {
        self.geometry = geometry
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            if geometry.isNotched {
                notchedContent
            } else {
                floatingPillContent
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel("Macのポケット")
        .accessibilityHint(geometry.isNotched ? "クリックまたはカーソルを合わせるとノッチから展開します" : "クリックまたはカーソルを合わせると浮遊ピルから展開します")
        .accessibilityValue("折りたたみ状態")
    }

    private var notchedContent: some View {
        HStack(spacing: 0) {
            // Left wing: amber focus status indicator (static idle dot in Stage 1).
            HStack(spacing: DesignTokens.s4) {
                Circle()
                    .fill(DesignTokens.focusAmber)
                    .frame(width: 6, height: 6)
                Text("--:--")
                    .font(DesignTokens.timerCompactFont)
                    .foregroundStyle(DesignTokens.primaryText.opacity(0.82))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, DesignTokens.s8)

            // Center spacer matches the physical hardware notch width.
            Color.clear
                .frame(width: geometry.notchWidth)

            // Right wing: static minimal purple audio glyph.
            StaticMiniWaveform()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, DesignTokens.s8)
        }
        .padding(.horizontal, DesignTokens.collapsedNotchShoulderRadius + DesignTokens.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var floatingPillContent: some View {
        HStack(spacing: DesignTokens.s8) {
            Circle()
                .fill(DesignTokens.focusAmber)
                .frame(width: 6, height: 6)

            Text("ポケット")
                .font(DesignTokens.captionFont)
                .foregroundStyle(DesignTokens.primaryText.opacity(0.82))

            Spacer(minLength: DesignTokens.s4)

            StaticMiniWaveform()
        }
        .padding(.horizontal, DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Static 5-bar purple waveform emblem representing the Media module slot without idle CPU draw.
private struct StaticMiniWaveform: View {
    private let heights: [CGFloat] = [5, 11, 8, 13, 6]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                Capsule()
                    .fill(DesignTokens.mediaPurple.opacity(0.86))
                    .frame(width: 2, height: h)
            }
        }
        .accessibilityHidden(true)
    }
}
