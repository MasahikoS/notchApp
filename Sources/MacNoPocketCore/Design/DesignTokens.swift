import AppKit
import SwiftUI

/// Single source of truth for spacing, radii, typography, notch-unified black surfaces,
/// unified toolbar geometry, and motion. Strictly follows the 4pt scale.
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
    public static let expandedOuterRadius: CGFloat = 24
    public static let collapsedNotchBottomRadius: CGFloat = 10
    public static let collapsedNotchShoulderRadius: CGFloat = 8
    public static let expandedNotchShoulderRadius: CGFloat = 14
    public static let expandedNotchStemMargin: CGFloat = 10

    /// Transparent overshoot breathing room inside the fixed NSPanel so the 0.78 expand spring
    /// (~1–2% overshoot) never clips against left, right, or bottom window edges.
    public static let morphOvershootHorizontalMargin: CGFloat = 12
    public static let morphOvershootBottomMargin: CGFloat = 12

    public static let floatingPillWidth: CGFloat = 176
    public static let floatingPillHeight: CGFloat = 22
    public static let floatingPillCornerRadius: CGFloat = 11
    public static let floatingPillTopOffset: CGFloat = 6

    /// Single unified expanded body size shared by ALL tabs to eliminate jitter/resizing on tab switches.
    public static let unifiedExpandedBodySize = CGSize(width: 560, height: 204)

    /// Default expanded content size (identical across every tab).
    public static let expandedPanelSize = unifiedExpandedBodySize

    /// Height of the integrated tab bar strip rendered strictly below the Top Safe Inset.
    public static let tabBarHeight: CGFloat = 28

    /// Extra vertical breathing room below the physical hardware notch.
    /// Combined with 2pt internal tab-bar padding, yields a crisp 6pt black band (within 4–8pt).
    public static let expandedTopNotchExtraClearance: CGFloat = s4

    /// Gap between the tab bar strip and the inner content card.
    /// Combined with 2pt bottom tab-bar padding, yields a symmetrical 6pt gap.
    public static let tabBarToCardSpacing: CGFloat = s4

    /// Bottom padding inside the expanded card below tab content.
    public static let expandedBottomPadding: CGFloat = s8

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

    public static let innerCardPadding: CGFloat = s8
    public static let innerCardMinimumRadius: CGFloat = 10
    public static let tabBarCornerPadding: CGFloat = 4

    /// Concentric 4pt-scale corner radii: outer (24) - 8 = 16, inner card (16) - 8 = 8, thumbnail (8) - 4 = 4.
    public static let innerCardRadius: CGFloat = concentricRadius(outer: expandedOuterRadius, inset: innerCardPadding)
    public static let nestedControlRadius: CGFloat = concentricRadius(outer: innerCardRadius, inset: s8, minimum: 4)
    public static let nestedThumbnailRadius: CGFloat = concentricRadius(outer: nestedControlRadius, inset: s4, minimum: 4)

    // MARK: - Unified Module Page Template Constants (4pt Scale)
    public static let moduleHorizontalPadding: CGFloat = s8
    public static let moduleTopPadding: CGFloat = s8
    public static let moduleBottomPadding: CGFloat = s8
    public static let moduleToolbarHeight: CGFloat = 36
    public static let moduleToolbarContentSpacing: CGFloat = s8
    public static let toolbarButtonHeight: CGFloat = 26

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

    // MARK: - Module Accent Colors
    public static let shelfMint = Color(red: 0.22, green: 0.84, blue: 0.62)
    public static let focusAmber = Color(red: 0.96, green: 0.72, blue: 0.25)
    public static let devBlue = Color(red: 0.38, green: 0.65, blue: 0.98)
    public static let mediaPurple = Color(red: 0.69, green: 0.50, blue: 0.98)
    public static let toolsCyan = Color(red: 0.42, green: 0.80, blue: 0.90)
    public static let errorRed = Color.red

    // MARK: - Notch-Unified Pure Black Outer Shell & Subtle Dark-Neutral Inner Surfaces
    /// Solid pitch-black outer shell seamlessly merging with the physical MacBook notch & menu bar.
    public static let notchSurfaceFill: Color = .black

    public static func clampedSmokeIntensity(_ value: Double) -> Double {
        min(0.75, max(0.25, value))
    }

    /// Legacy compatibility helper retained for non-shell utilities.
    public static func glassSmokeNSColor(
        smokeIntensity: Double,
        increaseContrast: Bool
    ) -> NSColor {
        let base = clampedSmokeIntensity(smokeIntensity)
        let alpha = min(0.76, max(0.26, base + (increaseContrast ? 0.12 : 0.0)))
        return NSColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: alpha)
    }

    /// Legacy compatibility helper retained for non-shell utilities.
    public static func visualEffectTint(
        smokeIntensity: Double,
        increaseContrast: Bool
    ) -> Color {
        let base = clampedSmokeIntensity(smokeIntensity)
        let alpha = min(0.76, max(0.30, base * 0.94 + (increaseContrast ? 0.14 : 0.0)))
        return Color(red: 0.08, green: 0.09, blue: 0.12).opacity(alpha)
    }

    /// Solid black fallback used for accessibility consistency with the notch-merged shell.
    public static func reduceTransparencyFill(increaseContrast: Bool) -> Color {
        .black
    }

    /// Subtle dark-neutral inner info card fill on pure black.
    public static func innerCardFill(increaseContrast: Bool) -> Color {
        Color.white.opacity(increaseContrast ? 0.11 : 0.06)
    }

    public static func innerCardStroke(increaseContrast: Bool) -> Color {
        Color.white.opacity(increaseContrast ? 0.30 : 0.0)
    }

    /// Borderless tonal surface for list rows and grid tiles inside the inner card.
    public static func rowSurfaceFill(increaseContrast: Bool, isHovered: Bool = false) -> Color {
        if increaseContrast {
            return Color.white.opacity(isHovered ? 0.14 : 0.10)
        }
        return Color.white.opacity(isHovered ? 0.095 : 0.055)
    }

    /// Subtle dark-neutral surface for toolbar controls, inputs, and secondary buttons on pure black.
    public static func controlSurfaceFill(increaseContrast: Bool) -> Color {
        Color.white.opacity(increaseContrast ? 0.15 : 0.085)
    }

    public static func controlSurfaceStroke(increaseContrast: Bool) -> Color {
        Color.white.opacity(increaseContrast ? 0.30 : 0.0)
    }

    /// Subtle rim highlight around the outer black silhouette.
    /// On notched displays, the top seam is completely clear so the island melts seamlessly into the hardware notch.
    public static func rimGradient(isNotched: Bool = true, increaseContrast: Bool) -> LinearGradient {
        if isNotched {
            let sideAlpha = increaseContrast ? 0.32 : 0.09
            let bottomAlpha = increaseContrast ? 0.38 : 0.11
            return LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.14),
                    .init(color: Color.white.opacity(sideAlpha), location: 0.55),
                    .init(color: Color.white.opacity(bottomAlpha), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    Color.white.opacity(increaseContrast ? 0.42 : 0.15),
                    Color.white.opacity(increaseContrast ? 0.30 : 0.10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    public static func rimLineWidth(increaseContrast: Bool) -> CGFloat {
        increaseContrast ? 1.0 : 0.65
    }

    // MARK: - Foreground Text Hierarchy
    public static let primaryText = Color.white.opacity(0.95)
    public static let secondaryText = Color.white.opacity(0.66)
    public static let tertiaryText = Color.white.opacity(0.48)

    // MARK: - Typography (default 13pt, min 10pt, no UltraLight/Thin/Light)
    public static let bodyFont = Font.system(size: 13, weight: .regular)
    public static let bodyLineSpacing: CGFloat = 3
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

/// Fixed-height (`26pt`) borderless dark-neutral toolbar button style shared across all tabs so left-aligned
/// action buttons (`+ ファイルを追加`, `+ PDF・画像を追加`, `+ 画像を追加`, etc.) align to the exact pixel.
public struct PocketToolbarButtonStyle: ButtonStyle {
    public let accent: Color?
    public let increaseContrast: Bool

    public init(accent: Color? = nil, increaseContrast: Bool = false) {
        self.accent = accent
        self.increaseContrast = increaseContrast
    }

    public func makeBody(configuration: Configuration) -> some View {
        PocketToolbarButtonBody(
            configuration: configuration,
            accent: accent,
            increaseContrast: increaseContrast
        )
    }
}

private struct PocketToolbarButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    let configuration: ButtonStyle.Configuration
    let accent: Color?
    let increaseContrast: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
        let fillColor: Color = {
            if !isEnabled {
                return Color.white.opacity(0.035)
            }
            if let accent {
                let alpha = configuration.isPressed ? 0.32 : (isHovered ? 0.24 : 0.18)
                return accent.opacity(alpha)
            }
            if increaseContrast {
                return Color.white.opacity(configuration.isPressed ? 0.24 : (isHovered ? 0.19 : 0.15))
            }
            return Color.white.opacity(configuration.isPressed ? 0.17 : (isHovered ? 0.13 : 0.085))
        }()

        configuration.label
            .font(DesignTokens.captionFont)
            .foregroundStyle(isEnabled ? DesignTokens.primaryText : DesignTokens.tertiaryText)
            .padding(.horizontal, DesignTokens.s8)
            .frame(height: DesignTokens.toolbarButtonHeight)
            .background(shape.fill(fillColor))
            .overlay(
                Group {
                    if increaseContrast {
                        shape.strokeBorder(
                            isEnabled ? (accent?.opacity(0.55) ?? Color.white.opacity(0.28)) : Color.white.opacity(0.10),
                            lineWidth: 0.75
                        )
                    }
                }
            )
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: configuration.isPressed)
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
            .contentShape(shape)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

/// High-legibility tinted borderless primary action button tuned for pitch-black surfaces.
public struct PocketAccentButtonStyle: ButtonStyle {
    public let accent: Color
    public let compact: Bool
    public let increaseContrast: Bool

    public init(accent: Color = DesignTokens.toolsCyan, compact: Bool = false, increaseContrast: Bool = false) {
        self.accent = accent
        self.compact = compact
        self.increaseContrast = increaseContrast
    }

    public func makeBody(configuration: Configuration) -> some View {
        PocketAccentButtonBody(
            configuration: configuration,
            accent: accent,
            compact: compact,
            increaseContrast: increaseContrast
        )
    }
}

private struct PocketAccentButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    let configuration: ButtonStyle.Configuration
    let accent: Color
    let compact: Bool
    let increaseContrast: Bool

    var body: some View {
        let targetHeight: CGFloat = compact ? 24 : DesignTokens.toolbarButtonHeight
        let shape = RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
        let fillAlpha = configuration.isPressed ? 0.38 : (isHovered ? 0.30 : 0.24)
        configuration.label
            .font(compact ? DesignTokens.microFont : DesignTokens.captionFont)
            .foregroundStyle(isEnabled ? DesignTokens.primaryText : DesignTokens.tertiaryText)
            .padding(.horizontal, compact ? DesignTokens.s8 : DesignTokens.s12)
            .frame(height: targetHeight)
            .background(
                shape.fill(isEnabled ? accent.opacity(fillAlpha) : Color.white.opacity(0.05))
            )
            .overlay(
                Group {
                    if increaseContrast {
                        shape.strokeBorder(
                            isEnabled ? accent.opacity(0.60) : Color.white.opacity(0.12),
                            lineWidth: 0.75
                        )
                    }
                }
            )
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: configuration.isPressed)
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
            .contentShape(shape)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

/// Lightweight borderless row action button (`コピー`, `原文コピー`, `訳文コピー`).
/// Quiet at rest; gently emphasizes background and foreground contrast on hover or press.
public struct PocketQuietRowButtonStyle: ButtonStyle {
    public let increaseContrast: Bool

    public init(increaseContrast: Bool = false) {
        self.increaseContrast = increaseContrast
    }

    public func makeBody(configuration: Configuration) -> some View {
        PocketQuietRowButtonBody(configuration: configuration, increaseContrast: increaseContrast)
    }
}

private struct PocketQuietRowButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    let configuration: ButtonStyle.Configuration
    let increaseContrast: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let fill: Color = {
            if !isEnabled { return .clear }
            if configuration.isPressed { return Color.white.opacity(0.18) }
            if isHovered { return Color.white.opacity(increaseContrast ? 0.18 : 0.12) }
            return increaseContrast ? Color.white.opacity(0.06) : .clear
        }()
        let textStyle: Color = {
            if !isEnabled { return DesignTokens.tertiaryText }
            return (isHovered || configuration.isPressed) ? DesignTokens.primaryText : DesignTokens.secondaryText
        }()

        configuration.label
            .font(DesignTokens.microFont)
            .foregroundStyle(textStyle)
            .padding(.horizontal, DesignTokens.s8)
            .frame(height: 22)
            .background(shape.fill(fill))
            .overlay(
                Group {
                    if increaseContrast && isEnabled {
                        shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.65)
                    }
                }
            )
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: configuration.isPressed)
            .contentShape(shape)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

