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
        if now >= startDate && now < endDate {
            let leftMin = max(1, Int(ceil(endDate.timeIntervalSince(now) / 60)))
            return "進行中・残り \(leftMin)分"
        }
        let delta = startDate.timeIntervalSince(now)
        if delta <= 0 {
            return "まもなく"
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
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: startDate))–\(formatter.string(from: endDate))"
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

/// EventKit calendar reader (Spec §2.9).
/// Never requests permission on launch — only inspects current authorization status until user explicitly clicks Allow.
@Observable
@MainActor
public final class CalendarStore {
    public private(set) var authState: CalendarAuthState = .notDetermined
    public private(set) var upcomingEvents: [UpcomingCalendarEvent] = []
    public private(set) var errorMessage: String?

    @ObservationIgnored private let eventStore = EKEventStore()

    public init() {
        refreshAuthorizationStatusOnly()
    }

    public var nextEvent: UpcomingCalendarEvent? {
        upcomingEvents.first
    }

    @ObservationIgnored private var isPreviewMode: Bool = false

    public func loadPreviewEvents(_ events: [UpcomingCalendarEvent]) {
        isPreviewMode = true
        authState = .authorized
        upcomingEvents = events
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
                fetchUpcomingEvents()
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
        guard !isPreviewMode else { return }
        refreshAuthorizationStatusOnly()
        guard authState == .authorized else {
            upcomingEvents = []
            return
        }

        let end = Calendar.current.date(byAdding: .hour, value: 36, to: now) ?? now.addingTimeInterval(36 * 3600)
        let predicate = eventStore.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: end, calendars: nil)
        let ekEvents = eventStore.events(matching: predicate)
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }

        upcomingEvents = ekEvents.prefix(5).map { event in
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
    }

    public func openMeetingURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
