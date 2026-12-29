import MacNoPocketCore
import SwiftUI

/// Standalone optional Weather tab (`天気`).
/// Remains completely OFF with zero network requests until the user explicitly enables it and sets a city.
public struct WeatherModuleView: View {
    @Bindable public var store: WeatherStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @FocusState private var isCityFocused: Bool

    public init(
        store: WeatherStore,
        shellState: PocketShellState,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        PocketModulePageTemplate {
            if !store.settings.isEnabled {
                Circle()
                    .fill(DesignTokens.tertiaryText)
                    .frame(width: 6, height: 6)
                Text("天気（初期 OFF・通信ゼロ）")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                Spacer(minLength: 0)
                Button("有効にする") {
                    store.settings.isEnabled = true
                    onFeedback()
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan))
            } else {
                TextField("地域名（例: 東京 / Osaka）", text: $store.settings.locationQuery)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .padding(.horizontal, DesignTokens.s8)
                    .frame(height: DesignTokens.toolbarButtonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(DesignTokens.controlSurfaceStroke(increaseContrast: increaseContrast), lineWidth: 0.65)
                    )
                    .focused($isCityFocused)

                Button("更新") {
                    Task {
                        await store.refreshIfNeeded(force: true)
                        onFeedback()
                    }
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan))
                .disabled(store.settings.trimmedLocationQuery.isEmpty || store.isLoading)

                Button("OFF") {
                    store.settings.isEnabled = false
                    onFeedback()
                }
                .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
            }
        } content: {
            if !store.settings.isEnabled {
                ModuleStateView(
                    state: .empty,
                    title: "天気（初期 OFF・外部通信ゼロ）",
                    message: "有効にして都市名を指定した場合のみ Open-Meteo HTTPS API から取得します。",
                    systemImage: "cloud.sun",
                    accentColor: DesignTokens.toolsCyan,
                    actionTitle: "天気を有効にする"
                ) {
                    store.settings.isEnabled = true
                    onFeedback()
                }
            } else if store.isLoading && store.snapshot == nil {
                ModuleStateView(
                    state: .loading,
                    title: "天気を取得中…",
                    message: "\(store.settings.trimmedLocationQuery) の最新予報を読み込んでいます。",
                    systemImage: "cloud.sun",
                    accentColor: DesignTokens.toolsCyan
                )
            } else if let snap = store.snapshot {
                HStack(spacing: DesignTokens.s16) {
                    Image(systemName: snap.systemImage)
                        .font(.system(size: 42, weight: .medium))
                        .foregroundStyle(DesignTokens.toolsCyan)

                    VStack(alignment: .leading, spacing: DesignTokens.s4) {
                        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.s8) {
                            Text(snap.formattedTemperature)
                                .font(.system(size: 28, weight: .bold).monospacedDigit())
                                .foregroundStyle(DesignTokens.primaryText)
                            Text(snap.conditionDescription)
                                .font(DesignTokens.titleFont)
                                .foregroundStyle(DesignTokens.secondaryText)
                        }
                        HStack(spacing: DesignTokens.s12) {
                            Text(snap.locationName)
                                .font(DesignTokens.captionFont)
                                .foregroundStyle(DesignTokens.primaryText)
                            if let hl = snap.formattedHighLow {
                                Text(hl)
                                    .font(DesignTokens.captionFont.monospacedDigit())
                                    .foregroundStyle(DesignTokens.secondaryText)
                            }
                            if let apparent = snap.apparentTemperatureCelsius {
                                Text("体感 \(Int(apparent.rounded()))°C")
                                    .font(DesignTokens.microFont.monospacedDigit())
                                    .foregroundStyle(DesignTokens.tertiaryText)
                            }
                        }
                        Text("最終更新 \(snap.formattedUpdateTime)（閉状態での自動通信なし）")
                            .font(DesignTokens.microFont.monospacedDigit())
                            .foregroundStyle(DesignTokens.tertiaryText)
                    }
                    Spacer(minLength: 0)
                }
                .padding(DesignTokens.s12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DesignTokens.innerCardFill(increaseContrast: increaseContrast))
                )
            } else if let error = store.errorMessage {
                ModuleStateView(
                    state: .error,
                    title: "天気を取得できませんでした",
                    message: error,
                    systemImage: "exclamationmark.triangle",
                    accentColor: DesignTokens.focusAmber,
                    actionTitle: "再試行"
                ) {
                    Task { await store.refreshIfNeeded(force: true) }
                }
            } else {
                ModuleStateView(
                    state: .empty,
                    title: "地域名を入力してください",
                    message: "東京・Osaka・Sapporo などの都市名を入力して「更新」を押してください。",
                    systemImage: "location.magnifyingglass",
                    accentColor: DesignTokens.toolsCyan
                )
            }
        }
        .onChange(of: isCityFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isCityFocused {
                shellState.isTextInputActive = false
            }
        }
        .onAppear {
            if store.settings.canFetch {
                Task { await store.refreshIfNeeded(force: false) }
            }
        }
    }
}
