import SwiftUI

/// Apple Music–style slim capsule slider used across media scrubbing, volume, and quality controls.
/// Displays a thin borderless capsule bar at rest and smoothly reveals the circular thumb only on hover or drag.
public struct PocketSlimSlider: View {
    public let value: Double
    public let range: ClosedRange<Double>
    public let step: Double?
    public let fill: AnyShapeStyle
    public let glowColor: Color?
    public let increaseContrast: Bool
    public let reduceMotion: Bool
    public let accessibilityLabel: String
    public let accessibilityValueText: String?
    public let onChanged: (Double) -> Void
    public let onEnded: ((Double) -> Void)?

    @State private var isHovered: Bool = false
    @State private var isDragging: Bool = false

    public init(
        value: Double,
        range: ClosedRange<Double> = 0...1,
        step: Double? = nil,
        fill: AnyShapeStyle = AnyShapeStyle(Color.white.opacity(0.84)),
        glowColor: Color? = nil,
        increaseContrast: Bool = false,
        reduceMotion: Bool = false,
        accessibilityLabel: String,
        accessibilityValueText: String? = nil,
        onChanged: @escaping (Double) -> Void,
        onEnded: ((Double) -> Void)? = nil
    ) {
        self.value = value
        self.range = range
        self.step = step
        self.fill = fill
        self.glowColor = glowColor
        self.increaseContrast = increaseContrast
        self.reduceMotion = reduceMotion
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityValueText = accessibilityValueText
        self.onChanged = onChanged
        self.onEnded = onEnded
    }

    public var body: some View {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        let clampedFraction = min(1, max(0, (value - range.lowerBound) / span))
        let isActive = isHovered || isDragging
        let barHeight: CGFloat = isActive ? 6 : 4
        let thumbDiameter: CGFloat = 10

        GeometryReader { proxy in
            let width = max(1, proxy.size.width)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(increaseContrast ? 0.22 : 0.14))
                    .frame(height: barHeight)

                Capsule()
                    .fill(fill)
                    .frame(width: max(barHeight, width * clampedFraction), height: barHeight)
                    .shadow(
                        color: glowColor?.opacity(isActive ? 0.45 : 0.22) ?? .clear,
                        radius: 4,
                        y: 0
                    )

                Circle()
                    .fill(Color.white)
                    .frame(width: thumbDiameter, height: thumbDiameter)
                    .shadow(color: (glowColor ?? Color.black).opacity(0.35), radius: 3, y: 1)
                    .opacity(isActive ? 1.0 : 0.0)
                    .scaleEffect(isActive || reduceMotion ? 1.0 : 0.4)
                    .offset(x: max(0, min(width - thumbDiameter, width * clampedFraction - thumbDiameter / 2)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isActive)
            .onHover { hovering in
                isHovered = hovering
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isDragging = true
                        let resolved = resolvedValue(forX: gesture.location.x, width: width)
                        onChanged(resolved)
                    }
                    .onEnded { gesture in
                        let resolved = resolvedValue(forX: gesture.location.x, width: width)
                        isDragging = false
                        if let onEnded {
                            onEnded(resolved)
                        } else {
                            onChanged(resolved)
                        }
                    }
            )
        }
        .frame(height: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValueText ?? "\(Int((clampedFraction * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            let delta = step ?? (span * 0.05)
            switch direction {
            case .increment:
                let next = min(range.upperBound, value + delta)
                onChanged(next)
                onEnded?(next)
            case .decrement:
                let next = max(range.lowerBound, value - delta)
                onChanged(next)
                onEnded?(next)
            @unknown default:
                break
            }
        }
    }

    private func resolvedValue(forX x: CGFloat, width: CGFloat) -> Double {
        let fraction = min(1, max(0, Double(x / width)))
        let raw = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
        guard let step, step > 0 else {
            return min(range.upperBound, max(range.lowerBound, raw))
        }
        let stepped = range.lowerBound + ((raw - range.lowerBound) / step).rounded() * step
        return min(range.upperBound, max(range.lowerBound, stepped))
    }
}
