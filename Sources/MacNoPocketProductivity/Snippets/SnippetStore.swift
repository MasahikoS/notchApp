import AppKit
import Foundation
import Observation

/// Manages local text snippets with CRUD, reordering, search, and placeholder expansion (Spec §2.3).
@Observable
@MainActor
public final class SnippetStore {
    public private(set) var items: [SnippetItem] = []

    private let storage: LocalStorageManager
    private let fileName = "snippets.json"

    public init(storage: LocalStorageManager = LocalStorageManager()) {
        self.storage = storage
        let loaded = storage.readJSON([SnippetItem].self, named: fileName) ?? []
        self.items = loaded.sorted { $0.orderIndex < $1.orderIndex }
    }

    public var categories: [String] {
        let unique = Set(items.map(\.category).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        return unique.sorted()
    }

    @discardableResult
    public func add(title: String, body: String, shortcutKeyword: String = "", category: String = "一般") -> SnippetItem {
        let cleanCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = SnippetItem(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            body: body,
            shortcutKeyword: shortcutKeyword.trimmingCharacters(in: .whitespacesAndNewlines),
            category: cleanCategory.isEmpty ? "一般" : cleanCategory,
            orderIndex: (items.map(\.orderIndex).max() ?? -1) + 1
        )
        items.append(item)
        normalizeOrderAndPersist()
        return item
    }

    public func update(_ updated: SnippetItem) {
        guard let idx = items.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        copy.updatedAt = Date()
        items[idx] = copy
        normalizeOrderAndPersist()
    }

    public func delete(id: UUID) {
        items.removeAll { $0.id == id }
        normalizeOrderAndPersist()
    }

    public func moveUp(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }), idx > 0 else { return }
        items.swapAt(idx, idx - 1)
        normalizeOrderAndPersist()
    }

    public func moveDown(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }), idx < items.count - 1 else { return }
        items.swapAt(idx, idx + 1)
        normalizeOrderAndPersist()
    }

    public func filteredSnippets(query: String, category: String?) -> [SnippetItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            if let category, item.category != category {
                return false
            }
            guard !trimmed.isEmpty else { return true }
            return item.title.lowercased().contains(trimmed)
                || item.body.lowercased().contains(trimmed)
                || item.shortcutKeyword.lowercased().contains(trimmed)
                || item.category.lowercased().contains(trimmed)
        }
    }

    @discardableResult
    public func copyExpanded(_ item: SnippetItem) -> String {
        let clipboardText: String? = item.body.contains("{{clipboard}}")
            ? NSPasteboard.general.string(forType: .string)
            : nil
        let expanded = SnippetPlaceholderExpander.expand(item.body, clipboardText: clipboardText)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(expanded, forType: .string)
        return expanded
    }

    private func normalizeOrderAndPersist() {
        for i in items.indices {
            items[i].orderIndex = i
        }
        try? storage.writeJSON(items, named: fileName)
    }
}
