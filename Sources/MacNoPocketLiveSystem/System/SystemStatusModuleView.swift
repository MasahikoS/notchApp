import MacNoPocketCore
import SwiftUI

/// System status module showing IOKit battery, CoreAudio output selector, volume writability guard,
/// and honest Bluetooth battery public-API disclosure (Spec §2.11).
public struct SystemStatusModuleView: View {
    @Bindable public var store: SystemStatusStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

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
        VStack(alignment: .leading, spacing: 7) {
            // Top row: Battery (IOKit) + Refresh
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: store.battery.systemImage)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(batteryAccent)
                    Text(store.battery.statusDescription)
                        .font(DesignTokens.captionFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.primaryText)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.07))
                )

                Spacer(minLength: 0)

                Button {
                    store.refresh()
                    onFeedback()
                } label: {
                    Label("更新", systemImage: "arrow.clockwise")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            // Audio volume & writability guard
            if let current = store.currentOutputDevice {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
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

                            Slider(
                                value: Binding(
                                    get: { Double(vol) },
                                    set: { store.setVolume(Float($0)) }
                                ),
                                in: 0...1
                            )
                            .controlSize(.mini)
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
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.07))
                )
            }

            // Output device list
            ScrollView {
                LazyVStack(spacing: 4) {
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
                                    .foregroundStyle(DesignTokens.primaryText)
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
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(device.isDefault ? DesignTokens.devBlue.opacity(0.18) : Color.white.opacity(0.05))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)

            // Honest Bluetooth battery public-API disclosure (Spec §2.11)
            Text("※ Bluetooth 機器（AirPods 等）の詳細バッテリー残量は macOS 公開 API の制約により直接取得できません。")
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.tertiaryText)
                .lineLimit(1)
        }
        .padding(DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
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
