import AppKit
import SwiftUI

/// Liquid Glass surface for Macのポケット (Spec §1.1).
///
/// - macOS 26+: AppKit `NSGlassEffectView` so behind-window desktop/work windows
///   genuinely refract through the transparent borderless `NSPanel`.
/// - macOS 14–15: `NSVisualEffectView(blendingMode: .behindWindow, material: .hudWindow)`
///   with dark-smoke tint and specular rim highlight.
/// - Reduce Transparency ON: switches automatically to opaque dark charcoal (never pitch `#000000`).
public struct GlassSurfaceView: View {
    public let silhouette: OverlaySilhouetteShape
    public let nativeCornerRadius: CGFloat
    public let smokeIntensity: Double
    public let preferClearGlassOnTahoe: Bool
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    public let isDragTargeted: Bool

    @Environment(\.accessibilityReduceTransparency) private var envReduceTransparency

    public init(
        silhouette: OverlaySilhouetteShape,
        nativeCornerRadius: CGFloat,
        smokeIntensity: Double,
        preferClearGlassOnTahoe: Bool,
        reduceTransparency: Bool,
        increaseContrast: Bool,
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
        let shouldOpaque = reduceTransparency || envReduceTransparency

        Group {
            if shouldOpaque {
                silhouette
                    .fill(DesignTokens.reduceTransparencyFill(increaseContrast: increaseContrast))
            } else {
                translucentBackdrop
                    .clipShape(silhouette)
            }
        }
        .overlay(
            silhouette
                .stroke(
                    isDragTargeted
                        ? AnyShapeStyle(DesignTokens.shelfMint.opacity(0.85))
                        : AnyShapeStyle(DesignTokens.rimGradient(increaseContrast: increaseContrast)),
                    lineWidth: isDragTargeted ? 1.5 : DesignTokens.rimLineWidth(increaseContrast: increaseContrast)
                )
        )
    }

    @ViewBuilder
    private var translucentBackdrop: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            NativeLiquidGlassBackdropView(
                cornerRadius: silhouette.isNotched ? 0 : nativeCornerRadius,
                smokeIntensity: smokeIntensity,
                preferClear: preferClearGlassOnTahoe,
                increaseContrast: increaseContrast
            )
            .overlay(
                // Subtle optical sheen to echo the design previews without washing out contrast.
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.08),
                        Color.white.opacity(0.01),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            )
        } else {
            legacyVisualEffectBackdrop
        }
        #else
        legacyVisualEffectBackdrop
        #endif
    }

    private var legacyVisualEffectBackdrop: some View {
        ZStack {
            VisualEffectBackdropView(material: .hudWindow)
            DesignTokens.visualEffectTint(
                smokeIntensity: smokeIntensity,
                increaseContrast: increaseContrast
            )
            LinearGradient(
                colors: [
                    Color.white.opacity(0.09),
                    Color.white.opacity(0.02),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .center
            )
        }
        .allowsHitTesting(false)
    }
}

#if compiler(>=6.2)
@available(macOS 26.0, *)
private struct NativeLiquidGlassBackdropView: NSViewRepresentable {
    let cornerRadius: CGFloat
    let smokeIntensity: Double
    let preferClear: Bool
    let increaseContrast: Bool

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.appearance = NSAppearance(named: .darkAqua)
        applyProperties(to: view)
        return view
    }

    func updateNSView(_ nsView: NSGlassEffectView, context: Context) {
        // Disable implicit animations to avoid AppKit/SwiftUI AttributeGraph crashes during live resizing.
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            applyProperties(to: nsView)
        }
    }

    private func applyProperties(to view: NSGlassEffectView) {
        view.style = preferClear ? .clear : .regular
        view.cornerRadius = cornerRadius
        view.tintColor = DesignTokens.glassSmokeNSColor(
            smokeIntensity: smokeIntensity,
            increaseContrast: increaseContrast
        )
    }
}
#endif

private struct VisualEffectBackdropView: NSViewRepresentable {
    let material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = material
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.blendingMode != .behindWindow {
            nsView.blendingMode = .behindWindow
        }
        if nsView.state != .active {
            nsView.state = .active
        }
    }
}

/// Groups top tab bar controls into a single Liquid Glass container on macOS 26+
/// (avoiding excessive glass stacking) and a crisp translucent capsule on macOS 14–15.
public struct GlassControlGroup<Content: View>: View {
    public let reduceTransparency: Bool
    public let increaseContrast: Bool
    private let content: Content

    @Environment(\.accessibilityReduceTransparency) private var envReduceTransparency

    public init(
        reduceTransparency: Bool,
        increaseContrast: Bool,
        @ViewBuilder content: () -> Content
    ) {
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.content = content()
    }

    public var body: some View {
        let shouldOpaque = reduceTransparency || envReduceTransparency
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !shouldOpaque {
            GlassEffectContainer(spacing: DesignTokens.s4) {
                content
                    .padding(.horizontal, DesignTokens.s8)
                    .padding(.vertical, DesignTokens.s4)
                    .glassEffect(
                        .regular.tint(Color.white.opacity(increaseContrast ? 0.14 : 0.06)).interactive(),
                        in: Capsule()
                    )
            }
        } else {
            fallbackCapsule(shouldOpaque: shouldOpaque)
        }
        #else
        fallbackCapsule(shouldOpaque: shouldOpaque)
        #endif
    }

    private func fallbackCapsule(shouldOpaque: Bool) -> some View {
        content
            .padding(.horizontal, DesignTokens.s8)
            .padding(.vertical, DesignTokens.s4)
            .background(
                Capsule()
                    .fill(
                        shouldOpaque
                            ? Color.white.opacity(increaseContrast ? 0.18 : 0.11)
                            : Color.white.opacity(increaseContrast ? 0.14 : 0.07)
                    )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        Color.white.opacity(increaseContrast ? 0.36 : 0.14),
                        lineWidth: increaseContrast ? 1.0 : 0.65
                    )
            )
    }
}
