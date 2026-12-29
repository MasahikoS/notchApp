import SwiftUI

/// Single source of truth for all animations, stagger delays, and Reduce Motion fallbacks.
/// Strictly prohibits scattered hardcoded durations/springs across feature views.
public enum MotionTokens {
    /// Simple fade used across all transitions when `accessibilityReduceMotion` is enabled.
    public static let reduceMotionFade: Animation = .easeInOut(duration: 0.15)

    /// Delay after outer black silhouette starts morphing before inner content reveals (0.06s).
    public static let contentRevealDelay: Duration = .milliseconds(60)

    /// Delay after inner content starts dissolving (0.09s) before outer silhouette retracts (0.08s).
    public static let shellCollapseDelay: Duration = .milliseconds(80)

    /// Delay after collapse spring starts before hiding the black shell at rest (0.28s).
    public static let shellHideAfterCollapseDelay: Duration = .milliseconds(280)

    /// Outer Dynamic Island expansion: brisk morph with subtle 1–2% overshoot settle.
    public static func expand(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .spring(response: 0.36, dampingFraction: 0.78)
    }

    /// Outer Dynamic Island collapse: tighter, faster retraction back into the hardware notch.
    public static func collapse(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .spring(response: 0.24, dampingFraction: 0.90)
    }

    /// Sliding active tab pill (`matchedGeometryEffect`).
    public static func tabSwitch(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .spring(response: 0.26, dampingFraction: 0.88)
    }

    /// Content reveal fade/scale/deblur after the outer shell starts expanding.
    public static func contentFadeIn(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .easeOut(duration: 0.18)
    }

    /// Content dissolve fade/blur just before the outer shell retracts into the notch.
    public static func contentFadeOut(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .easeOut(duration: 0.09)
    }

    /// Subtle micro-interaction for hover, press, view-mode switches, and reorder feedback.
    public static func micro(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? .easeInOut(duration: 0.10)
            : .easeOut(duration: 0.12)
    }
}
