import Foundation

/// Local snippet item with optional shortcut keyword and category.
public struct SnippetItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var body: String
    public var shortcutKeyword: String
    public var category: String
    public var orderIndex: Int
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        body: String,
        shortcutKeyword: String = "",
        category: String = "一般",
        orderIndex: Int = 0,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.shortcutKeyword = shortcutKeyword
        self.category = category
        self.orderIndex = orderIndex
        self.updatedAt = updatedAt
    }
}

/// Expands simple template placeholders locally (`{{date}}`, `{{date_jp}}`, `{{time}}`, `{{datetime}}`, `{{clipboard}}`).
public enum SnippetPlaceholderExpander {
    public static func expand(
        _ template: String,
        now: Date = Date(),
        clipboardText: String? = nil,
        timeZone: TimeZone = .current
    ) -> String {
        var result = template

        if result.contains("{{date}}") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = timeZone
            f.dateFormat = "yyyy-MM-dd"
            result = result.replacingOccurrences(of: "{{date}}", with: f.string(from: now))
        }

        if result.contains("{{date_jp}}") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "ja_JP")
            f.timeZone = timeZone
            f.dateFormat = "yyyy年MM月dd日"
            result = result.replacingOccurrences(of: "{{date_jp}}", with: f.string(from: now))
        }

        if result.contains("{{time}}") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = timeZone
            f.dateFormat = "HH:mm"
            result = result.replacingOccurrences(of: "{{time}}", with: f.string(from: now))
        }

        if result.contains("{{datetime}}") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = timeZone
            f.dateFormat = "yyyy-MM-dd HH:mm"
            result = result.replacingOccurrences(of: "{{datetime}}", with: f.string(from: now))
        }

        if result.contains("{{clipboard}}"), let clipboardText {
            result = result.replacingOccurrences(of: "{{clipboard}}", with: clipboardText)
        }

        return result
    }
}
