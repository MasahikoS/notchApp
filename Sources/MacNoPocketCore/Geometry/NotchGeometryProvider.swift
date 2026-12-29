import AppKit
import CoreGraphics
import Foundation

/// Strategy for choosing which screen hosts the notch / floating pill overlay.
public enum DisplaySelectionMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case builtInPreferred
    case activeCursor
    case primary

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .builtInPreferred:
            return "内蔵ディスプレイ優先（クラムシェル時は外部画面へ自動移行）"
        case .activeCursor:
            return "カーソルがあるディスプレイ"
        case .primary:
            return "メインディスプレイ"
        }
    }
}

/// Physical notch integration or detached floating pill fallback.
public enum OverlayPresentationMode: Equatable, Sendable {
    case notched(notchRect: CGRect)
    case floatingPill
}

/// Value-type snapshot of an NSScreen used for pure, testable geometry calculations.
public struct ScreenSnapshot: Equatable, Sendable {
    public let displayID: CGDirectDisplayID
    public let frame: CGRect
    public let visibleFrame: CGRect
    public let safeAreaTop: CGFloat
    public let auxiliaryTopLeftArea: CGRect?
    public let auxiliaryTopRightArea: CGRect?
    public let backingScaleFactor: CGFloat
    public let isBuiltIn: Bool
    public let localizedName: String

    public init(
        displayID: CGDirectDisplayID,
        frame: CGRect,
        visibleFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?,
        backingScaleFactor: CGFloat,
        isBuiltIn: Bool,
        localizedName: String
    ) {
        self.displayID = displayID
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTop = safeAreaTop
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
        self.backingScaleFactor = backingScaleFactor
        self.isBuiltIn = isBuiltIn
        self.localizedName = localizedName
    }

    @MainActor
    public init(screen: NSScreen) {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let displayID = number.map { CGDirectDisplayID($0.uint32Value) } ?? 0
        self.init(
            displayID: displayID,
            frame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTop: screen.safeAreaInsets.top,
            auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea,
            auxiliaryTopRightArea: screen.auxiliaryTopRightArea,
            backingScaleFactor: screen.backingScaleFactor,
            isBuiltIn: displayID != 0 && CGDisplayIsBuiltin(displayID) != 0,
            localizedName: screen.localizedName
        )
    }
}

/// Resolved notch or floating-pill geometry in global AppKit screen coordinates (bottom-left origin).
public struct NotchDisplayGeometry: Equatable, Sendable {
    public let displayID: CGDirectDisplayID
    public let displayName: String
    public let screenFrame: CGRect
    public let visibleFrame: CGRect
    public let menuBarHeight: CGFloat
    public let backingScaleFactor: CGFloat
    public let presentationMode: OverlayPresentationMode

    public init(
        displayID: CGDirectDisplayID,
        displayName: String,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        menuBarHeight: CGFloat,
        backingScaleFactor: CGFloat,
        presentationMode: OverlayPresentationMode
    ) {
        self.displayID = displayID
        self.displayName = displayName
        self.screenFrame = screenFrame
        self.visibleFrame = visibleFrame
        self.menuBarHeight = menuBarHeight
        self.backingScaleFactor = backingScaleFactor
        self.presentationMode = presentationMode
    }

    public var isNotched: Bool {
        if case .notched = presentationMode { return true }
        return false
    }

    public var notchWidth: CGFloat {
        if case .notched(let rect) = presentationMode { return rect.width }
        return 0
    }

    public var notchHeight: CGFloat {
        if case .notched(let rect) = presentationMode { return rect.height }
        return 0
    }

    public var summaryLabel: String {
        switch presentationMode {
        case .notched(let rect):
            return "\(displayName)・物理ノッチ（\(Int(rect.width))×\(Int(rect.height)) pt / @\(Int(backingScaleFactor))x）"
        case .floatingPill:
            return "\(displayName)・浮遊ピル（ノッチなし / @\(Int(backingScaleFactor))x）"
        }
    }

    /// Effective OS menu bar height used as a hard ceiling for collapsed triggers.
    public var effectiveMenuBarHeight: CGFloat {
        switch presentationMode {
        case .notched(let rect):
            let cap = menuBarHeight > 0 ? menuBarHeight : rect.height
            return max(20, min(rect.height, cap))
        case .floatingPill:
            return menuBarHeight > 0 ? menuBarHeight : DesignTokens.collapsedNotchMinHeight
        }
    }

    /// Top Safe Inset shared by ALL tabs so content can never intrude into the physical hardware notch.
    public func topSafeInset() -> CGFloat {
        switch presentationMode {
        case .notched(let notchRect):
            return notchRect.height + DesignTokens.expandedTopNotchExtraClearance
        case .floatingPill:
            return DesignTokens.s8
        }
    }

