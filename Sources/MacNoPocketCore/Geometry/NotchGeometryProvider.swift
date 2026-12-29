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

    /// Global AppKit frame for the resting (collapsed) overlay panel.
    /// Strictly stays within the OS menu bar height on both notched and non-notched displays
    /// so it never protrudes downward over app windows while collapsed.
    public func collapsedPanelFrame(
        wingWidth: CGFloat = DesignTokens.collapsedNotchWingWidth
    ) -> CGRect {
        switch presentationMode {
        case .notched(let notchRect):
            let shoulder = DesignTokens.collapsedNotchShoulderRadius
            let desiredWidth = notchRect.width + 2 * wingWidth + 2 * shoulder
            let clampedWidth = min(desiredWidth, max(notchRect.width + 64, screenFrame.width - DesignTokens.s48))
            let barCap = menuBarHeight > 0 ? menuBarHeight : notchRect.height
            let height = max(20, min(notchRect.height, barCap))
            let x = clampX(centerX: notchRect.midX, width: clampedWidth, margin: DesignTokens.s8)
            let y = screenFrame.maxY - height
            return CGRect(x: round(x), y: round(y), width: round(clampedWidth), height: round(height))

        case .floatingPill:
            let effectiveBarHeight = menuBarHeight > 0 ? menuBarHeight : DesignTokens.collapsedNotchMinHeight
            let verticalInset: CGFloat = effectiveBarHeight >= 24 ? 2 : 1
            let height = min(DesignTokens.floatingPillHeight, max(18, effectiveBarHeight - verticalInset * 2))
            let width = min(DesignTokens.floatingPillWidth, max(140, screenFrame.width - DesignTokens.s48))
            let x = clampX(centerX: screenFrame.midX, width: width, margin: DesignTokens.s12)
            let y = screenFrame.maxY - effectiveBarHeight + floor((effectiveBarHeight - height) / 2)
            return CGRect(x: round(x), y: round(y), width: round(width), height: round(height))
        }
    }

    /// Global AppKit frame for the expanded overlay panel sized dynamically for the active tab.
    public func expandedPanelFrame(for tab: PocketTab) -> CGRect {
        expandedPanelFrame(contentSize: DesignTokens.expandedBodySize(for: tab))
    }

    /// Global AppKit frame for the expanded overlay panel.
    public func expandedPanelFrame(
        contentSize: CGSize = DesignTokens.expandedPanelSize
    ) -> CGRect {
        let maxBodyHeight = max(140, visibleFrame.height - DesignTokens.s48)

        switch presentationMode {
        case .notched(let notchRect):
            let ear = DesignTokens.expandedNotchShoulderRadius
            let desiredWidth = contentSize.width + 2 * ear
            let width = min(desiredWidth, max(320, screenFrame.width - DesignTokens.s48))
            let bodyHeight = min(contentSize.height, maxBodyHeight)
            let totalHeight = notchRect.height + bodyHeight
            let x = clampX(centerX: notchRect.midX, width: width, margin: DesignTokens.s12)
            let y = screenFrame.maxY - totalHeight
            return CGRect(x: round(x), y: round(y), width: round(width), height: round(totalHeight))

        case .floatingPill:
            let width = min(contentSize.width, max(320, screenFrame.width - DesignTokens.s48))
            let totalHeight = min(contentSize.height + DesignTokens.floatingExpandedHeaderHeight, maxBodyHeight)
            let x = clampX(centerX: screenFrame.midX, width: width, margin: DesignTokens.s12)
            let y = screenFrame.maxY - menuBarHeight - DesignTokens.floatingPillTopOffset - totalHeight
            return CGRect(x: round(x), y: round(y), width: round(width), height: round(totalHeight))
        }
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