/// Tonal input field container that remains borderless at rest and shows a crisp accent stroke
/// only when actively focused or when Increase Contrast accessibility mode is enabled.
public struct PocketInputSurfaceModifier: ViewModifier {
    public let isFocused: Bool
    public let accent: Color
    public let increaseContrast: Bool
    public let reduceMotion: Bool
    public let cornerRadius: CGFloat

    public init(
        isFocused: Bool,
        accent: Color = DesignTokens.toolsCyan,
        increaseContrast: Bool = false,
        reduceMotion: Bool = false,
        cornerRadius: CGFloat = DesignTokens.nestedControlRadius
    ) {
        self.isFocused = isFocused
        self.accent = accent
        self.increaseContrast = increaseContrast
        self.reduceMotion = reduceMotion
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(shape.fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast)))
            .overlay(
                Group {
                    if isFocused {
                        shape.strokeBorder(accent.opacity(0.55), lineWidth: 1.0)
                    } else if increaseContrast {
                        shape.strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75)
                    }
                }
            )
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isFocused)
    }
}

public extension View {
    func pocketInputSurface(
        isFocused: Bool,
        accent: Color = DesignTokens.toolsCyan,
        increaseContrast: Bool = false,
        reduceMotion: Bool = false,
        cornerRadius: CGFloat = DesignTokens.nestedControlRadius
    ) -> some View {
        modifier(
            PocketInputSurfaceModifier(
                isFocused: isFocused,
                accent: accent,
                increaseContrast: increaseContrast,
                reduceMotion: reduceMotion,
                cornerRadius: cornerRadius
            )
        )
    }
}