    /// Global AppKit frame for the resting (collapsed) hit/trigger region.
    /// - Notched displays: strictly equals the physical notch rectangle (zero visible UI, zero protruding wings).
    /// - Non-notched displays: centered minimal trigger inside the OS menu bar height (zero downward protrusion).
    public func collapsedPanelFrame(
        wingWidth: CGFloat = DesignTokens.collapsedNotchWingWidth
    ) -> CGRect {
        switch presentationMode {
        case .notched(let notchRect):
            let width = max(48, notchRect.width + max(0, wingWidth) * 2)
            let clampedWidth = min(width, max(notchRect.width, screenFrame.width - DesignTokens.s48))
            let height = effectiveMenuBarHeight
            let x = clampX(centerX: notchRect.midX, width: clampedWidth, margin: DesignTokens.s8)
            let y = screenFrame.maxY - height
            return CGRect(x: round(x), y: round(y), width: round(clampedWidth), height: round(height))

        case .floatingPill:
            let height = effectiveMenuBarHeight
            let width = min(DesignTokens.nonNotchedTriggerWidth, max(88, screenFrame.width - DesignTokens.s48))
            let x = clampX(centerX: screenFrame.midX, width: width, margin: DesignTokens.s12)
            let y = screenFrame.maxY - height
            return CGRect(x: round(x), y: round(y), width: round(width), height: round(height))
        }
    }

    /// Single unified fixed AppKit frame for the permanently mounted NSPanel.
    /// Anchored flush to the top-center of the screen so inner SwiftUI glass expands strictly downward.
    public func fixedPanelFrame() -> CGRect {
        expandedPanelFrame(contentSize: DesignTokens.unifiedExpandedBodySize)
    }

    /// Global AppKit frame for the expanded overlay panel (unified fixed size across ALL tabs).
    public func expandedPanelFrame(for tab: PocketTab) -> CGRect {
        expandedPanelFrame(contentSize: DesignTokens.expandedBodySize(for: tab))
    }

    /// Global AppKit frame for the expanded overlay panel anchored at the screen top-center.
    public func expandedPanelFrame(
        contentSize: CGSize = DesignTokens.expandedPanelSize
    ) -> CGRect {
        let maxBodyHeight = max(140, visibleFrame.height - DesignTokens.s48)
        let headerOverhead = topSafeInset() + DesignTokens.tabBarHeight + DesignTokens.s8 + DesignTokens.expandedBottomPadding

        switch presentationMode {
        case .notched(let notchRect):
            let ear = DesignTokens.expandedNotchShoulderRadius
            let desiredWidth = contentSize.width + 2 * ear
            let width = min(desiredWidth, max(320, screenFrame.width - DesignTokens.s48))
            let bodyHeight = min(contentSize.height, max(120, maxBodyHeight - headerOverhead))
            let totalHeight = headerOverhead + bodyHeight
            let x = clampX(centerX: notchRect.midX, width: width, margin: DesignTokens.s12)
            let y = screenFrame.maxY - totalHeight
            return CGRect(x: round(x), y: round(y), width: round(width), height: round(totalHeight))

        case .floatingPill:
            let barHeight = effectiveMenuBarHeight
            let width = min(contentSize.width, max(320, screenFrame.width - DesignTokens.s48))
            let bodyHeight = min(contentSize.height, max(120, maxBodyHeight - headerOverhead - DesignTokens.nonNotchedFloatingGap))
            let cardHeight = headerOverhead + bodyHeight
            let totalHeight = barHeight + DesignTokens.nonNotchedFloatingGap + cardHeight
            let x = clampX(centerX: screenFrame.midX, width: width, margin: DesignTokens.s12)
            let y = screenFrame.maxY - totalHeight
            return CGRect(x: round(x), y: round(y), width: round(width), height: round(totalHeight))
        }
    }

    /// Vertical top offset of the expanded glass card inside `fixedPanelFrame()` (top-left SwiftUI coords).
    public func expandedCardTopOffset() -> CGFloat {
        switch presentationMode {
        case .notched:
            return 0
        case .floatingPill:
            return effectiveMenuBarHeight + DesignTokens.nonNotchedFloatingGap
        }
    }

    /// Size of the expanded glass card inside `fixedPanelFrame()`.
    public func expandedCardSize() -> CGSize {
        let panelSize = fixedPanelFrame().size
        switch presentationMode {
        case .notched:
            return panelSize
        case .floatingPill:
            return CGSize(
                width: panelSize.width,
                height: max(120, panelSize.height - effectiveMenuBarHeight - DesignTokens.nonNotchedFloatingGap)
            )
        }
    }

    /// Inner body content height guaranteed below `topSafeInset() + tabBarHeight + s8` and above `expandedBottomPadding`.
    public func expandedBodyContentHeight() -> CGFloat {
        let cardHeight = expandedCardSize().height
        return max(
            100,
            cardHeight - topSafeInset() - DesignTokens.tabBarHeight - DesignTokens.s8 - DesignTokens.expandedBottomPadding
        )
    }

