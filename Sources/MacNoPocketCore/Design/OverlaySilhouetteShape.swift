import SwiftUI

/// Continuous-curve overlay silhouette shared by SwiftUI clipping, rim strokes,
/// and AppKit click-through hit testing.
public struct OverlaySilhouetteShape: Shape, Sendable {
    public var isNotched: Bool
    public var isExpanded: Bool
    public var notchWidth: CGFloat
    public var notchHeight: CGFloat
    public var shoulderRadius: CGFloat
    public var bottomCornerRadius: CGFloat

    public init(
        isNotched: Bool,
        isExpanded: Bool,
        notchWidth: CGFloat,
        notchHeight: CGFloat,
        shoulderRadius: CGFloat,
        bottomCornerRadius: CGFloat
    ) {
        self.isNotched = isNotched
        self.isExpanded = isExpanded
        self.notchWidth = notchWidth
        self.notchHeight = notchHeight
        self.shoulderRadius = shoulderRadius
        self.bottomCornerRadius = bottomCornerRadius
    }

    public func path(in rect: CGRect) -> Path {
        Path(cgPath(in: rect))
    }

    /// Generates the silhouette path in SwiftUI coordinates (origin top-left, +Y down).
    public func cgPath(in rect: CGRect) -> CGPath {
        guard rect.width > 1, rect.height > 1 else {
            return CGPath(rect: rect, transform: nil)
        }

        if !isNotched {
            let radius = min(bottomCornerRadius, min(rect.width, rect.height) / 2)
            return RoundedRectangle(cornerRadius: radius, style: .continuous)
                .path(in: rect)
                .cgPath
        }

        if isExpanded {
            return expandedNotchedPath(in: rect)
        } else {
            return collapsedNotchedPath(in: rect)
        }
    }

    /// Generates the silhouette path in AppKit coordinates for NSView hit testing.
    public func appKitCGPath(in bounds: CGRect, isFlipped: Bool) -> CGPath {
        let swiftUIPath = cgPath(in: CGRect(origin: .zero, size: bounds.size))
        if isFlipped {
            return swiftUIPath
        }
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height)
        return swiftUIPath.copy(using: &flip) ?? swiftUIPath
    }

    private func collapsedNotchedPath(in rect: CGRect) -> CGPath {
        let w = rect.width
        let h = rect.height
        let ear = min(shoulderRadius, h * 0.45, w * 0.14)
        let botR = min(bottomCornerRadius, h * 0.60, (w - 2 * ear) / 2)

        let path = CGMutablePath()
        // Start at top-left bezel flare
        path.move(to: CGPoint(x: 0, y: 0))
        // Concave upper-left shoulder curving down into the left vertical edge
        path.addCurve(
            to: CGPoint(x: ear, y: ear),
            control1: CGPoint(x: ear * 0.58, y: 0),
            control2: CGPoint(x: ear, y: ear * 0.42)
        )
        // Left edge down to bottom-left corner
        path.addLine(to: CGPoint(x: ear, y: h - botR))
        // Smooth bottom-left corner
        path.addCurve(
            to: CGPoint(x: ear + botR, y: h),
            control1: CGPoint(x: ear, y: h - botR * 0.40),
            control2: CGPoint(x: ear + botR * 0.40, y: h)
        )
        // Bottom edge
        path.addLine(to: CGPoint(x: w - ear - botR, y: h))
        // Smooth bottom-right corner
        path.addCurve(
            to: CGPoint(x: w - ear, y: h - botR),
            control1: CGPoint(x: w - ear - botR * 0.40, y: h),
            control2: CGPoint(x: w - ear, y: h - botR * 0.40)
        )
        // Right edge up to shoulder
        path.addLine(to: CGPoint(x: w - ear, y: ear))
        // Concave upper-right shoulder flaring out to top bezel
        path.addCurve(
            to: CGPoint(x: w, y: 0),
            control1: CGPoint(x: w - ear, y: ear * 0.42),
            control2: CGPoint(x: w - ear * 0.58, y: 0)
        )
        path.closeSubpath()
        return path
    }

    /// Bezel-integrated Dynamic Island expansion silhouette:
    /// Concave top ears smoothly flare from the top bezel down into vertical sides and
    /// concentric bottom corners, allowing tabs and controls to sit flush beside the hardware notch.
    private func expandedNotchedPath(in rect: CGRect) -> CGPath {
        let w = rect.width
        let h = rect.height
        let ear = min(shoulderRadius, max(8, notchHeight * 0.45), w * 0.08)
        let botR = min(bottomCornerRadius, h * 0.40, (w - 2 * ear) / 2)

        let path = CGMutablePath()
        // Start at top-left bezel flare
        path.move(to: CGPoint(x: 0, y: 0))
        // Concave upper-left shoulder curving seamlessly down into left panel edge
        path.addCurve(
            to: CGPoint(x: ear, y: ear),
            control1: CGPoint(x: ear * 0.60, y: 0),
            control2: CGPoint(x: ear, y: ear * 0.40)
        )
        // Left vertical edge down to bottom-left corner
        path.addLine(to: CGPoint(x: ear, y: h - botR))
        // Continuous bottom-left corner
        path.addCurve(
            to: CGPoint(x: ear + botR, y: h),
            control1: CGPoint(x: ear, y: h - botR * 0.40),
            control2: CGPoint(x: ear + botR * 0.40, y: h)
        )
        // Bottom edge
        path.addLine(to: CGPoint(x: w - ear - botR, y: h))
        // Continuous bottom-right corner
        path.addCurve(
            to: CGPoint(x: w - ear, y: h - botR),
            control1: CGPoint(x: w - ear - botR * 0.40, y: h),
            control2: CGPoint(x: w - ear, y: h - botR * 0.40)
        )
        // Right vertical edge up to concave shoulder
        path.addLine(to: CGPoint(x: w - ear, y: ear))
        // Concave upper-right shoulder flaring back out to top bezel
        path.addCurve(
            to: CGPoint(x: w, y: 0),
            control1: CGPoint(x: w - ear, y: ear * 0.40),
            control2: CGPoint(x: w - ear * 0.60, y: 0)
        )
        path.closeSubpath()
        return path
    }
}

