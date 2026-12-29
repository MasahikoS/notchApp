import MacNoPocketCore
import SwiftUI

/// Showcase Dynamic Island Media Player for Tab 3 (`音楽`).
/// Features ambient album-color glow, peeking vinyl sleeve artwork, live low-overhead equalizer,
/// interactive custom glowing scrubber, tactile glass transport buttons, and CoreAudio output/volume routing.
public struct MediaModuleView: View {
    @Bindable public var store: MediaStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let reduceMotion: Bool
    public let onFeedback: () -> Void

    @State private var scrubFraction: Double?
    @State private var isHoveringScrubber: Bool = false

    public init(
        store: MediaStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        reduceMotion: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.reduceMotion = reduceMotion
        self.onFeedback = onFeedback
    }

    public var body: some View {
        let palette = store.palette

        ZStack {
            // Layered ambient album glow (keeps foreground legibility >= 4.5:1)
            RadialGradient(
                colors: [
                    palette.glow.opacity(store.track != nil ? 0.24 : 0.10),
                    palette.secondary.opacity(store.track != nil ? 0.10 : 0.04),
                    Color.clear
                ],
                center: UnitPoint(x: 0.18, y: 0.35),
                startRadius: 8,
                endRadius: 260
            )
            .allowsHitTesting(false)

            Group {
                if let track = store.track {
                    activePlayerView(track: track, palette: palette)
                } else {
                    emptyOrPermissionView
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear {
            store.refreshOutputDevices()
            if store.hasUserRequestedConnection {
                Task { await store.refreshNow() }
            }
        }
        .onDisappear {
            if store.isScrubbing {
                store.isScrubbing = false
                scrubFraction = nil
            }
        }
    }

    private func activePlayerView(track: MediaTrackSnapshot, palette: MediaPalette) -> some View {
        let isLiveActive = shellState.isExpanded && track.isPlaying

        return HStack(spacing: DesignTokens.s16) {
            // Left: Uncropped square album artwork with subtle peeking vinyl disc & source badge
            VStack(spacing: DesignTokens.s8) {
                MediaArtworkView(
                    track: track,
                    palette: palette,
                    size: 96,
                    showVinylDisc: true,
                    reduceMotion: reduceMotion
                )

                HStack(spacing: DesignTokens.s4) {
                    Circle()
                        .fill(track.source.badgeAccent)
                        .frame(width: 5, height: 5)
                    Text(track.source.displayName)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                .padding(.horizontal, DesignTokens.s8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.07))
                )
            }

            // Right: Track metadata, live equalizer, live scrubber, transport & audio output
            VStack(alignment: .leading, spacing: DesignTokens.s8) {
                HStack(alignment: .top, spacing: DesignTokens.s8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(DesignTokens.primaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        HStack(spacing: DesignTokens.s4) {
                            Text(track.artist.isEmpty ? "不明なアーティスト" : track.artist)
                                .font(DesignTokens.captionFont)
                                .foregroundStyle(DesignTokens.secondaryText)
                                .lineLimit(1)
                            if !track.album.isEmpty {
                                Text("— \(track.album)")
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.tertiaryText)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: DesignTokens.s4)

                    MediaLiveEqualizerView(
                        isPlaying: isLiveActive,
                        palette: palette,
                        reduceMotion: reduceMotion,
                        barCount: 6,
                        maxHeight: 16
                    )
                    .padding(.top, 2)
                }

                // Hover-independent live scrubber (stops completely while collapsed or paused)
                scrubberSection(track: track, palette: palette)

                Spacer(minLength: 0)

                // Bottom control deck: Output selector | Glass Transport | Volume
                HStack(spacing: DesignTokens.s8) {
                    outputDeviceMenu
                        .frame(maxWidth: 136, alignment: .leading)

                    Spacer(minLength: 0)

                    HStack(spacing: DesignTokens.s12) {
                        transportButton(systemImage: "backward.fill", size: 28, label: "前の曲") {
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
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                palette.primary.opacity(0.48),
                                                palette.secondary.opacity(0.36)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                Circle()
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.55), palette.primary.opacity(0.50)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 0.9
                                    )
                                Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(DesignTokens.primaryText)
                                    .offset(x: track.isPlaying ? 0 : 1)
                            }
                            .frame(width: 36, height: 36)
                            .shadow(color: palette.glow.opacity(track.isPlaying ? 0.42 : 0.16), radius: 8, y: 2)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(track.isPlaying ? "一時停止" : "再生")

                        transportButton(systemImage: "forward.fill", size: 28, label: "次の曲") {
                            Task {
                                await store.nextTrack()
                                onFeedback()
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    compactVolumeControl
                        .frame(maxWidth: 112, alignment: .trailing)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, DesignTokens.s16)
        .padding(.vertical, DesignTokens.s12)
    }

    @ViewBuilder
    private func scrubberSection(track: MediaTrackSnapshot, palette: MediaPalette) -> some View {
        // Live 0.5s tick ONLY while expanded + playing + NOT actively scrubbing.
        if shellState.isExpanded && track.isPlaying && scrubFraction == nil {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                scrubberBody(track: track, palette: palette, now: context.date)
            }
        } else {
            scrubberBody(track: track, palette: palette, now: track.sampledAt)
        }
    }

    private func scrubberBody(track: MediaTrackSnapshot, palette: MediaPalette, now: Date) -> some View {
        let liveFraction = scrubFraction ?? track.progressFraction(at: now)
        let currentSec = track.duration > 0 ? liveFraction * track.duration : track.position
        let remainingSec = max(0, track.duration - currentSec)

        return VStack(spacing: DesignTokens.s4) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let barHeight: CGFloat = (isHoveringScrubber || scrubFraction != nil) ? 6 : 4
                let knobDiameter: CGFloat = (isHoveringScrubber || scrubFraction != nil) ? 11 : 7
                let clamped = min(1, max(0, liveFraction))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(increaseContrast ? 0.22 : 0.14))
                        .frame(height: barHeight)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [palette.primary, palette.secondary],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(barHeight, width * clamped), height: barHeight)
                        .shadow(color: palette.glow.opacity(0.45), radius: 4, y: 0)

                    Circle()
                        .fill(Color.white)
                        .frame(width: knobDiameter, height: knobDiameter)
                        .shadow(color: palette.glow.opacity(0.75), radius: 4)
                        .offset(x: max(0, min(width - knobDiameter, width * clamped - knobDiameter / 2)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .onHover { hovering in
                    withAnimation(MotionTokens.micro(reduceMotion: reduceMotion)) {
                        isHoveringScrubber = hovering
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard track.duration > 0 else { return }
                            store.isScrubbing = true
                            scrubFraction = min(1, max(0, value.location.x / width))
                        }
                        .onEnded { value in
                            guard track.duration > 0 else { return }
                            let finalFrac = min(1, max(0, value.location.x / width))
                            let targetSec = finalFrac * track.duration
                            scrubFraction = nil
                            store.isScrubbing = false
                            Task {
                                await store.seek(to: targetSec)
                                onFeedback()
                            }
                        }
                )
            }
            .frame(height: 14)

            HStack {
                Text(MediaTrackSnapshot.formatTimestamp(currentSec))
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.secondaryText)
                Spacer()
                Text("-\(MediaTrackSnapshot.formatTimestamp(remainingSec))")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
        }
    }

    private var outputDeviceMenu: some View {
        let current = store.currentOutputDevice
        return Menu {
            if store.outputDevices.isEmpty {
                Text("出力先を取得できませんでした")
            } else {
                ForEach(store.outputDevices) { device in
                    Button {
                        store.selectOutputDevice(device.id)
                        onFeedback()
                    } label: {
                        HStack {
                            Image(systemName: device.systemImage)
                            Text(device.name)
                            if device.isDefault {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: current?.systemImage ?? "airplayaudio")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(store.palette.primary)
                Text(current?.name ?? "出力先")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.primaryText.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.white.opacity(increaseContrast ? 0.16 : 0.09))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(increaseContrast ? 0.28 : 0.16), lineWidth: 0.65)
        )
        .help("音声出力先を切り替え（CoreAudio 公開 API）")
    }

    @ViewBuilder
    private var compactVolumeControl: some View {
        if let device = store.currentOutputDevice {
            if device.isVolumeSettable, let vol = device.volume {
                HStack(spacing: 5) {
                    Button {
                        store.toggleOutputMute()
                        onFeedback()
                    } label: {
                        Image(systemName: device.isMuted || vol <= 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DesignTokens.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Slider(
                        value: Binding(
                            get: { Double(vol) },
                            set: { store.setOutputVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    .controlSize(.mini)
                    .frame(width: 68)
                }
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "speaker.badge.exclamationmark")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DesignTokens.tertiaryText)
                    Text("音量固定")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.tertiaryText)
                }
                .help(device.nonSettableVolumeReason ?? "この出力先は音量変更に非対応です")
            }
        }
    }

    private func transportButton(
        systemImage: String,
        size: CGFloat,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.primaryText.opacity(0.90))
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.08))
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.6)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var emptyOrPermissionView: some View {
        switch store.connectionState {
        case .automationDenied:
            ModuleStateView(
                state: .permissionDenied,
                title: "音楽アプリへの操作権限（オートメーション）が必要です",
                message: "公開 API（Apple Events）で Apple Music / Spotify を制御するため、システム設定の「オートメーション」で許可してください。",
                systemImage: "lock.shield",
                accentColor: DesignTokens.errorRed,
                settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
            )
        case .error(let detail):
            ModuleStateView(
                state: .error,
                title: "音楽プレイヤーとの連携エラー",
                message: detail,
                systemImage: "exclamationmark.triangle",
                accentColor: DesignTokens.errorRed,
                actionTitle: "再接続"
            ) {
                Task { await store.connectAndRefresh() }
            }
        case .noRunningPlayer:
            HStack(spacing: 16) {
                MediaArtworkView(
                    track: nil,
                    palette: .defaultPurple,
                    size: 74,
                    showVinylDisc: true,
                    reduceMotion: reduceMotion
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("再生中のアプリが見つかりません")
                        .font(DesignTokens.titleFont)
                        .foregroundStyle(DesignTokens.primaryText)
                    Text("Apple Music または Spotify を起動して再生すると操作できます（公開 API のみ使用）。")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Button("Apple Music を開く") {
                            store.openSourceApp(.appleMusic)
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: MediaSourceApp.appleMusic.badgeAccent, compact: true))

                        Button("Spotify を開く") {
                            store.openSourceApp(.spotify)
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: MediaSourceApp.spotify.badgeAccent, compact: true))

                        Button("再読み込み") {
                            Task { await store.connectAndRefresh() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        case .idle, .connected:
            HStack(spacing: 16) {
                MediaArtworkView(
                    track: nil,
                    palette: .defaultPurple,
                    size: 74,
                    showVinylDisc: true,
                    reduceMotion: reduceMotion
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("音楽コントロール（公開 API 連携）")
                        .font(DesignTokens.titleFont)
                        .foregroundStyle(DesignTokens.primaryText)
                    Text("起動時は権限を要求しません。接続すると起動中の Apple Music / Spotify の再生・シーク・出力先切替を行えます。")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Button("Apple Music / Spotify に接続") {
                            Task {
                                await store.connectAndRefresh()
                                onFeedback()
                            }
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.mediaPurple))

                        outputDeviceMenu
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }
}
