import MacNoPocketCore
import SwiftUI

/// Tab 4 (`集中`) 2-column view combining Pomodoro timer (left) and EventKit upcoming calendar (right).
public struct FocusTabView: View {
    @Bindable public var focusStore: FocusStore
    @Bindable public var calendarStore: CalendarStore
    public let weatherStore: WeatherStore?
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    public init(
        focusStore: FocusStore,
        calendarStore: CalendarStore,
        weatherStore: WeatherStore? = nil,
        increaseContrast: Bool,
        onFeedback: @escaping () -> Void
    ) {
        self.focusStore = focusStore
        self.calendarStore = calendarStore
        self.weatherStore = weatherStore
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
    }

    public var body: some View {
        HStack(spacing: DesignTokens.s8) {
            pomodoroCard
                .frame(width: 248)
                .frame(maxHeight: .infinity)

            calendarCard
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            calendarStore.refreshAuthorizationStatusOnly()
            if calendarStore.authState == .authorized {
                calendarStore.fetchUpcomingEvents()
            }
        }
    }

    private var pomodoroCard: some View {
        let accent = focusStore.phase.accentColor

        return VStack(spacing: 6) {
            // Phase selector pills
            HStack(spacing: 4) {
                ForEach(FocusPhase.allCases) { phase in
                    let isSelected = focusStore.phase == phase
                    Button {
                        focusStore.selectPhase(phase)
                        onFeedback()
                    } label: {
                        Text(phase.title)
                            .font(DesignTokens.microFont)
                            .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(isSelected ? phase.accentColor.opacity(0.28) : Color.white.opacity(0.05))
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 0)

                Button {
                    focusStore.settings.soundEnabled.toggle()
                    onFeedback()
                } label: {
                    Image(systemName: focusStore.settings.soundEnabled ? "bell.fill" : "bell.slash")
                        .font(.system(size: 10))
                        .foregroundStyle(focusStore.settings.soundEnabled ? DesignTokens.focusAmber : DesignTokens.tertiaryText)
                }
                .buttonStyle(.plain)
                .help(focusStore.settings.soundEnabled ? "完了サウンド ON" : "完了サウンド OFF")
            }

            Spacer(minLength: 0)

            // Ring + crisp monospaced countdown
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(increaseContrast ? 0.18 : 0.10), lineWidth: 4.5)

                Circle()
                    .trim(from: 0, to: focusStore.runState == .idle ? 1.0 : max(0.01, 1.0 - focusStore.progress))
                    .stroke(
                        accent.opacity(focusStore.runState == .idle ? 0.35 : 0.95),
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 1) {
                    Text(focusStore.formattedRemaining)
                        .font(.system(size: 23, weight: .bold).monospacedDigit())
                        .foregroundStyle(accent)
                    Text(statusSubtitle)
                        .font(DesignTokens.microFont)
                        .foregroundStyle(DesignTokens.secondaryText)
                }
            }
            .frame(width: 96, height: 96)

            if let banner = focusStore.lastCompletedBanner {
                Text(banner)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.shelfMint)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            // Controls: Reset | Start/Pause | Skip | Sessions
            HStack(spacing: 8) {
                Button {
                    focusStore.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .frame(width: 26, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help("リセット")

                Button(focusStore.runState == .running ? "一時停止" : (focusStore.runState == .paused ? "再開" : "開始")) {
                    focusStore.toggleStartPause()
                }
                .buttonStyle(PocketAccentButtonStyle(accent: accent, compact: true))

                Button {
                    focusStore.skipToNextPhase()
                    onFeedback()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .frame(width: 26, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help("次のフェーズへスキップ")

                Spacer(minLength: 0)

                Text("\(focusStore.completedWorkSessions)回")
                    .font(DesignTokens.microFont.monospacedDigit())
                    .foregroundStyle(DesignTokens.tertiaryText)
            }
        }
        .padding(DesignTokens.s8)
        .concentricCardSurface(increaseContrast: increaseContrast)
    }

    private var statusSubtitle: String {
        switch focusStore.runState {
        case .idle: return "\(focusStore.phase.title)・待機中"
        case .running: return "\(focusStore.phase.title)中"
        case .paused: return "一時停止"
        }
    }

    private var calendarCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Circle()
                    .fill(DesignTokens.devBlue)
                    .frame(width: 5, height: 5)
                Text("次の予定（カレンダー）")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.secondaryText)
                Spacer(minLength: 0)
                if calendarStore.authState == .authorized {
                    Button {
                        calendarStore.fetchUpcomingEvents()
                        onFeedback()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.tertiaryText)
                    }
                    .buttonStyle(.plain)
                    .help("予定を再読み込み")
                }
            }

            if let weatherStore, weatherStore.settings.isEnabled {
                WeatherBadgeView(
                    store: weatherStore,
                    increaseContrast: increaseContrast,
                    onFeedback: onFeedback
                )
            }

            switch calendarStore.authState {
            case .notDetermined:
                ModuleStateView(
                    state: .empty,
                    title: "カレンダー連携（未許可）",
                    message: "許可すると直近の予定・残り時間・会議リンクをローカル表示します。",
                    systemImage: "calendar",
                    accentColor: DesignTokens.devBlue,
                    actionTitle: "カレンダーを許可"
                ) {
                    Task {
                        await calendarStore.requestAccessAndFetch()
                        onFeedback()
                    }
                }
            case .denied, .restricted:
                ModuleStateView(
                    state: .permissionDenied,
                    title: "カレンダー権限がオフです",
                    message: "システム設定 → プライバシーとセキュリティ → カレンダーで許可してください。",
                    systemImage: "lock.shield",
                    accentColor: DesignTokens.errorRed,
                    settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
                )
            case .authorized:
                if calendarStore.upcomingEvents.isEmpty {
                    ModuleStateView(
                        state: .empty,
                        title: "直近の予定はありません",
                        message: "今後 36 時間以内の予定は登録されていません。",
                        systemImage: "calendar.badge.checkmark",
                        accentColor: DesignTokens.shelfMint
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 5) {
                            ForEach(calendarStore.upcomingEvents) { event in
                                eventRow(event)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .padding(DesignTokens.s8)
        .concentricCardSurface(increaseContrast: increaseContrast)
    }

    private func eventRow(_ event: UpcomingCalendarEvent) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.meetingURL != nil ? DesignTokens.devBlue : DesignTokens.focusAmber)
                .frame(width: 3, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(event.timeRangeText)
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                    Text(event.relativeStatusText())
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.focusAmber)
                }
            }

            Spacer(minLength: 0)

            if let url = event.meetingURL {
                Button {
                    calendarStore.openMeetingURL(url)
                    onFeedback()
                } label: {
                    Label("参加", systemImage: "video.fill")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.devBlue, compact: true))
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.06))
        )
    }
}