/// Applies concentric rounded card styling: uses native ConcentricRectangle on macOS 26+
/// and exact `outer - inset` rounded rectangle math on macOS 14–15.
public struct ConcentricCardModifier: ViewModifier {
    public let outerRadius: CGFloat
    public let inset: CGFloat
    public let increaseContrast: Bool

    public init(
        outerRadius: CGFloat = DesignTokens.expandedOuterRadius,
        inset: CGFloat = DesignTokens.innerCardPadding,
        increaseContrast: Bool
    ) {
        self.outerRadius = outerRadius
        self.inset = inset
        self.increaseContrast = increaseContrast
    }

    public func body(content: Content) -> some View {
        let fallbackRadius = DesignTokens.concentricRadius(outer: outerRadius, inset: inset)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let cardShape = ConcentricRectangle(
                corners: .concentric(minimum: .fixed(DesignTokens.innerCardMinimumRadius)),
                isUniform: true
            )
            content
                .background(
                    cardShape
                        .fill(DesignTokens.innerCardFill(increaseContrast: increaseContrast))
                )
                .overlay(
                    cardShape
                        .stroke(
                            DesignTokens.innerCardStroke(increaseContrast: increaseContrast),
                            lineWidth: (increaseContrast ? 1.0 : 0.65) * 2
                        )
                        .clipShape(cardShape)
                )
        } else {
            fallbackStyled(content: content, radius: fallbackRadius)
        }
        #else
        fallbackStyled(content: content, radius: fallbackRadius)
        #endif
    }

    private func fallbackStyled(content: Content, radius: CGFloat) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background(
                cardShape
                    .fill(DesignTokens.innerCardFill(increaseContrast: increaseContrast))
            )
            .overlay(
                cardShape
                    .strokeBorder(
                        DesignTokens.innerCardStroke(increaseContrast: increaseContrast),
                        lineWidth: increaseContrast ? 1.0 : 0.65
                    )
            )
    }
}

public extension View {
    func concentricCardSurface(
        outerRadius: CGFloat = DesignTokens.expandedOuterRadius,
        inset: CGFloat = DesignTokens.innerCardPadding,
        increaseContrast: Bool
    ) -> some View {
        modifier(
            ConcentricCardModifier(
                outerRadius: outerRadius,
                inset: inset,
                increaseContrast: increaseContrast
            )
        )
    }
}