    /// Collapsed hover/drag trigger rect in SwiftUI top-left coordinates inside `fixedPanelFrame()`.
    public func collapsedTriggerRectInPanel() -> CGRect {
        let panelFrame = fixedPanelFrame()
        let collapsed = collapsedPanelFrame(wingWidth: 0)
        return CGRect(
            x: round(collapsed.minX - panelFrame.minX),
            y: round(panelFrame.maxY - collapsed.maxY),
            width: collapsed.width,
            height: collapsed.height
        )
    }

    private func clampX(centerX: CGFloat, width: CGFloat, margin: CGFloat) -> CGFloat {
        let minX = screenFrame.minX + margin
        let maxX = max(minX, screenFrame.maxX - margin - width)
        return min(maxX, max(minX, centerX - width / 2))
    }

    public static let fallback = NotchDisplayGeometry(
        displayID: 0,
        displayName: "Display",
        screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 876),
        menuBarHeight: 24,
        backingScaleFactor: 2.0,
        presentationMode: .floatingPill
    )
}

/// Event-driven display geometry tracker.
/// Properly converts global `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` coordinates
/// relative to `screen.frame` and handles clamshell, hot-plug, and scale changes.
@MainActor
public final class NotchGeometryProvider {
    public private(set) var currentGeometry: NotchDisplayGeometry
    public var selectionMode: DisplaySelectionMode {
        didSet {
            if selectionMode != oldValue {
                refresh()
            }
        }
    }
    public var onGeometryChanged: ((NotchDisplayGeometry) -> Void)?

    nonisolated(unsafe) private var screenObserver: NSObjectProtocol?
    nonisolated(unsafe) private var wakeObserver: NSObjectProtocol?
    nonisolated(unsafe) private var spaceObserver: NSObjectProtocol?

    public init(selectionMode: DisplaySelectionMode = .builtInPreferred) {
        self.selectionMode = selectionMode
        self.currentGeometry = Self.resolveCurrentGeometry(mode: selectionMode)
        installObservers()
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
    }

    /// Computes notch or floating-pill geometry purely from a screen snapshot.
    /// `auxiliaryTopLeftArea` and `auxiliaryTopRightArea` are in global screen coordinates (bottom-left origin),
    /// so offsets are always derived by subtracting `snapshot.frame.minX`.
    public static func computeGeometry(from snapshot: ScreenSnapshot) -> NotchDisplayGeometry {
        let menuBarHeight = max(0, snapshot.frame.maxY - snapshot.visibleFrame.maxY)

        if let leftArea = snapshot.auxiliaryTopLeftArea,
           let rightArea = snapshot.auxiliaryTopRightArea {
            let localLeftMaxX = leftArea.maxX - snapshot.frame.minX
            let localRightMinX = rightArea.minX - snapshot.frame.minX
            let notchWidth = localRightMinX - localLeftMaxX
            let notchHeight = max(leftArea.height, rightArea.height, snapshot.safeAreaTop)

            if notchWidth > 0, notchHeight > 0 {
                let globalNotchRect = CGRect(
                    x: snapshot.frame.minX + localLeftMaxX,
                    y: snapshot.frame.maxY - notchHeight,
                    width: notchWidth,
                    height: notchHeight
                )
                return NotchDisplayGeometry(
                    displayID: snapshot.displayID,
                    displayName: snapshot.localizedName,
                    screenFrame: snapshot.frame,
                    visibleFrame: snapshot.visibleFrame,
                    menuBarHeight: max(menuBarHeight, notchHeight),
                    backingScaleFactor: snapshot.backingScaleFactor,
                    presentationMode: .notched(notchRect: globalNotchRect)
                )
            }
        }

        return NotchDisplayGeometry(
            displayID: snapshot.displayID,
            displayName: snapshot.localizedName,
            screenFrame: snapshot.frame,
            visibleFrame: snapshot.visibleFrame,
            menuBarHeight: menuBarHeight,
            backingScaleFactor: snapshot.backingScaleFactor,
            presentationMode: .floatingPill
        )
    }

    public func refresh() {
        let updated = Self.resolveCurrentGeometry(mode: selectionMode)
        if updated != currentGeometry {
            currentGeometry = updated
            onGeometryChanged?(updated)
        }
    }

    private func installObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    private static func resolveCurrentGeometry(mode: DisplaySelectionMode) -> NotchDisplayGeometry {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            return .fallback
        }

        let target: NSScreen
        switch mode {
        case .builtInPreferred:
            target = screens.first(where: { screen in
                let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                return num.map { CGDisplayIsBuiltin(CGDirectDisplayID($0.uint32Value)) != 0 } ?? false
            }) ?? NSScreen.main ?? screens[0]

        case .activeCursor:
            let mouseLocation = NSEvent.mouseLocation
            target = screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
                ?? NSScreen.main
                ?? screens[0]

        case .primary:
            target = NSScreen.main ?? screens[0]
        }

        return computeGeometry(from: ScreenSnapshot(screen: target))
    }
}
