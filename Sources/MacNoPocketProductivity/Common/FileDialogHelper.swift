import AppKit
import MacNoPocketCore
import UniformTypeIdentifiers

/// Presents NSOpenPanel / NSSavePanel safely while preventing overlay auto-collapse (Spec §1.4).
@MainActor
public enum FileDialogHelper {
    public static func pickFiles(
        shellState: PocketShellState,
        allowedContentTypes: [UTType],
        allowsMultipleSelection: Bool = true,
        title: String
    ) -> [URL] {
        shellState.isPopoverOrMenuPresented = true
        defer { shellState.isPopoverOrMenuPresented = false }

        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = allowsMultipleSelection
        panel.allowedContentTypes = allowedContentTypes
        panel.resolvesAliases = true

        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.urls : []
    }

    public static func pickFolder(
        shellState: PocketShellState,
        title: String
    ) -> URL? {
        shellState.isPopoverOrMenuPresented = true
        defer { shellState.isPopoverOrMenuPresented = false }

        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    public static func savePDF(
        shellState: PocketShellState,
        suggestedFileName: String = "merged.pdf"
    ) -> URL? {
        shellState.isPopoverOrMenuPresented = true
        defer { shellState.isPopoverOrMenuPresented = false }

        let panel = NSSavePanel()
        panel.title = "結合した PDF を保存"
        panel.nameFieldStringValue = suggestedFileName
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true

        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }
}
