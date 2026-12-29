import SwiftUI

/// Single source of truth for all animations, stagger delays, and Reduce Motion fallbacks.
/// Strictly prohibits scattered hardcoded durations/springs across feature views.
public enum MotionTokens {
    /// Simple fade used across all transitions when `accessibilityReduceMotion` is enabled.
    public static let reduceMotionFade: Animation = .easeInOut(duration: 0.15)

    /// Delay after outer glass starts expanding before inner content fades in (0.06s).
    public static let contentRevealDelay: Duration = .milliseconds(60)

    /// Delay after inner content starts fading out before outer glass shrinks back into the notch (0.07s).
    public static let shellCollapseDelay: Duration = .milliseconds(70)

    /// Outer shell expansion: crisp initial motion with restrained bounce.
    public static func expand(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .spring(response: 0.30, dampingFraction: 0.86)
    }

    /// Outer shell collapse: slightly faster settle than expansion.
    public static func collapse(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .spring(response: 0.22, dampingFraction: 0.92)
    }

    /// Sliding active tab pill (`matchedGeometryEffect`).
    public static func tabSwitch(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .spring(response: 0.26, dampingFraction: 0.88)
    }

    /// Content reveal fade-in after the outer shell starts expanding.
    public static func contentFadeIn(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? reduceMotionFade
            : .easeOut(duration: 0.16)
    }

    /// Content hide fade-out just before the outer shell starts collapsing.
    public static func contentFadeOut(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? .easeInOut(duration: 0.12)
            : .easeOut(duration: 0.08)
    }

    /// Subtle micro-interaction for hover, press, and reorder feedback.
    public static func micro(reduceMotion: Bool) -> Animation {
        reduceMotion
            ? .easeInOut(duration: 0.10)
            : .easeOut(duration: 0.12)
    }
}
