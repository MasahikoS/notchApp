import MacNoPocketCore
import SwiftUI

/// System status module showing IOKit battery, CoreAudio output selector, volume writability guard,
/// and honest Bluetooth battery public-API disclosure.
public struct SystemStatusModuleView: View {
    @Bindable public var store: SystemStatusStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        store: SystemStatusStore,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        PocketModulePageTemplate {
            HStack(spacing: 6) {
                Image(systemName: store.battery.systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(batteryAccent)
                Text(store.battery.statusDescription)
                    .font(DesignTokens.captionFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.primaryText)
            }
            .padding(.horizontal, DesignTokens.s8)
            .frame(height: DesignTokens.toolbarButtonHeight)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                    .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
            )

            Spacer(minLength: 0)

            Button {
                store.refresh()
                onFeedback()
            } label: {
                Label("更新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
        } content: {
            VStack(alignment: .leading, spacing: DesignTokens.s8) {
                if let current = store.currentOutputDevice {
                    VStack(alignment: .leading, spacing: DesignTokens.s4) {
                        HStack(spacing: DesignTokens.s8) {
                            Image(systemName: current.systemImage)
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.devBlue)
                            Text(current.name)
                                .font(DesignTokens.captionFont)
                                .foregroundStyle(DesignTokens.primaryText)
                                .lineLimit(1)

                            Spacer(minLength: 0)

                            if current.isVolumeSettable, let vol = current.volume {
                                Button {
                                    store.toggleMute()
                                    onFeedback()
                                } label: {
                                    Image(systemName: current.isMuted || vol <= 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(DesignTokens.secondaryText)
                                }
                                .buttonStyle(.plain)

                                PocketSlimSlider(
                                    value: Double(current.isMuted ? 0 : vol),
                                    range: 0...1,
                                    fill: AnyShapeStyle(DesignTokens.devBlue.opacity(0.90)),
                                    increaseContrast: increaseContrast,
                                    reduceMotion: reduceMotion,
                                    accessibilityLabel: "出力音量",
                                    onChanged: { newVal in
                                        store.setVolume(Float(newVal))
                                    }
                                )
                                .frame(width: 110)

                                Text("\(Int((vol * 100).rounded()))%")
                                    .font(DesignTokens.microFont.monospacedDigit())
                                    .foregroundStyle(DesignTokens.secondaryText)
                                    .frame(width: 30, alignment: .trailing)
                            } else {
                                Text("音量変更非対応")
                                    .font(DesignTokens.microFont)
                                    .foregroundStyle(DesignTokens.focusAmber)
                            }
                        }

                        if let reason = current.nonSettableVolumeReason {
                            Text(reason)
                                .font(DesignTokens.microFont)
                                .foregroundStyle(DesignTokens.tertiaryText)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, DesignTokens.s8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                            .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
                    )
                }

                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(store.outputDevices) { device in
                            Button {
                                store.selectOutputDevice(device)
                                onFeedback()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: device.systemImage)
                                        .font(.system(size: 11))
                                        .foregroundStyle(device.isDefault ? DesignTokens.devBlue : DesignTokens.secondaryText)
                                        .frame(width: 16)
                                    Text(device.name)
                                        .font(DesignTokens.captionFont)
                                        .foregroundStyle(device.isDefault ? DesignTokens.primaryText : DesignTokens.secondaryText)
                                        .lineLimit(1)
                                    if !device.isVolumeSettable {
                                        Text("音量固定")
                                            .font(DesignTokens.microFont)
                                            .foregroundStyle(DesignTokens.tertiaryText)
                                    }
                                    Spacer(minLength: 0)
                                    if device.isDefault {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 11))
                                            .foregroundStyle(DesignTokens.devBlue)
                                    }
                                }
                                .padding(.horizontal, DesignTokens.s8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                                        .fill(device.isDefault ? DesignTokens.devBlue.opacity(increaseContrast ? 0.26 : 0.18) : DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)

                Text("※ Bluetooth 機器（AirPods 等）の詳細バッテリー残量は macOS 公開 API の制約により直接取得できません。")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            }
        }
        .onAppear {
            store.refresh()
        }
    }

    private var batteryAccent: Color {
        guard store.battery.hasBattery, let pct = store.battery.percentage else {
            return DesignTokens.devBlue
        }
        if store.battery.isCharging { return DesignTokens.shelfMint }
        if pct <= 20 { return DesignTokens.errorRed }
        if pct <= 40 { return DesignTokens.focusAmber }
        return DesignTokens.shelfMint
    }
}
