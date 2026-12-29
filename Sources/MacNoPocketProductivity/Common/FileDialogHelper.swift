import AppKit
import MacNoPocketCore
import UniformTypeIdentifiers

/// Centralized modal file dialog helper (`presentOpenPanel` / `presentSavePanel`).
/// Temporarily hides/suspends the notch overlay `NSPanel` while dialogs are open so the overlay
/// never blocks the dialog's search bar, path bar, or top items, centers the panel inside the
/// target display's `visibleFrame`, and restores the original tab upon completion or cancel.
@MainActor
public enum FileDialogHelper {
    @discardableResult
    public static func presentOpenPanel(
        shellState: PocketShellState,
        restoreTab: PocketTab? = nil,
        configure: (NSOpenPanel) -> Void
    ) -> [URL] {
        let originalTab = restoreTab ?? shellState.selectedTab
        shellState.isPopoverOrMenuPresented = true
        let wasExpanded = shellState.onBeginModalPanelSuspension?() ?? {
            let expanded = shellState.isExpanded
            shellState.isSuspendedForModalPanel = true
            return expanded
        }()

        defer {
            shellState.isPopoverOrMenuPresented = false
            if let onEnd = shellState.onEndModalPanelSuspension {
                onEnd(wasExpanded, originalTab)
            } else {
                shellState.isSuspendedForModalPanel = false
            }
        }

        let panel = NSOpenPanel()
        configure(panel)
        positionPanelCentered(panel, geometry: shellState.geometry)

        NSApplication.shared.activate()
        panel.makeKeyAndOrderFront(nil)
        return panel.runModal() == .OK ? panel.urls : []
    }

    @discardableResult
    public static func presentSavePanel(
        shellState: PocketShellState,
        restoreTab: PocketTab? = nil,
        configure: (NSSavePanel) -> Void
    ) -> URL? {
        let originalTab = restoreTab ?? shellState.selectedTab
        shellState.isPopoverOrMenuPresented = true
        let wasExpanded = shellState.onBeginModalPanelSuspension?() ?? {
            let expanded = shellState.isExpanded
            shellState.isSuspendedForModalPanel = true
            return expanded
        }()

        defer {
            shellState.isPopoverOrMenuPresented = false
            if let onEnd = shellState.onEndModalPanelSuspension {
                onEnd(wasExpanded, originalTab)
            } else {
                shellState.isSuspendedForModalPanel = false
            }
        }

        let panel = NSSavePanel()
        configure(panel)
        positionPanelCentered(panel, geometry: shellState.geometry)

        NSApplication.shared.activate()
        panel.makeKeyAndOrderFront(nil)
        return panel.runModal() == .OK ? panel.url : nil
    }

    public static func pickFiles(
        shellState: PocketShellState,
        allowedContentTypes: [UTType],
        allowsMultipleSelection: Bool = true,
        title: String
    ) -> [URL] {
        presentOpenPanel(shellState: shellState) { panel in
            panel.title = title
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = allowsMultipleSelection
            panel.allowedContentTypes = allowedContentTypes
            panel.resolvesAliases = true
        }
    }

    public static func pickFolder(
        shellState: PocketShellState,
        title: String
    ) -> URL? {
        presentOpenPanel(shellState: shellState) { panel in
            panel.title = title
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
        }.first
    }

    public static func savePDF(
        shellState: PocketShellState,
        suggestedFileName: String = "merged.pdf"
    ) -> URL? {
        presentSavePanel(shellState: shellState) { panel in
            panel.title = "結合した PDF を保存"
            panel.nameFieldStringValue = suggestedFileName
            panel.allowedContentTypes = [.pdf]
            panel.canCreateDirectories = true
        }
    }

    private static func positionPanelCentered(_ panel: NSPanel, geometry: NotchDisplayGeometry) {
        let targetVisibleFrame: CGRect = {
            if let matchedScreen = NSScreen.screens.first(where: { screen in
                let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                return number.map { CGDirectDisplayID($0.uint32Value) == geometry.displayID } ?? false
            }) {
                return matchedScreen.visibleFrame
            }
            return geometry.visibleFrame
        }()

        let applyOrigin: @MainActor () -> Void = {
            let currentSize = panel.frame.size
            let width = currentSize.width >= 480 ? currentSize.width : 760
            let height = currentSize.height >= 360 ? currentSize.height : 480
            let x = round(targetVisibleFrame.midX - width / 2)
            let centeredY = round(targetVisibleFrame.midY - height / 2)
            let maxYOrigin = targetVisibleFrame.maxY - 24 - height
            let minYOrigin = targetVisibleFrame.minY + 16
            let clampedY = max(minYOrigin, min(maxYOrigin, centeredY))
            let clampedX = max(targetVisibleFrame.minX + 16, min(targetVisibleFrame.maxX - 16 - width, x))
            panel.setFrameOrigin(NSPoint(x: clampedX, y: clampedY))
        }

        applyOrigin()
        // Re-apply on the modal run loop so macOS autosaved panel frames cannot pull it into the notch area.
        RunLoop.main.perform(inModes: [.modalPanel, .common]) {
            MainActor.assumeIsolated {
                applyOrigin()
            }
        }
    }
}
