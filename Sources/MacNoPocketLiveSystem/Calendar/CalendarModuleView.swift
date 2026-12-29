import MacNoPocketCore
import SwiftUI

/// Standalone EventKit upcoming calendar tab (`予定`).
/// Never prompts for calendar permission on launch; refreshes strictly on demand inside a bounded ScrollView.
public struct CalendarModuleView: View {
    @Bindable public var store: CalendarStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    public init(
        store: CalendarStore,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                Circle()
                    .fill(DesignTokens.devBlue)
                    .frame(width: 6, height: 6)
                Text("次の予定（今後 36 時間）")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.secondaryText)

                Spacer(minLength: 0)

                if store.authState == .authorized {
                    Button {
                        store.fetchUpcomingEvents()
                        onFeedback()
                    } label: {
                        Label("更新", systemImage: "arrow.clockwise")
                            .font(DesignTokens.microFont)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

            switch store.authState {
            case .notDetermined:
                ModuleStateView(
                    state: .empty,
                    title: "カレンダー連携（未許可）",
                    message: "許可すると直近の予定・残り時間・Zoom / Meet / Teams の会議リンクをローカル表示します。",
                    systemImage: "calendar",
                    accentColor: DesignTokens.devBlue,
                    actionTitle: "カレンダーを許可"
                ) {
                    Task {
                        await store.requestAccessAndFetch()
                        onFeedback()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .denied, .restricted:
                ModuleStateView(
                    state: .permissionDenied,
                    title: "カレンダー権限がオフです",
                    message: "システム設定 → プライバシーとセキュリティ → カレンダーで許可してください。",
                    systemImage: "lock.shield",
                    accentColor: DesignTokens.errorRed,
                    settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .authorized:
                if store.upcomingEvents.isEmpty {
                    ModuleStateView(
                        state: .empty,
                        title: "直近の予定はありません",
                        message: "今後 36 時間以内の予定は登録されていません。",
                        systemImage: "calendar.badge.checkmark",
                        accentColor: DesignTokens.shelfMint
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: DesignTokens.s4) {
                            ForEach(store.upcomingEvents) { event in
                                eventRow(event)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding(DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .onAppear {
            store.refreshAuthorizationStatusOnly()
            if store.authState == .authorized {
                store.fetchUpcomingEvents()
            }
        }
    }

    private func eventRow(_ event: UpcomingCalendarEvent) -> some View {
        HStack(spacing: DesignTokens.s8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(DesignTokens.devBlue)
                .frame(width: 3, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: DesignTokens.s8) {
                    Text(event.timeRangeText)
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                    Text(event.relativeStatusText())
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.focusAmber)
                }
            }

            Spacer(minLength: 0)

            if let meetingURL = event.meetingURL {
                Button {
                    store.openMeetingURL(meetingURL)
                    onFeedback()
                } label: {
                    Label("参加", systemImage: "video.fill")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.devBlue, compact: true))
            }
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.06))
        )
    }
}
