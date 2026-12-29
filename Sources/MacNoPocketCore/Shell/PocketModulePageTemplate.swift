import SwiftUI

/// Unified page layout template shared across toolbar-based tabs so that:
/// 1. Every tab has an exact `36pt` fixed-height toolbar (`alignment: .center`).
/// 2. Left-aligned primary action buttons (`+ ファイルを追加`, `+ PDF・画像を追加`, `+ 画像を追加`, etc.)
///    share pixel-identical X/Y coordinates regardless of pickers, sliders, or badges beside them.
/// 3. The main content region starts at the exact same Y coordinate and padding on every tab.
public struct PocketModulePageTemplate<Toolbar: View, Content: View>: View {
    private let toolbar: Toolbar
    private let content: Content

    public init(
        @ViewBuilder toolbar: () -> Toolbar,
        @ViewBuilder content: () -> Content
    ) {
        self.toolbar = toolbar()
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.moduleToolbarContentSpacing) {
            HStack(alignment: .center, spacing: DesignTokens.s8) {
                toolbar
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: DesignTokens.moduleToolbarHeight, alignment: .center)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, DesignTokens.moduleHorizontalPadding)
        .padding(.top, DesignTokens.moduleTopPadding)
        .padding(.bottom, DesignTokens.moduleBottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
    }
}
