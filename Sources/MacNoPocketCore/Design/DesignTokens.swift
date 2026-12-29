import AppKit
import SwiftUI

/// Single source of truth for spacing, radii, typography, color accents, and motion.
/// Strictly follows the 4pt scale and non-solid-black Liquid Glass design rules.
public enum DesignTokens {
    // MARK: - 4pt Spacing Scale
    public static let s4: CGFloat = 4
    public static let s8: CGFloat = 8
    public static let s12: CGFloat = 12
    public static let s16: CGFloat = 16
    public static let s24: CGFloat = 24
    public static let s32: CGFloat = 32
    public static let s48: CGFloat = 48

    // MARK: - Geometry & Concentric Radii
    public static let expandedOuterRadius: CGFloat = 22
    public static let collapsedNotchBottomRadius: CGFloat = 11
    public static let collapsedNotchShoulderRadius: CGFloat = 9
    public static let expandedNotchShoulderRadius: CGFloat = 14
    public static let expandedNotchStemMargin: CGFloat = 10

    public static let floatingPillWidth: CGFloat = 176
    public static let floatingPillHeight: CGFloat = 22
    public static let floatingPillCornerRadius: CGFloat = 11
    public static let floatingPillTopOffset: CGFloat = 6

    /// Single unified expanded body size shared by ALL tabs to eliminate jitter/resizing on tab switches.
    public static let unifiedExpandedBodySize = CGSize(width: 560, height: 204)

    /// Default expanded content size (identical across every tab).
    public static let expandedPanelSize = unifiedExpandedBodySize

    /// Height of the integrated tab bar strip rendered strictly below the Top Safe Inset.
    public static let tabBarHeight: CGFloat = 32

    /// Extra vertical breathing room below the physical hardware notch cutout.
    public static let expandedTopNotchExtraClearance: CGFloat = 4

    /// Bottom padding inside the expanded card below tab content.
    public static let expandedBottomPadding: CGFloat = 12

    /// Height of the integrated top header strip on non-notched floating-pill displays.
    public static let floatingExpandedHeaderHeight: CGFloat = tabBarHeight

    /// Centered trigger width inside the OS menu bar on non-notched displays.
    public static let nonNotchedTriggerWidth: CGFloat = 128

    /// Minimal resting handle drawn inside the OS menu bar on non-notched displays (default style).
    public static let nonNotchedHandleSize = CGSize(width: 56, height: 4)

    /// Gap between the OS menu bar and the expanded card on non-notched displays.
    public static let nonNotchedFloatingGap: CGFloat = 4

    public static let collapsedNotchWingWidth: CGFloat = 0
    public static let collapsedNotchMinHeight: CGFloat = 24

    public static let innerCardPadding: CGFloat = 10
    public static let innerCardMinimumRadius: CGFloat = 10
    public static let tabBarCornerPadding: CGFloat = 4

    /// Returns the unified fixed body size for every tab so switching tabs never resizes or jumps the island.
    public static func expandedBodySize(for tab: PocketTab) -> CGSize {
        unifiedExpandedBodySize
    }

    /// Computes a concentric inner radius for macOS 14–15 fallback or programmatic calculations.
    public static func concentricRadius(
        outer: CGFloat,
        inset: CGFloat,
        minimum: CGFloat = innerCardMinimumRadius
    ) -> CGFloat {
        max(minimum, outer - inset)
    }

    // MARK: - Module Accent Colors (Spec §1.3)
    public static let shelfMint = Color(red: 0.22, green: 0.84, blue: 0.62)
    public static let focusAmber = Color(red: 0.96, green: 0.72, blue: 0.25)
    public static let devBlue = Color(red: 0.38, green: 0.65, blue: 0.98)
    public static let mediaPurple = Color(red: 0.69, green: 0.50, blue: 0.98)
    public static let toolsCyan = Color(red: 0.42, green: 0.80, blue: 0.90)
    public static let errorRed = Color.red

    // MARK: - Translucent Dark-Smoke Glass Tints (Never pitch #000000)
    public static func clampedSmokeIntensity(_ value: Double) -> Double {
        min(0.75, max(0.25, value))
    }

