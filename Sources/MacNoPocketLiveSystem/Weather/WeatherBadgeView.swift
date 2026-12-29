import MacNoPocketCore
import SwiftUI

/// Compact optional Weather strip shown inside Tab 4 (`集中`) ONLY when explicitly enabled in Settings.
/// Renders nothing (zero layout footprint) when Weather is OFF (default, Spec §2.13).
public struct WeatherBadgeView: View {
    @Bindable public var store: WeatherStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    public init(
        store: WeatherStore,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        if store.settings.isEnabled {
            HStack(spacing: 6) {
                if store.isLoading && store.snapshot == nil {
                    ProgressView()
                        .controlSize(.mini)
                    Text("天気を取得中…")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                    Spacer(minLength: 0)
                } else if let snap = store.snapshot {
                    Image(systemName: snap.systemImage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.toolsCyan)
                    Text(snap.locationName)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .lineLimit(1)
                    Text(snap.formattedTemperature)
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(DesignTokens.primaryText)
                    Text(snap.conditionDescription)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let hl = snap.formattedHighLow {
                        Text(hl)
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(DesignTokens.tertiaryText)
                            .lineLimit(1)
                    }
                    Button {
                        Task {
                            await store.refreshIfNeeded(force: true)
                            onFeedback()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(DesignTokens.tertiaryText)
                    }
                    .buttonStyle(.plain)
                    .help("天気を再取得（通常30分キャッシュ）")
                } else if let error = store.errorMessage {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DesignTokens.focusAmber)
                    Text(error)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    Button("再試行") {
                        Task {
                            await store.refreshIfNeeded(force: true)
                            onFeedback()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.toolsCyan)
                } else {
                    Image(systemName: "cloud.sun")
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.toolsCyan)
                    Text("設定画面で地域を指定すると天気を表示します")
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.tertiaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(increaseContrast ? 0.24 : 0.10), lineWidth: 0.5)
            )
            .onAppear {
                Task { await store.refreshIfNeeded(force: false) }
            }
        }
    }
}
