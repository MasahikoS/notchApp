import AppKit
import EventKit
import Foundation
import Observation

public enum CalendarAuthState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted

    public var localizedLabel: String {
        switch self {
        case .notDetermined: return "未確認（許可ボタンで要求）"
        case .authorized: return "許可済み（フルアクセス）"
        case .denied: return "拒否済み（システム設定で変更可）"
        case .restricted: return "制限中（機能制限）"
        }
    }
}

public struct UpcomingCalendarEvent: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let calendarName: String
    public let location: String?
    public let meetingURL: URL?

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarName: String = "",
        location: String? = nil,
        meetingURL: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarName = calendarName
        self.location = location
        self.meetingURL = meetingURL
    }

    public func relativeStatusText(now: Date = Date()) -> String {
        if isAllDay {
            return "終日"
        }
        if endDate <= now {
            return "終了"
        }
        if now >= startDate && now < endDate {
            let leftMin = max(1, Int(ceil(endDate.timeIntervalSince(now) / 60)))
            return "進行中・残り \(leftMin)分"
        }
        let delta = startDate.timeIntervalSince(now)
        if delta <= 0 {
            return "まもなく"
        }
        if delta > 24 * 3600 {
            let calendar = Calendar.current
            let startDay = calendar.startOfDay(for: startDate)
            let todayStart = calendar.startOfDay(for: now)
            let days = calendar.dateComponents([.day], from: todayStart, to: startDay).day ?? 0
            if days == 1 { return "明日" }
            if days > 1 { return "\(days)日後" }
            return ""
        }
        let mins = Int(ceil(delta / 60))
        if mins < 60 {
            return "あと \(mins)分"
        }
        let hours = mins / 60
        let remMins = mins % 60
        if remMins == 0 {
            return "あと \(hours)時間"
        }
        return "あと \(hours)時間\(remMins)分"
    }

    public var timeRangeText: String {
        if isAllDay { return "終日" }
        let cal = Calendar.current
        let start = cal.dateComponents([.hour, .minute], from: startDate)
        let end = cal.dateComponents([.hour, .minute], from: endDate)
        return String(
            format: "%02d:%02d–%02d:%02d",
            start.hour ?? 0, start.minute ?? 0,
            end.hour ?? 0, end.minute ?? 0
        )
    }
}

/// Lightweight Sendable key uniquely identifying a local calendar date.
public struct CalendarDayKey: Hashable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(date: Date, calendar: Calendar = .current) {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = comps.year ?? 0
        self.month = comps.month ?? 0
        self.day = comps.day ?? 0
    }
}

/// Pure extractor for online meeting URLs (Zoom / Meet / Teams / Webex / FaceTime) from EventKit fields.
public enum CalendarMeetingLinkExtractor {
    private static let meetingHostKeywords: [String] = [
        "zoom.us",
        "meet.google.com",
        "teams.microsoft.com",
        "teams.live.com",
        "webex.com",
        "whereby.com",
        "facetime.apple.com",
        "around.co",
        "huddle"
    ]

    nonisolated public static func extractMeetingURL(
        eventURL: URL?,
        location: String?,
        notes: String?
    ) -> URL? {
        if let eventURL, isMeetingURL(eventURL) {
            return eventURL
        }
        for candidate in [location, notes].compactMap({ $0 }) {
            if let found = firstURL(in: candidate, matchingMeetingHost: true) {
                return found
            }
        }
        if let eventURL, eventURL.scheme?.lowercased().hasPrefix("http") == true {
            return eventURL
        }
        return nil
    }

    nonisolated private static func isMeetingURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return meetingHostKeywords.contains { host.contains($0) }
    }

    nonisolated private static func firstURL(in text: String, matchingMeetingHost: Bool) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = detector.matches(in: text, options: [], range: range)
        for match in matches {
            guard let url = match.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http" else {
                continue
            }
            if !matchingMeetingHost || isMeetingURL(url) {
                return url
            }
        }
        return nil
    }
}

