import MacNoPocketCore
import SwiftUI

public struct SnippetModuleView: View {
    @Bindable public var store: SnippetStore
    public let shellState: PocketShellState
    public let increaseContrast: Bool
    public let onFeedback: () -> Void

    @State private var query: String = ""
    @State private var selectedCategory: String?
    @State private var isEditing: Bool = false
    @State private var editingID: UUID?
    @State private var draftTitle: String = ""
    @State private var draftKeyword: String = ""
    @State private var draftCategory: String = "一般"
    @State private var draftBody: String = ""
    @FocusState private var isInputFocused: Bool

    public init(
        store: SnippetStore,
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
        Group {
            if isEditing {
                editorView
            } else {
                listView
            }
        }
        .padding(DesignTokens.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: isInputFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isInputFocused {
                shellState.isTextInputActive = false
            }
        }
    }

    private var listView: some View {
        VStack(spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.tertiaryText)
                    TextField("定型文・キーワードを検索…", text: $query)
                        .textFieldStyle(.plain)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.primaryText)
                        .focused($isInputFocused)
                }
                .padding(.horizontal, DesignTokens.s8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.08))
                )

                Button {
                    startNewSnippet()
                } label: {
                    Label("追加", systemImage: "plus")
                        .font(DesignTokens.microFont)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .tint(DesignTokens.toolsCyan)
            }

            if !store.categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.s4) {
                        categoryPill(title: "すべて", category: nil)
                        ForEach(store.categories, id: \.self) { cat in
                            categoryPill(title: cat, category: cat)
                        }
                    }
                }
            }

            let filtered = store.filteredSnippets(query: query, category: selectedCategory)
            if store.items.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "定型文がありません",
                    message: "よく使う文章やテンプレートをローカル保存できます。{{date}} / {{date_jp}} / {{time}} の展開に対応。",
                    systemImage: "text.badge.plus",
                    accentColor: DesignTokens.toolsCyan,
                    actionTitle: "最初の定型文を作成"
                ) {
                    startNewSnippet()
                }
            } else if filtered.isEmpty {
                Spacer(minLength: 0)
                Text("条件に一致する定型文がありません")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(filtered) { item in
                            snippetRow(item)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var editorView: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack {
                Text(editingID == nil ? "定型文を追加" : "定型文を編集")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                Spacer()
                Text("{{date}} {{date_jp}} {{time}} {{clipboard}}")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
            }

            HStack(spacing: DesignTokens.s8) {
                TextField("タイトル", text: $draftTitle)
                    .textFieldStyle(.roundedBorder)
                    .font(DesignTokens.captionFont)
                    .focused($isInputFocused)
                TextField("短縮キーワード（任意）", text: $draftKeyword)
                    .textFieldStyle(.roundedBorder)
                    .font(DesignTokens.captionFont)
                    .frame(width: 140)
                    .focused($isInputFocused)
                TextField("カテゴリ", text: $draftCategory)
                    .textFieldStyle(.roundedBorder)
                    .font(DesignTokens.captionFont)
                    .frame(width: 100)
                    .focused($isInputFocused)
            }

            TextEditor(text: $draftBody)
                .font(DesignTokens.bodyFont)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(increaseContrast ? 0.14 : 0.08))
                )
                .focused($isInputFocused)

            HStack {
                Button("キャンセル") {
                    isEditing = false
                    isInputFocused = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("保存") {
                    saveDraft()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(DesignTokens.toolsCyan)
                .disabled(draftTitle.trimmingCharacters(in: .whitespaces).isEmpty || draftBody.isEmpty)
            }
        }
    }

    private func categoryPill(title: String, category: String?) -> some View {
        let selected = selectedCategory == category
        return Button {
            selectedCategory = category
        } label: {
            Text(title)
                .font(DesignTokens.microFont)
                .foregroundStyle(selected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(selected ? DesignTokens.toolsCyan.opacity(0.28) : Color.white.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }

    private func snippetRow(_ item: SnippetItem) -> some View {
        HStack(spacing: DesignTokens.s8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(DesignTokens.primaryText)
                        .lineLimit(1)
                    if !item.shortcutKeyword.isEmpty {
                        Text(item.shortcutKeyword)
                            .font(DesignTokens.microFont)
                            .foregroundStyle(DesignTokens.toolsCyan)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(DesignTokens.toolsCyan.opacity(0.18)))
                    }
                }
                Text(item.body.replacingOccurrences(of: "\n", with: " "))
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button("コピー") {
                store.copyExpanded(item)
                onFeedback()
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)

            Button {
                store.moveUp(id: item.id)
            } label: {
                Image(systemName: "chevron.up").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.tertiaryText)
            .accessibilityLabel("上へ移動")

            Button {
                store.moveDown(id: item.id)
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.tertiaryText)
            .accessibilityLabel("下へ移動")

            Button {
                startEditing(item)
            } label: {
                Image(systemName: "pencil").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.secondaryText)
            .accessibilityLabel("\(item.title)を編集")

            Button {
                store.delete(id: item.id)
            } label: {
                Image(systemName: "trash").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.tertiaryText)
            .accessibilityLabel("\(item.title)を削除")
        }
        .padding(.horizontal, DesignTokens.s8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(increaseContrast ? 0.12 : 0.06))
        )
    }

    private func startNewSnippet() {
        editingID = nil
        draftTitle = ""
        draftKeyword = ""
        draftCategory = selectedCategory ?? "一般"
        draftBody = ""
        isEditing = true
        isInputFocused = true
    }

    private func startEditing(_ item: SnippetItem) {
        editingID = item.id
        draftTitle = item.title
        draftKeyword = item.shortcutKeyword
        draftCategory = item.category
        draftBody = item.body
        isEditing = true
        isInputFocused = true
    }

    private func saveDraft() {
        if let id = editingID, var existing = store.items.first(where: { $0.id == id }) {
            existing.title = draftTitle
            existing.shortcutKeyword = draftKeyword
            existing.category = draftCategory
            existing.body = draftBody
            store.update(existing)
        } else {
            store.add(
                title: draftTitle,
                body: draftBody,
                shortcutKeyword: draftKeyword,
                category: draftCategory
            )
        }
        isEditing = false
        isInputFocused = false
        onFeedback()
    }
}
