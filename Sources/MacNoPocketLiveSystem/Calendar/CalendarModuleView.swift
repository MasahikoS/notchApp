import MacNoPocketCore
import SwiftUI

/// 2-column EventKit calendar tab (`予定`):
/// - Left: compact 6×7 month grid with month switching, today marker, selection highlight, and event dots.
/// - Right: scrollable events list for the selected date with remaining time and meeting join buttons.
/// Strictly bounded inside the fixed inner card size so it never grows or touches the notch.
public struct CalendarModuleView: View {
    @Bindable public var store: CalendarStore
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    private let weekdaySymbols = ["日", "月", "火", "水", "木", "金", "土"]
    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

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
        HStack(alignment: .top, spacing: DesignTokens.s12) {
            leftMonthCalendarColumn
                .frame(width: 212)
                .frame(maxHeight: .infinity, alignment: .top)

            Rectangle()
                .fill(Color.white.opacity(increaseContrast ? 0.16 : 0.06))
                .frame(width: 1)
                .padding(.vertical, DesignTokens.s4)

            rightAgendaColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, DesignTokens.s12)
        .padding(.vertical, DesignTokens.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .onAppear {
            store.refreshAuthorizationStatusOnly()
            if store.authState == .authorized {
                store.fetchEventsForDisplayedMonth()
            }
        }
    }

    // MARK: - Left Column: Compact 6x7 Month Grid

