import AppKit
import MacNoPocketCore
import SwiftUI

/// Local AI / IDE status monitor view.
/// Strictly displays ONLY received local fields — never fabricates token/cost/quota statistics.
public struct DevStatusModuleView: View {
    @Bindable public var store: DevStatusStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    public init(
        store: DevStatusStore,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        PocketModulePageTemplate {
            Circle()
                .fill(store.isListening ? DesignTokens.shelfMint : DesignTokens.tertiaryText)
                .frame(width: 6, height: 6)
            Text(store.isListening ? "ローカルソケット待受中（0600）" : "待受停止")
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.secondaryText)

            Spacer(minLength: 0)

            Button("パスをコピー") {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(store.socketPath, forType: .string)
                onFeedback()
            }
            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))
            .help(store.socketPath)

            Button("JSON 再読込") {
                store.reloadJSONFileIfPresent()
                onFeedback()
            }
            .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))

            if store.currentEvent != nil {
                Button("クリア") {
                    store.clear()
                }
                .buttonStyle(.plain)
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.tertiaryText)
            }
        } content: {
            if let event = store.currentEvent {
                VStack(alignment: .leading, spacing: DesignTokens.s8) {
                    activeEventCard(event)

                    if store.recentEvents.count > 1 {
                        ScrollView {
                            LazyVStack(spacing: DesignTokens.s4) {
                                ForEach(Array(store.recentEvents.dropFirst().prefix(4).enumerated()), id: \.offset) { _, item in
                                    historyRow(item)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            } else {
                ModuleStateView(
                    state: .empty,
                    title: "待機中（AI / IDE —）",
                    message: "status.sock（Unix Socket・上限 64KB）または status.json へ送信すると状態を表示します。",
                    systemImage: "terminal",
                    accentColor: DesignTokens.devBlue
                )
            }
        }
        .onAppear {
            store.reloadJSONFileIfPresent()
        }
    }

    private func activeEventCard(_ event: DevStatusEvent) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(event.state.localizedLabel)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(event.state.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(event.state.accentColor.opacity(0.20)))

                Text(event.source ?? "—")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Text(event.formattedUpdateTime)
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)
            }

            if let title = event.title {
                Text(title)
                    .font(DesignTokens.bodyFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)
            }

            if let message = event.message {
                Text(message)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                    .lineLimit(2)
            }

            if let progress = event.progress {
                HStack(spacing: DesignTokens.s8) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                            Capsule()
                                .fill(event.state.accentColor)
                                .frame(width: max(4, proxy.size.width * (progress / 100.0)))
                        }
                    }
                    .frame(height: 5)

                    Text("\(Int(progress.rounded()))%")
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(event.state.accentColor)
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
        .padding(DesignTokens.s8)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
        .overlay(
            Group {
                if increaseContrast {
                    RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                        .strokeBorder(event.state.accentColor.opacity(0.45), lineWidth: 0.75)
                }
            }
        )
    }

    private func historyRow(_ event: DevStatusEvent) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(event.state.accentColor)
                .frame(width: 5, height: 5)
            Text(event.source ?? "—")
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.secondaryText)
                .lineLimit(1)
            Text(event.title ?? event.message ?? event.state.localizedLabel)
                .font(DesignTokens.microFont)
                .foregroundStyle(DesignTokens.primaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(event.formattedUpdateTime)
                .font(DesignTokens.microFont.monospacedDigit())
                .foregroundStyle(DesignTokens.tertiaryText)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }
}
