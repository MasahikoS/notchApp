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
        initialIsEditing: Bool = false,
        initialDraftTitle: String = "",
        initialDraftKeyword: String = "",
        initialDraftCategory: String = "一般",
        initialDraftBody: String = "",
        onFeedback: @escaping () -> Void
    ) {
        self.store = store
        self.shellState = shellState
        self.increaseContrast = increaseContrast
        self.onFeedback = onFeedback
        self._isEditing = State(initialValue: initialIsEditing)
        self._draftTitle = State(initialValue: initialDraftTitle)
        self._draftKeyword = State(initialValue: initialDraftKeyword)
        self._draftCategory = State(initialValue: initialDraftCategory)
        self._draftBody = State(initialValue: initialDraftBody)
    }

    public var body: some View {
        PocketModulePageTemplate {
            if isEditing {
                Text(editingID == nil ? "定型文を追加" : "定型文を編集")
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                Spacer(minLength: 0)
                Text("{{date}} {{date_jp}} {{time}} {{clipboard}}")
                    .font(DesignTokens.microFont)
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            } else {
                HStack(spacing: DesignTokens.s4) {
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
                .frame(height: DesignTokens.toolbarButtonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(DesignTokens.controlSurfaceStroke(increaseContrast: increaseContrast), lineWidth: 0.65)
                )

                Button {
                    startNewSnippet()
                } label: {
                    Label("追加", systemImage: "plus")
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan))
            }
        } content: {
            if isEditing {
                editorContent
            } else {
                listContent
            }
        }
        .onChange(of: isInputFocused) { _, focused in
            shellState.isTextInputActive = focused
        }
        .onDisappear {
            if isInputFocused {
                shellState.isTextInputActive = false
            }
        }
    }

    private var listContent: some View {
        VStack(spacing: DesignTokens.s8) {
            if !store.categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.s4) {
                        categoryPill(title: "すべて", category: nil)
                        ForEach(store.categories, id: \.self) { cat in
                            categoryPill(title: cat, category: cat)
                        }
                    }
                }
                .frame(height: 22)
            }

            let filtered = store.filteredSnippets(query: query, category: selectedCategory)
            if store.items.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "定型文がありません",
                    message: "よく使う文章やテンプレートをローカル保存できます。{{date}} / {{time}} の展開に対応。",
                    systemImage: "text.badge.plus",
                    accentColor: DesignTokens.toolsCyan,
                    actionTitle: "最初の定型文を作成"
                ) {
                    startNewSnippet()
                }
            } else if filtered.isEmpty {
                ModuleStateView(
                    state: .empty,
                    title: "一致する定型文がありません",
                    message: "検索キーワードまたはカテゴリを変更してください。",
                    systemImage: "magnifyingglass",
                    accentColor: DesignTokens.toolsCyan
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: DesignTokens.s4) {
                        ForEach(filtered) { item in
                            snippetRow(item)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var editorContent: some View {
        VStack(alignment: .leading, spacing: DesignTokens.s8) {
            HStack(spacing: DesignTokens.s8) {
                TextField("タイトル", text: $draftTitle)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .padding(.horizontal, DesignTokens.s8)
                    .frame(height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                    )
                    .focused($isInputFocused)

                TextField("短縮キーワード", text: $draftKeyword)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .padding(.horizontal, DesignTokens.s8)
                    .frame(width: 118, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                    )
                    .focused($isInputFocused)

                TextField("カテゴリ", text: $draftCategory)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.captionFont)
                    .foregroundStyle(DesignTokens.primaryText)
                    .padding(.horizontal, DesignTokens.s8)
                    .frame(width: 88, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(DesignTokens.controlSurfaceFill(increaseContrast: increaseContrast))
                    )
                    .focused($isInputFocused)
            }
            .fixedSize(horizontal: false, vertical: true)

            TextEditor(text: $draftBody)
                .font(DesignTokens.bodyFont)
                .scrollContentBackground(.hidden)
                .padding(DesignTokens.s4)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DesignTokens.innerCardFill(increaseContrast: increaseContrast))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(DesignTokens.innerCardStroke(increaseContrast: increaseContrast), lineWidth: 0.65)
                )
                .focused($isInputFocused)

            HStack {
                Button("キャンセル") {
                    isEditing = false
                    isInputFocused = false
                }
                .buttonStyle(PocketToolbarButtonStyle(increaseContrast: increaseContrast))

                Spacer()

                Button("保存") {
                    saveDraft()
                }
                .buttonStyle(PocketAccentButtonStyle(accent: DesignTokens.toolsCyan))
                .disabled(draftTitle.trimmingCharacters(in: .whitespaces).isEmpty || draftBody.isEmpty)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                        .fill(selected ? DesignTokens.toolsCyan.opacity(0.28) : Color.white.opacity(0.08))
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
                .fill(DesignTokens.innerCardFill(increaseContrast: increaseContrast))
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
