import MacNoPocketCore
import SwiftUI

/// Crafted compact Media card plugged into Tab 1 (`ポケット`) center slot.
public struct PocketMediaCardView: View {
    @Bindable public var store: MediaStore
    public let increaseContrast: Bool
    public let reduceMotion: Bool
    public let onOpenMediaTab: () -> Void
    public let onFeedback: () -> Void

    public init(
        store: MediaStore,
        increaseContrast: Bool,
        reduceMotion: Bool,
        onOpenMediaTab: @escaping () -> Void,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.increaseContrast = increaseContrast
        self.reduceMotion = reduceMotion
        self.onOpenMediaTab = onOpenMediaTab
        self.onFeedback = onFeedback
    }

    public var body: some View {
        let palette = store.palette

        ZStack {
            // Subtle ambient album glow behind the card contents
            if store.track != nil {
                RadialGradient(
                    colors: [
                        palette.glow.opacity(0.22),
                        palette.secondary.opacity(0.08),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 4,
                    endRadius: 110
                )
                .allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(store.track?.source.badgeAccent ?? DesignTokens.mediaPurple)
                        .frame(width: 5, height: 5)
                    Text(store.track?.source.shortName ?? "音楽")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                    Spacer(minLength: 0)
                    if let track = store.track {
                        MediaLiveEqualizerView(
                            isPlaying: track.isPlaying,
                            palette: palette,
                            reduceMotion: reduceMotion,
                            barCount: 4,
                            maxHeight: 11
                        )
                    }
                }

                if let track = store.track {
                    connectedBody(track: track, palette: palette)
                } else {
                    disconnectedBody
                }
            }
            .padding(DesignTokens.s8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .concentricCardSurface(increaseContrast: increaseContrast)
        .clipShape(
            RoundedRectangle(
                cornerRadius: DesignTokens.concentricRadius(
                    outer: DesignTokens.expandedOuterRadius,
                    inset: DesignTokens.innerCardPadding
                ),
                style: .continuous
            )
        )
    }

    private func connectedBody(track: MediaTrackSnapshot, palette: MediaPalette) -> some View {
        VStack(spacing: 6) {
            Button(action: onOpenMediaTab) {
                HStack(spacing: 8) {
                    MediaArtworkView(
                        track: track,
                        palette: palette,
                        size: 38,
                        showVinylDisc: false,
                        reduceMotion: reduceMotion
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(DesignTokens.primaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(track.artist.isEmpty ? track.source.displayName : track.artist)
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("音楽タブで詳細コントロールを開く")

            // Slim glowing progress bar
            GeometryReader { proxy in
                let fraction = track.progressFraction()
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [palette.primary, palette.secondary],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(4, proxy.size.width * fraction))
                }
            }
            .frame(height: 3)

            Spacer(minLength: 0)

            // Tactile mini glass transport bar
            HStack(spacing: 10) {
                miniTransportButton(systemImage: "backward.fill", label: "前の曲") {
                    Task {
                        await store.previousTrack()
                        onFeedback()
                    }
                }

                Button {
                    Task {
                        await store.togglePlayPause()
                        onFeedback()
                    }
                } label: {
                    Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignTokens.primaryText)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(palette.primary.opacity(0.32))
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(palette.primary.opacity(0.65), lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(track.isPlaying ? "一時停止" : "再生")

                miniTransportButton(systemImage: "forward.fill", label: "次の曲") {
                    Task {
                        await store.nextTrack()
                        onFeedback()
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var disconnectedBody: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            MediaArtworkView(
                track: nil,
                palette: .defaultPurple,
                size: 36,
                showVinylDisc: false,
                reduceMotion: reduceMotion
            )
            Text(store.connectionState == .automationDenied ? "権限未許可" : "未接続")
                .font(DesignTokens.captionFont)
                .foregroundStyle(DesignTokens.primaryText)
            Button(store.connectionState == .automationDenied ? "詳細を確認" : "接続する") {
                if store.connectionState == .automationDenied {
                    onOpenMediaTab()
                } else {
                    Task {
                        await store.connectAndRefresh()
                        onFeedback()
                    }
                }
            }
            .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.mediaPurple, compact: true))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func miniTransportButton(
        systemImage: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.secondaryText)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.white.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
