import AppKit
import MacNoPocketCore
import SwiftUI

/// Crafted album artwork view with concentric glass rim, subtle depth shadow,
/// deterministic rich sleeve fallback when artwork bytes are unavailable,
/// and an optional peeking dark vinyl disc during playback.
public struct MediaArtworkView: View {
    public let track: MediaTrackSnapshot?
    public let palette: MediaPalette
    public let size: CGFloat
    public let showVinylDisc: Bool
    public let reduceMotion: Bool

    public init(
        track: MediaTrackSnapshot?,
        palette: MediaPalette,
        size: CGFloat,
        showVinylDisc: Bool = false,
        reduceMotion: Bool = false
    ) {
        self.track = track
        self.palette = palette
        self.size = size
        self.showVinylDisc = showVinylDisc
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        let cornerRadius = max(10, size * 0.18)
        let isPlaying = track?.isPlaying == true

        ZStack(alignment: .leading) {
            if showVinylDisc {
                vinylDisc
                    .offset(x: isPlaying ? size * 0.28 : size * 0.08)
                    .opacity(isPlaying ? 0.96 : 0.45)
                    .animation(
                        reduceMotion ? .easeInOut(duration: 0.15) : .spring(duration: 0.42, bounce: 0.16),
                        value: isPlaying
                    )
            }

            sleeveContent(cornerRadius: cornerRadius)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.36),
                                    Color.white.opacity(0.10),
                                    palette.primary.opacity(0.32)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.85
                        )
                )
                .shadow(color: palette.glow.opacity(isPlaying ? 0.34 : 0.14), radius: isPlaying ? 12 : 6, y: 4)
        }
        .frame(width: showVinylDisc ? size * 1.28 : size, height: size, alignment: .leading)
    }

    @ViewBuilder
    private func sleeveContent(cornerRadius: CGFloat) -> some View {
        if let data = track?.artworkPNGData, let nsImage = NSImage(data: data) {
            Image(nsImage: nsImage)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [
                        palette.primary.opacity(0.92),
                        palette.secondary.opacity(0.86),
                        Color(red: 0.09, green: 0.10, blue: 0.15)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Soft glass light orb inside the sleeve
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white.opacity(0.32), Color.clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: size * 0.52
                        )
                    )
                    .frame(width: size * 0.9, height: size * 0.9)
                    .offset(x: -size * 0.24, y: -size * 0.24)

                // Subtle concentric record-sleeve rings
                Circle()
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7)
                    .frame(width: size * 0.68, height: size * 0.68)

                Circle()
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7)
                    .frame(width: size * 0.46, height: size * 0.46)

                Image(systemName: track?.source.systemImage ?? "music.note")
                    .font(.system(size: size * 0.30, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .shadow(color: Color.black.opacity(0.28), radius: 4, y: 2)
            }
        }
    }

    private var vinylDisc: some View {
        let discSize = size * 0.88
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.16, green: 0.17, blue: 0.22),
                            Color(red: 0.07, green: 0.08, blue: 0.11),
                            Color(red: 0.13, green: 0.14, blue: 0.18)
                        ],
                        center: .center,
                        startRadius: discSize * 0.10,
                        endRadius: discSize * 0.50
                    )
                )
            // Subtle vinyl grooves
            Circle()
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6)
                .frame(width: discSize * 0.84, height: discSize * 0.84)
            Circle()
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
                .frame(width: discSize * 0.68, height: discSize * 0.68)
            Circle()
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
                .frame(width: discSize * 0.52, height: discSize * 0.52)

            // Center colored label & spindle hole
            Circle()
                .fill(
                    LinearGradient(
                        colors: [palette.primary, palette.secondary],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: discSize * 0.32, height: discSize * 0.32)
            Circle()
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                .frame(width: discSize * 0.09, height: discSize * 0.09)
        }
        .frame(width: discSize, height: discSize)
        .overlay(
            Circle()
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.65)
        )
        .accessibilityHidden(true)
    }
}

/// Low-overhead animated equalizer bars active ONLY while expanded + playing + Reduce Motion OFF.
/// Completely static (zero timers) when paused, collapsed, or Reduce Motion is enabled.
public struct MediaLiveEqualizerView: View {
    public let isPlaying: Bool
    public let palette: MediaPalette
    public let reduceMotion: Bool
    public let barCount: Int
    public let maxHeight: CGFloat

    public init(
        isPlaying: Bool,
        palette: MediaPalette,
        reduceMotion: Bool,
        barCount: Int = 5,
        maxHeight: CGFloat = 15
    ) {
        self.isPlaying = isPlaying
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.barCount = barCount
        self.maxHeight = maxHeight
    }

    public var body: some View {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        if isPlaying && !reduceMotion && !lowPower {
            TimelineView(.periodic(from: .now, by: 0.20)) { context in
                bars(phase: context.date.timeIntervalSinceReferenceDate)
            }
        } else {
            bars(phase: nil)
        }
    }

    private func bars(phase: TimeInterval?) -> some View {
        HStack(alignment: .center, spacing: 2.2) {
            ForEach(0..<barCount, id: \.self) { index in
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [palette.primary, palette.secondary],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: 2.4, height: barHeight(for: index, phase: phase))
                    .opacity(isPlaying ? 0.95 : 0.45)
            }
        }
        .frame(height: maxHeight)
        .accessibilityHidden(true)
    }

    private func barHeight(for index: Int, phase: TimeInterval?) -> CGFloat {
        let baseWeights: [Double] = [0.46, 0.88, 0.66, 0.96, 0.54, 0.78, 0.42]
        let weight: Double
        if let phase {
            let speed = 3.6 + Double(index) * 0.75
            let offset = Double(index) * 1.15
            let wave = 0.5 + 0.5 * sin(phase * speed + offset)
            weight = 0.24 + 0.76 * wave
        } else {
            weight = isPlaying ? baseWeights[index % baseWeights.count] : 0.26
        }
        return max(3.5, maxHeight * CGFloat(weight))
    }
}
