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
    @State private var hoveredTransport: String?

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
            // Subtle ambient album glow anchored behind the sleeve
            RadialGradient(
                colors: [
                    palette.glow.opacity(store.track != nil ? 0.20 : 0.08),
                    palette.secondary.opacity(store.track != nil ? 0.08 : 0.03),
                    Color.clear
                ],
                center: UnitPoint(x: 0.16, y: 0.44),
                startRadius: 8,
                endRadius: 250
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

        return HStack(alignment: .center, spacing: DesignTokens.s16) {
            // Left: Uncropped 116x116 square album artwork with subtle peeking vinyl disc & source badge
            VStack(spacing: DesignTokens.s8) {
                MediaArtworkView(
                    track: track,
                    palette: palette,
                    size: 116,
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
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.06))
                )
            }

            // Right: Balanced stack aligned to the artwork height without dead vertical gaps
            VStack(alignment: .leading, spacing: DesignTokens.s8) {
                // 1. Track title, artist/album, and playing-only subtle equalizer
                HStack(alignment: .center, spacing: DesignTokens.s8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 15, weight: .semibold))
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

                    if isLiveActive {
                        MediaLiveEqualizerView(
                            isPlaying: true,
                            palette: palette,
                            reduceMotion: reduceMotion,
                            barCount: 5,
                            maxHeight: 13
                        )
                        .opacity(0.82)
                    }
                }

                // 2. Slim live scrubber (stops completely while collapsed, paused, or scrubbing)
                scrubberSection(track: track, palette: palette)

                // 3. Clean borderless transport controls
                HStack(spacing: DesignTokens.s24) {
                    transportButton(id: "prev", systemImage: "backward.fill", iconSize: 15, hitSize: 32, label: "前の曲") {
                        Task {
                            await store.previousTrack()
                            onFeedback()
                        }
                    }

                    transportButton(
                        id: "play",
                        systemImage: track.isPlaying ? "pause.fill" : "play.fill",
                        iconSize: 22,
                        hitSize: 36,
                        iconOffsetX: track.isPlaying ? 0 : 1,
                        label: track.isPlaying ? "一時停止" : "再生"
                    ) {
                        Task {
                            await store.togglePlayPause()
                            onFeedback()
                        }
                    }

                    transportButton(id: "next", systemImage: "forward.fill", iconSize: 15, hitSize: 32, label: "次の曲") {
                        Task {
                            await store.nextTrack()
                            onFeedback()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)

                // 4. Spacious output selector & slim Apple Music-style volume control
                HStack(spacing: DesignTokens.s12) {
                    outputDeviceMenu
                        .frame(maxWidth: 220, alignment: .leading)

                    Spacer(minLength: 0)

                    compactVolumeControl
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DesignTokens.s16)
        .padding(.vertical, DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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
        let fillGradient = LinearGradient(
            colors: [palette.primary, palette.secondary],
            startPoint: .leading,
            endPoint: .trailing
        )

        return VStack(spacing: 2) {
            PocketSlimSlider(
                value: min(1, max(0, liveFraction)),
                range: 0...1,
                fill: AnyShapeStyle(fillGradient),
                glowColor: palette.glow,
                increaseContrast: increaseContrast,
                reduceMotion: reduceMotion,
                accessibilityLabel: "再生位置",
                accessibilityValueText: MediaTrackSnapshot.formatTimestamp(currentSec),
                onChanged: { frac in
                    guard track.duration > 0 else { return }
                    store.isScrubbing = true
                    scrubFraction = frac
                },
                onEnded: { finalFrac in
                    guard track.duration > 0 else { return }
                    let targetSec = finalFrac * track.duration
                    scrubFraction = nil
                    store.isScrubbing = false
                    Task {
                        await store.seek(to: targetSec)
                        onFeedback()
                    }
                }
            )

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
            HStack(spacing: 5) {
                Image(systemName: current?.systemImage ?? "airplayaudio")
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundStyle(store.palette.primary)
                Text(current?.name ?? "出力先")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.white.opacity(increaseContrast ? 0.16 : 0.08))
        )
        .overlay(
            Group {
                if increaseContrast {
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75)
                }
            }
        )
        .help("音声出力先を切り替え")
    }

    @ViewBuilder
    private var compactVolumeControl: some View {
        if let device = store.currentOutputDevice {
            if device.isVolumeSettable, let vol = device.volume {
                HStack(spacing: 6) {
                    Button {
                        store.toggleOutputMute()
                        onFeedback()
                    } label: {
                        Image(systemName: device.isMuted || vol <= 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .frame(width: 16, height: 16)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(device.isMuted ? "ミュート解除" : "ミュート")

                    PocketSlimSlider(
                        value: Double(device.isMuted ? 0 : vol),
                        range: 0...1,
                        fill: AnyShapeStyle(Color.white.opacity(0.82)),
                        increaseContrast: increaseContrast,
                        reduceMotion: reduceMotion,
                        accessibilityLabel: "音量",
                        onChanged: { newVal in
                            store.setOutputVolume(Float(newVal))
                        }
                    )
                    .frame(width: 92)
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
        id: String,
        systemImage: String,
        iconSize: CGFloat,
        hitSize: CGFloat,
        iconOffsetX: CGFloat = 0,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredTransport == id
        return Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: id == "play" ? .semibold : .medium))
                .foregroundStyle(isHovered ? DesignTokens.primaryText : DesignTokens.primaryText.opacity(id == "play" ? 0.96 : 0.84))
                .offset(x: iconOffsetX)
                .frame(width: hitSize, height: hitSize)
                .background(
                    Circle()
                        .fill(isHovered ? Color.white.opacity(0.10) : .clear)
                )
                .animation(MotionTokens.micro(reduceMotion: reduceMotion), value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTransport = hovering ? id : (hoveredTransport == id ? nil : hoveredTransport)
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var emptyOrPermissionView: some View {
        switch store.connectionState {
        case .automationDenied:
            ModuleStateView(
                state: .permissionDenied,
                title: "音楽アプリへの操作権限が必要です",
                message: "Apple Music / Spotify を制御するため、システム設定の「オートメーション」で許可してください。",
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
            HStack(spacing: DesignTokens.s16) {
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
                    Text("Apple Music または Spotify を起動して再生すると操作できます。")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: DesignTokens.s8) {
                        Button("Apple Music を開く") {
                            store.openSourceApp(.appleMusic)
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: MediaSourceApp.appleMusic.badgeAccent, compact: true, increaseContrast: increaseContrast))

                        Button("Spotify を開く") {
                            store.openSourceApp(.spotify)
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: MediaSourceApp.spotify.badgeAccent, compact: true, increaseContrast: increaseContrast))

                        Button("再読み込み") {
                            Task { await store.connectAndRefresh() }
                        }
                        .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(DesignTokens.s16)
        case .idle, .connected:
            HStack(spacing: DesignTokens.s16) {
                MediaArtworkView(
                    track: nil,
                    palette: .defaultPurple,
                    size: 74,
                    showVinylDisc: true,
                    reduceMotion: reduceMotion
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("音楽コントロール")
                        .font(DesignTokens.titleFont)
                        .foregroundStyle(DesignTokens.primaryText)
                    Text("起動時は権限を要求しません。接続すると起動中の Apple Music / Spotify の再生・シーク・出力先切替を行えます。")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: DesignTokens.s8) {
                        Button("Apple Music / Spotify に接続") {
                            Task {
                                await store.connectAndRefresh()
                                onFeedback()
                            }
                        }
                        .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.mediaPurple, increaseContrast: increaseContrast))

                        outputDeviceMenu
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(DesignTokens.s16)
        }
    }
}