    private var leftMonthCalendarColumn: some View {
        let cal = Calendar.current
        let today = Date()
        let gridDays = CalendarStore.monthGridDays(for: store.displayedMonth, calendar: cal)
        let isViewingTodayMonthAndDay = cal.isDate(store.displayedMonth, equalTo: today, toGranularity: .month)
            && cal.isDate(store.selectedDate, inSameDayAs: today)

        return VStack(spacing: 4) {
            HStack(spacing: DesignTokens.s4) {
                Text(monthYearTitle(store.displayedMonth, calendar: cal))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if !isViewingTodayMonthAndDay {
                    Button("今日") {
                        store.jumpToToday()
                        onFeedback()
                    }
                    .buttonStyle(.plain)
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.devBlue)
                    .padding(.horizontal, 5)
                    .frame(height: 20)
                    .background(Capsule().fill(DesignTokens.devBlue.opacity(0.14)))
                }

                monthNavButton(systemImage: "chevron.left", label: "前の月") {
                    store.moveMonth(by: -1)
                    onFeedback()
                }
                monthNavButton(systemImage: "chevron.right", label: "次の月") {
                    store.moveMonth(by: 1)
                    onFeedback()
                }
            }
            .frame(height: 22)

            LazyVGrid(columns: gridColumns, spacing: 2) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(DesignTokens.tertiaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 14)
                }
            }

            LazyVGrid(columns: gridColumns, spacing: 2) {
                ForEach(gridDays, id: \.self) { day in
                    dayCell(day, today: today, calendar: cal)
                }
            }
        }
    }

    private func monthNavButton(
        systemImage: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DesignTokens.secondaryText)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.white.opacity(0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dayCell(_ day: Date, today: Date, calendar: Calendar) -> some View {
        let isInDisplayedMonth = calendar.isDate(day, equalTo: store.displayedMonth, toGranularity: .month)
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let isSelected = calendar.isDate(day, inSameDayAs: store.selectedDate)
        let hasEvent = store.hasEvents(on: day, calendar: calendar)
        let dayNumber = calendar.component(.day, from: day)

        let textColor: Color = {
            if isSelected { return DesignTokens.primaryText }
            if isToday { return DesignTokens.devBlue }
            return isInDisplayedMonth ? DesignTokens.secondaryText : DesignTokens.tertiaryText.opacity(0.42)
        }()

        let bgColor: Color = {
            if isSelected && isToday { return DesignTokens.devBlue }
            if isSelected { return DesignTokens.devBlue.opacity(increaseContrast ? 0.36 : 0.28) }
            if isToday { return DesignTokens.devBlue.opacity(0.14) }
            return .clear
        }()

        let dotColor: Color = {
            if isSelected && isToday { return Color.white.opacity(0.95) }
            return isInDisplayedMonth ? DesignTokens.devBlue : DesignTokens.tertiaryText.opacity(0.45)
        }()

        return Button {
            store.selectDate(day, calendar: calendar)
            onFeedback()
        } label: {
            VStack(spacing: 1) {
                Text("\(dayNumber)")
                    .font(.system(size: 10.5, weight: (isSelected || isToday) ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(textColor)
                    .lineLimit(1)

                Circle()
                    .fill(dotColor)
                    .frame(width: 3.5, height: 3.5)
                    .opacity(hasEvent ? 1.0 : 0.0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(bgColor)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(calendar.component(.month, from: day))月\(dayNumber)日\(hasEvent ? "（予定あり）" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Right Column: Selected Day Agenda

    @ViewBuilder
    private var rightAgendaColumn: some View {
        switch store.authState {
        case .notDetermined:
            ModuleStateView(
                state: .empty,
                title: "カレンダー連携",
                message: "許可すると選択した日の予定・残り時間・会議リンクを表示します。",
                systemImage: "calendar",
                accentColor: DesignTokens.devBlue,
                actionTitle: "カレンダーを許可"
            ) {
                Task {
                    await store.requestAccessAndFetch()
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
            let cal = Calendar.current
            let dayEvents = store.events(on: store.selectedDate, calendar: cal)
            let isSelectedToday = cal.isDateInToday(store.selectedDate)

            VStack(alignment: .leading, spacing: DesignTokens.s8) {
                HStack(spacing: 6) {
                    Text(selectedDayTitle(store.selectedDate, calendar: cal))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(DesignTokens.primaryText)
                        .lineLimit(1)

                    if isSelectedToday {
                        Text("今日")
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.devBlue)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(DesignTokens.devBlue.opacity(0.16)))
                    }

                    Spacer(minLength: 0)

                    Text("\(dayEvents.count) 件")
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.tertiaryText)

                    Button {
                        store.fetchEventsForDisplayedMonth()
                        onFeedback()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("予定を再読み込み")
                    .accessibilityLabel("予定を更新")
                }
                .frame(height: 22)

                if dayEvents.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(DesignTokens.secondaryText)
                        Text("予定はありません")
                            .font(DesignTokens.captionFont)
                            .foregroundStyle(DesignTokens.secondaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    ScrollView {
                        LazyVStack(spacing: DesignTokens.s4) {
                            ForEach(dayEvents) { event in
                                eventRow(event)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
        }
    }

    private func eventRow(_ event: UpcomingCalendarEvent) -> some View {
        let relative = event.relativeStatusText()
        return HStack(spacing: DesignTokens.s8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(DesignTokens.devBlue)
                .frame(width: 3, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 6) {
                    Text(event.timeRangeText)
                        .font(DesignTokens.microFont.monospacedDigit())
                        .foregroundStyle(DesignTokens.secondaryText)
                    if !relative.isEmpty {
                        Text(relative)
                            .font(DesignTokens.microFont.monospacedDigit())
                            .foregroundStyle(relative == "終了" ? DesignTokens.tertiaryText : DesignTokens.focusAmber)
                            .lineLimit(1)
                    }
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
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.devBlue, compact: true, increaseContrast: increaseContrast))
            }
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.nestedControlRadius, style: .continuous)
                .fill(DesignTokens.rowSurfaceFill(increaseContrast: increaseContrast))
        )
    }

    private func monthYearTitle(_ date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return "\(comps.year ?? 2026)年\(comps.month ?? 1)月"
    }

    private func selectedDayTitle(_ date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.month, .day, .weekday], from: date)
        let weekdayIndex = max(0, min(6, (comps.weekday ?? 1) - 1))
        return "\(comps.month ?? 1)月\(comps.day ?? 1)日（\(weekdaySymbols[weekdayIndex])）"
    }
}
