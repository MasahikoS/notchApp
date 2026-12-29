import SwiftUI

/// Notch-unified solid black outer surface for the Macのポケット Dynamic Island.
///
/// Merges seamlessly with the physical MacBook hardware notch and black menu bar (`Color.black`).
/// On notched displays, the outer hairline rim fades to `.clear` along the top edge so the notch
/// seam disappears completely while keeping a subtle edge along the lower curve over dark apps.
public struct GlassSurfaceView: View {
    public let silhouette: OverlaySilhouetteShape
    public let nativeCornerRadius: CGFloat
    public let smokeIntensity: Double
    public let preferClearGlassOnTahoe: Bool
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    public let isDragTargeted: Bool

    public init(
        silhouette: OverlaySilhouetteShape,
        nativeCornerRadius: CGFloat = DesignTokens.expandedOuterRadius,
        smokeIntensity: Double = 0.56,
        preferClearGlassOnTahoe: Bool = false,
        reduceTransparency: Bool = false,
        increaseContrast: Bool = false,
        isDragTargeted: Bool = false
    ) {
        self.silhouette = silhouette
        self.nativeCornerRadius = nativeCornerRadius
        self.smokeIntensity = smokeIntensity
        self.preferClearGlassOnTahoe = preferClearGlassOnTahoe
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.isDragTargeted = isDragTargeted
    }

    public var body: some View {
        silhouette
            .fill(DesignTokens.notchSurfaceFill)
            .overlay(
                silhouette
                    .stroke(
                        isDragTargeted
                            ? AnyShapeStyle(DesignTokens.shelfMint.opacity(0.85))
                            : AnyShapeStyle(
                                DesignTokens.rimGradient(
                                    isNotched: silhouette.isNotched,
                                    increaseContrast: increaseContrast
                                )
                            ),
                        lineWidth: isDragTargeted ? 1.5 : DesignTokens.rimLineWidth(increaseContrast: increaseContrast)
                    )
            )
    }
}

/// Groups tab bar or floating controls in a subtle dark-neutral capsule tuned for pure black surfaces.
public struct GlassControlGroup<Content: View>: View {
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    private let content: Content

    public init(
        reduceTransparency: Bool = false,
        increaseContrast: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, DesignTokens.s8)
            .padding(.vertical, DesignTokens.s4)
            .background(
                Capsule()
                    .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
            )
            .overlay(
                Group {
                    if increaseContrast {
                        Capsule()
                            .strokeBorder(
                                DesignTokens.controlSurfaceStroke(increaseContrast: true),
                                lineWidth: 1.0
                            )
                    }
                }
            )
    }
}