    /// AppKit tint color for NSGlassEffectView (macOS 26+).
    /// Keeps transparency & refraction visible while protecting >=4.5:1 foreground contrast.
    public static func glassSmokeNSColor(
        smokeIntensity: Double,
        increaseContrast: Bool
    ) -> NSColor {
        let base = clampedSmokeIntensity(smokeIntensity)
        let alpha = min(0.76, max(0.26, base + (increaseContrast ? 0.12 : 0.0)))
        return NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: alpha)
    }

    /// SwiftUI smoke overlay for NSVisualEffectView fallback (macOS 14–15).
    public static func visualEffectTint(
        smokeIntensity: Double,
        increaseContrast: Bool
    ) -> Color {
        let base = clampedSmokeIntensity(smokeIntensity)
        let alpha = min(0.76, max(0.30, base * 0.94 + (increaseContrast ? 0.14 : 0.0)))
        return Color(red: 0.08, green: 0.09, blue: 0.12).opacity(alpha)
    }

    /// Accessibility fallback when "Reduce Transparency" is enabled: opaque dark charcoal.
    public static func reduceTransparencyFill(increaseContrast: Bool) -> Color {
        if increaseContrast {
            return Color(red: 0.10, green: 0.11, blue: 0.14)
        }
        return Color(red: 0.13, green: 0.14, blue: 0.17)
    }

    /// Inner info card surface (intentionally non-glass to avoid stacking glass layers).
    public static func innerCardFill(increaseContrast: Bool) -> Color {
        Color.white.opacity(increaseContrast ? 0.11 : 0.06)
    }

    public static func innerCardStroke(increaseContrast: Bool) -> Color {
        Color.white.opacity(increaseContrast ? 0.34 : 0.13)
    }

    /// Delicate specular glass rim highlight around the outer silhouette.
    public static func rimGradient(increaseContrast: Bool) -> LinearGradient {
        let topAlpha = increaseContrast ? 0.52 : 0.30
        let midAlpha = increaseContrast ? 0.24 : 0.10
        let bottomAlpha = increaseContrast ? 0.36 : 0.18
        return LinearGradient(
            colors: [
                Color.white.opacity(topAlpha),
                Color.white.opacity(midAlpha),
                Color.white.opacity(bottomAlpha)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public static func rimLineWidth(increaseContrast: Bool) -> CGFloat {
        increaseContrast ? 1.0 : 0.65
    }

    // MARK: - Foreground Text Hierarchy
    public static let primaryText = Color.white.opacity(0.95)
    public static let secondaryText = Color.white.opacity(0.76)
    public static let tertiaryText = Color.white.opacity(0.56)

    // MARK: - Typography (Spec §1.3: default 13pt, min 10pt, no UltraLight/Thin/Light)
    public static let bodyFont = Font.system(size: 13, weight: .regular)
    public static let bodyLineSpacing: CGFloat = 3 // 13pt + 3pt ≈ 16pt leading
    public static let titleFont = Font.system(size: 14, weight: .semibold)
    public static let headlineFont = Font.system(size: 15, weight: .semibold)
    public static let timerLargeFont = Font.system(size: 26, weight: .bold).monospacedDigit()
    public static let timerCompactFont = Font.system(size: 11, weight: .semibold).monospacedDigit()
    public static let captionFont = Font.system(size: 11, weight: .medium)
    public static let microFont = Font.system(size: 10, weight: .medium)

    // MARK: - Motion (delegated to MotionTokens single source of truth)
    public static func openAnimation(reduceMotion: Bool) -> Animation {
        MotionTokens.expand(reduceMotion: reduceMotion)
    }

    public static func closeAnimation(reduceMotion: Bool) -> Animation {
        MotionTokens.collapse(reduceMotion: reduceMotion)
    }

    public static func tabAnimation(reduceMotion: Bool) -> Animation {
        MotionTokens.tabSwitch(reduceMotion: reduceMotion)
    }
}

/// High-legibility translucent tinted primary action button that stays crisp even on non-activating panels.
public struct PocketAccentButtonStyle: ButtonStyle {
    public let accent: Color
    public let compact: Bool

    public init(accent: Color = DesignTokens.toolsCyan, compact: Bool = false) {
        self.accent = accent
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        PocketAccentButtonBody(configuration: configuration, accent: accent, compact: compact)
    }
}

private struct PocketAccentButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let configuration: ButtonStyle.Configuration
    let accent: Color
    let compact: Bool

    var body: some View {
        configuration.label
            .font(compact ? DesignTokens.microFont : DesignTokens.captionFont)
            .foregroundStyle(isEnabled ? DesignTokens.primaryText : DesignTokens.tertiaryText)
            .padding(.horizontal, compact ? 8 : 12)
            .padding(.vertical, compact ? 4 : 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isEnabled
                            ? accent.opacity(configuration.isPressed ? 0.44 : 0.30)
                            : Color.white.opacity(0.06)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isEnabled ? accent.opacity(0.62) : Color.white.opacity(0.12),
                        lineWidth: 0.75
                    )
            )
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