/// EventKit calendar reader powering the 2-column month grid & agenda view (Spec §2.9).
/// Never requests permission on launch — only inspects current authorization status until user explicitly clicks Allow.
@Observable
@MainActor
public final class CalendarStore {
    public private(set) var authState: CalendarAuthState = .notDetermined
    public private(set) var upcomingEvents: [UpcomingCalendarEvent] = []
    public private(set) var monthEvents: [UpcomingCalendarEvent] = []
    public private(set) var eventDayKeys: Set<CalendarDayKey> = []
    public var displayedMonth: Date
    public var selectedDate: Date
    public private(set) var errorMessage: String?

    @ObservationIgnored private let eventStore = EKEventStore()
    @ObservationIgnored private var isPreviewMode: Bool = false

    public init(now: Date = Date()) {
        let cal = Calendar.current
        self.displayedMonth = Self.startOfMonth(for: now, calendar: cal)
        self.selectedDate = cal.startOfDay(for: now)
        refreshAuthorizationStatusOnly()
    }

    public var nextEvent: UpcomingCalendarEvent? {
        upcomingEvents.first
    }

    // MARK: - Pure Testable Month Grid Helpers

    public static func startOfMonth(for date: Date, calendar: Calendar = .current) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: comps) ?? calendar.startOfDay(for: date)
    }

    /// Always returns exactly 42 consecutive dates (6 rows × 7 columns, Sunday-start)
    /// so switching months never alters the calendar grid height.
    public static func monthGridDays(for month: Date, calendar: Calendar = .current) -> [Date] {
        let monthStart = startOfMonth(for: month, calendar: calendar)
        let weekday = calendar.component(.weekday, from: monthStart) // 1 = Sunday
        let leadingOffset = weekday - 1
        guard let gridStart = calendar.date(byAdding: .day, value: -leadingOffset, to: monthStart) else {
            return []
        }
        return (0..<42).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: gridStart)
        }
    }

    public func hasEvents(on date: Date, calendar: Calendar = .current) -> Bool {
        eventDayKeys.contains(CalendarDayKey(date: date, calendar: calendar))
    }

    public func events(on date: Date, calendar: Calendar = .current) -> [UpcomingCalendarEvent] {
        let dayStart = calendar.startOfDay(for: date)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return []
        }
        return monthEvents
            .filter { event in
                if event.isAllDay {
                    return event.startDate < dayEnd && event.endDate >= dayStart
                }
                return event.startDate < dayEnd && event.endDate > dayStart
            }
            .sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay && !rhs.isAllDay }
                return lhs.startDate < rhs.startDate
            }
    }

    // MARK: - Navigation

    public func moveMonth(by delta: Int, calendar: Calendar = .current) {
        if let updated = calendar.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = Self.startOfMonth(for: updated, calendar: calendar)
            if !isPreviewMode && authState == .authorized {
                fetchEventsForDisplayedMonth()
            }
        }
    }

    public func selectDate(_ date: Date, calendar: Calendar = .current) {
        let normalized = calendar.startOfDay(for: date)
        selectedDate = normalized
        let targetMonth = Self.startOfMonth(for: normalized, calendar: calendar)
        if !calendar.isDate(targetMonth, equalTo: displayedMonth, toGranularity: .month) {
            displayedMonth = targetMonth
            if !isPreviewMode && authState == .authorized {
                fetchEventsForDisplayedMonth()
            }
        }
    }

    public func jumpToToday(now: Date = Date(), calendar: Calendar = .current) {
        selectedDate = calendar.startOfDay(for: now)
        let targetMonth = Self.startOfMonth(for: now, calendar: calendar)
        let monthChanged = !calendar.isDate(targetMonth, equalTo: displayedMonth, toGranularity: .month)
        displayedMonth = targetMonth
        if monthChanged && !isPreviewMode && authState == .authorized {
            fetchEventsForDisplayedMonth(now: now)
        }
    }

    // MARK: - Preview & EventKit Loading

    public func loadPreviewEvents(
        _ events: [UpcomingCalendarEvent],
        selectedDate: Date? = nil,
        displayedMonth: Date? = nil,
        calendar: Calendar = .current
    ) {
        isPreviewMode = true
        authState = .authorized
        let targetSelected = selectedDate.map { calendar.startOfDay(for: $0) } ?? self.selectedDate
        self.selectedDate = targetSelected
        self.displayedMonth = displayedMonth.map { Self.startOfMonth(for: $0, calendar: calendar) }
            ?? Self.startOfMonth(for: targetSelected, calendar: calendar)
        self.upcomingEvents = events
        self.monthEvents = events
        self.eventDayKeys = Self.buildDayKeys(for: events, calendar: calendar)
        errorMessage = nil
    }

    public func refreshAuthorizationStatusOnly() {
        guard !isPreviewMode else { return }
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            authState = .authorized
        case .notDetermined:
            authState = .notDetermined
        case .denied, .writeOnly:
            authState = .denied
        case .restricted:
            authState = .restricted
        @unknown default:
            authState = .denied
        }
    }

    /// Explicitly requested by user button tap (Just-in-Time).
    public func requestAccessAndFetch() async {
        isPreviewMode = false
        errorMessage = nil
        do {
            let granted = try await Self.requestFullAccessNonisolated()
            eventStore.reset()
            refreshAuthorizationStatusOnly()
            if granted || authState == .authorized {
                fetchEventsForDisplayedMonth()
            }
        } catch {
            errorMessage = error.localizedDescription
            refreshAuthorizationStatusOnly()
        }
    }

    nonisolated private static func requestFullAccessNonisolated() async throws -> Bool {
        let localStore = EKEventStore()
        return try await localStore.requestFullAccessToEvents()
    }

    public func fetchUpcomingEvents(now: Date = Date()) {
        fetchEventsForDisplayedMonth(now: now)
    }

    public func fetchEventsForDisplayedMonth(now: Date = Date()) {
        guard !isPreviewMode else { return }
        refreshAuthorizationStatusOnly()
        guard authState == .authorized else {
            upcomingEvents = []
            monthEvents = []
            eventDayKeys = []
            return
        }

        let cal = Calendar.current
        let gridDays = Self.monthGridDays(for: displayedMonth, calendar: cal)
        guard let rangeStart = gridDays.first,
              let lastGridDay = gridDays.last,
              let rangeEnd = cal.date(byAdding: .day, value: 1, to: lastGridDay) else {
            return
        }

        let predicate = eventStore.predicateForEvents(withStart: rangeStart, end: rangeEnd, calendars: nil)
        let ekEvents = eventStore.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }

        let mapped: [UpcomingCalendarEvent] = ekEvents.map { event in
            let meetingURL = CalendarMeetingLinkExtractor.extractMeetingURL(
                eventURL: event.url,
                location: event.location,
                notes: event.notes
            )
            return UpcomingCalendarEvent(
                id: event.eventIdentifier ?? UUID().uuidString,
                title: event.title?.isEmpty == false ? event.title : "（無題の予定）",
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                calendarName: event.calendar.title,
                location: event.location,
                meetingURL: meetingURL
            )
        }

        monthEvents = mapped
        eventDayKeys = Self.buildDayKeys(for: mapped, calendar: cal)

        let upcomingEnd = cal.date(byAdding: .hour, value: 36, to: now) ?? now.addingTimeInterval(36 * 3600)
        upcomingEvents = mapped
            .filter { $0.endDate > now && $0.startDate <= upcomingEnd }
            .prefix(5)
            .map { $0 }
    }

    private static func buildDayKeys(for events: [UpcomingCalendarEvent], calendar: Calendar) -> Set<CalendarDayKey> {
        var keys = Set<CalendarDayKey>()
        for event in events {
            var cursor = calendar.startOfDay(for: event.startDate)
            let lastMoment = event.isAllDay ? event.endDate : event.endDate.addingTimeInterval(-1)
            let endDay = calendar.startOfDay(for: max(event.startDate, lastMoment))
            var safety = 0
            while cursor <= endDay && safety < 62 {
                keys.insert(CalendarDayKey(date: cursor, calendar: calendar))
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
                safety += 1
            }
        }
        return keys
    }

    public func openMeetingURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
