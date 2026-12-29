import MacNoPocketCore
import SwiftUI

/// Tab 2 (`ツール`) container switching cleanly between Clipboard, Snippets, OCR, Image Converter, and PDF Merger.
public struct ToolsTabView: View {
    @Bindable public var coordinator: ProductivityCoordinator
    public let shellState: PocketShellState
    public let increaseContrast: Bool

    public init(
        coordinator: ProductivityCoordinator,
        shellState: PocketShellState,
        increaseContrast: Bool
    ) {
        self.coordinator = coordinator
        self.shellState = shellState
        self.increaseContrast = increaseContrast
    }

    public var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: DesignTokens.s4) {
                ForEach(ProductivityToolTab.allCases) { tool in
                    let isSelected = coordinator.activeToolTab == tool
                    Button {
                        coordinator.activeToolTab = tool
                        coordinator.triggerFeedback()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tool.systemImage)
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            Text(tool.title)
                                .font(DesignTokens.microFont)
                        }
                        .foregroundStyle(isSelected ? DesignTokens.primaryText : DesignTokens.secondaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(isSelected ? DesignTokens.toolsCyan.opacity(0.28) : Color.white.opacity(0.05))
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? DesignTokens.toolsCyan.opacity(0.45) : Color.clear,
                                    lineWidth: 0.6
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            Group {
                switch coordinator.activeToolTab {
                case .clipboard:
                    ClipboardModuleView(
                        store: coordinator.clipboard,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                case .snippets:
                    SnippetModuleView(
                        store: coordinator.snippets,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                case .ocr:
                    OCRModuleView(
                        store: coordinator.ocr,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onSaveAsSnippet: { coordinator.saveOCRResultAsSnippet(text: $0) },
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                case .imageConverter:
                    ImageConverterModuleView(
                        store: coordinator.imageConverter,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                case .pdfMerger:
                    PDFMergerModuleView(
                        store: coordinator.pdfMerger,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onFeedback: { coordinator.triggerFeedback() }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .concentricCardSurface(increaseContrast: increaseContrast)
        }
    }
}
