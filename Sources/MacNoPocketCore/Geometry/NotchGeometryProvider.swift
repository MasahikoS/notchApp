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
///
/// All hit rects (`collapsedGlobalHitRect`, `expandedGlobalHitRect`) use the exact same global
/// bottom-left coordinate space as `NSEvent.mouseLocation`, `screen.frame`, `auxiliaryTopLeftArea`,
/// and `auxiliaryTopRightArea` so multi-monitor and negative-X setups never drift.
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

    private var anchorCenterX: CGFloat {
        if case .notched(let rect) = presentationMode { return rect.midX }
        return screenFrame.midX
    }

    public var summaryLabel: String {
        switch presentationMode {
        case .notched(let rect):
            return "\(displayName)・物理ノッチ（\(Int(rect.width))×\(Int(rect.height)) pt / @\(Int(backingScaleFactor))x）"
        case .floatingPill:
            return "\(displayName)・浮遊ピル（ノッチなし / @\(Int(backingScaleFactor))x）"
        }
    }

    /// Effective OS menu bar height used as a hard ceiling for collapsed triggers and top clearance.
    public var effectiveMenuBarHeight: CGFloat {
        switch presentationMode {
        case .notched(let rect):
            let cap = menuBarHeight > 0 ? menuBarHeight : rect.height
            return max(20, max(rect.height, cap))
        case .floatingPill:
            return menuBarHeight > 0 ? menuBarHeight : DesignTokens.collapsedNotchMinHeight
        }
    }

    /// Top Safe Inset shared by ALL tabs so content can never intrude into the physical hardware notch,
    /// while keeping the gap between the notch bottom and tab bar tight (4–8pt).
    public func topSafeInset() -> CGFloat {
        switch presentationMode {
        case .notched(let notchRect):
            return notchRect.height + DesignTokens.expandedTopNotchExtraClearance
        case .floatingPill:
            return DesignTokens.s8
        }
    }

    /// Exact physical notch rect (zero wings) on notched displays, or centered menu-bar trigger on non-notched displays.
    public func collapsedPanelFrame(
        wingWidth: CGFloat = DesignTokens.collapsedNotchWingWidth
    ) -> CGRect {
        switch presentationMode {
        case .notched(let notchRect):
            let width = max(48, notchRect.width + max(0, wingWidth) * 2)
            let clampedWidth = min(width, max(notchRect.width, screenFrame.width - DesignTokens.s48))
            let height = notchRect.height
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

    /// Strict collapsed hover trigger rectangle in GLOBAL AppKit coordinates (bottom-left origin),
    /// matching `NSEvent.mouseLocation` directly with at most 0–2pt tolerance.
    public func collapsedGlobalHitRect(tolerance: CGFloat = 1.0) -> CGRect {
        let t = min(2.0, max(0.0, tolerance))
        switch presentationMode {
        case .notched(let notchRect):
            let minX = max(screenFrame.minX, notchRect.minX - t)
            let maxX = min(screenFrame.maxX, notchRect.maxX + t)
            let minY = max(screenFrame.maxY - effectiveMenuBarHeight, notchRect.minY - t)
            let maxY = screenFrame.maxY
            return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))

        case .floatingPill:
            let trigger = collapsedPanelFrame(wingWidth: 0)
            let minX = max(screenFrame.minX, trigger.minX - t)
            let maxX = min(screenFrame.maxX, trigger.maxX + t)
            return CGRect(x: minX, y: trigger.minY, width: max(0, maxX - minX), height: trigger.height)
        }
    }

    /// Size of the visible expanded black Dynamic Island card (excludes transparent overshoot margins).
    public func expandedCardSize(
        contentSize: CGSize = DesignTokens.unifiedExpandedBodySize
    ) -> CGSize {
        let maxBodyHeight = max(140, visibleFrame.height - DesignTokens.s48)
        let headerOverhead = topSafeInset() + DesignTokens.tabBarHeight + DesignTokens.tabBarToCardSpacing + DesignTokens.expandedBottomPadding

        switch presentationMode {
        case .notched:
            let ear = DesignTokens.expandedNotchShoulderRadius
            let desiredWidth = contentSize.width + 2 * ear
            let width = min(desiredWidth, max(320, screenFrame.width - DesignTokens.s48))
            let bodyHeight = min(contentSize.height, max(120, maxBodyHeight - headerOverhead))
            return CGSize(width: round(width), height: round(headerOverhead + bodyHeight))

        case .floatingPill:
            let width = min(contentSize.width, max(320, screenFrame.width - DesignTokens.s48))
            let bodyHeight = min(contentSize.height, max(120, maxBodyHeight - headerOverhead - DesignTokens.nonNotchedFloatingGap))
            return CGSize(width: round(width), height: round(headerOverhead + bodyHeight))
        }
    }

    /// Visible expanded black Dynamic Island rect in GLOBAL AppKit coordinates (bottom-left origin),
    /// excluding transparent spring overshoot margins.
    public func expandedGlobalHitRect(
        contentSize: CGSize = DesignTokens.unifiedExpandedBodySize
    ) -> CGRect {
        let cardSize = expandedCardSize(contentSize: contentSize)
        let topOffset = expandedCardTopOffset()
        let cardX = round(clampX(centerX: anchorCenterX, width: cardSize.width, margin: DesignTokens.s12))
        let cardMaxY = screenFrame.maxY - topOffset
        return CGRect(
            x: cardX,
            y: round(cardMaxY - cardSize.height),
            width: round(cardSize.width),
            height: round(cardSize.height)
        )
    }

    /// Returns true if a global pointer point sits inside the active expanded card, the collapsed
    /// trigger rect, or (for non-notched displays) the narrow gap directly connecting the two.
    public func isPointInsideExpandedInteractiveRegion(_ point: CGPoint, triggerTolerance: CGFloat = 1.0) -> Bool {
        let card = expandedGlobalHitRect()
        if card.contains(point) { return true }
        let trigger = collapsedGlobalHitRect(tolerance: triggerTolerance)
        if trigger.contains(point) { return true }
        if !isNotched {
            let bridge = CGRect(
                x: trigger.minX,
                y: card.maxY,
                width: trigger.width,
                height: max(0, trigger.minY - card.maxY)
            )
            if bridge.contains(point) { return true }
        }
        return false
    }

    /// Single unified fixed AppKit frame for the permanently mounted transparent NSPanel.
    /// Includes left/right/bottom overshoot breathing room for the 0.78 expand spring while staying
    /// flush to `screenFrame.maxY` and symmetrically centered on the physical notch.
    public func fixedPanelFrame() -> CGRect {
        expandedPanelFrame(contentSize: DesignTokens.unifiedExpandedBodySize)
    }

    /// Global AppKit frame for the expanded overlay panel (unified fixed size across ALL tabs).
    public func expandedPanelFrame(for tab: PocketTab) -> CGRect {
        expandedPanelFrame(contentSize: DesignTokens.expandedBodySize(for: tab))
    }

    /// Global AppKit frame for the fixed panel including transparent overshoot margins.
    public func expandedPanelFrame(
        contentSize: CGSize = DesignTokens.expandedPanelSize
    ) -> CGRect {
        let cardRect = expandedGlobalHitRect(contentSize: contentSize)
        let hMargin = DesignTokens.morphOvershootHorizontalMargin
        let bMargin = DesignTokens.morphOvershootBottomMargin
        let minY = round(cardRect.minY - bMargin)
        return CGRect(
            x: round(cardRect.minX - hMargin),
            y: minY,
            width: round(cardRect.width + 2 * hMargin),
            height: round(screenFrame.maxY - minY)
        )
    }

    /// Vertical top offset of the expanded black card inside `fixedPanelFrame()` (top-left SwiftUI coords).
    public func expandedCardTopOffset() -> CGFloat {
        switch presentationMode {
        case .notched:
            return 0
        case .floatingPill:
            return effectiveMenuBarHeight + DesignTokens.nonNotchedFloatingGap
        }
    }

    /// Expanded black card rect in SwiftUI top-left coordinates inside `fixedPanelFrame()`.
    public func expandedCardRectInPanel() -> CGRect {
        let panel = fixedPanelFrame()
        let card = expandedGlobalHitRect()
        return CGRect(
            x: round(card.minX - panel.minX),
            y: round(panel.maxY - card.maxY),
            width: card.width,
            height: card.height
        )
    }

    /// Inner body content height guaranteed below `topSafeInset() + tabBarHeight + tabBarToCardSpacing` and above `expandedBottomPadding`.
    public func expandedBodyContentHeight() -> CGFloat {
        let cardHeight = expandedCardSize().height
        return max(
            100,
            cardHeight - topSafeInset() - DesignTokens.tabBarHeight - DesignTokens.tabBarToCardSpacing - DesignTokens.expandedBottomPadding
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

/// Event-driven display geometry tracker preserving exact global AppKit bottom-left coordinates.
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

    /// Computes exact notch or floating-pill geometry purely in global bottom-left coordinates.
    public static func computeGeometry(from snapshot: ScreenSnapshot) -> NotchDisplayGeometry {
        let visibleMenuBarHeight = max(0, snapshot.frame.maxY - snapshot.visibleFrame.maxY)

        if let leftArea = snapshot.auxiliaryTopLeftArea,
           let rightArea = snapshot.auxiliaryTopRightArea {
            let leftMaxX = leftArea.maxX
            let rightMinX = rightArea.minX
            let notchWidth = rightMinX - leftMaxX
            let auxHeight = max(leftArea.height, rightArea.height)
            let physicalNotchHeight = snapshot.safeAreaTop > 0
                ? min(snapshot.safeAreaTop, auxHeight)
                : auxHeight

            if notchWidth > 0, physicalNotchHeight > 0 {
                let globalNotchRect = CGRect(
                    x: leftMaxX,
                    y: snapshot.frame.maxY - physicalNotchHeight,
                    width: notchWidth,
                    height: physicalNotchHeight
                )
                return NotchDisplayGeometry(
                    displayID: snapshot.displayID,
                    displayName: snapshot.localizedName,
                    screenFrame: snapshot.frame,
                    visibleFrame: snapshot.visibleFrame,
                    menuBarHeight: max(visibleMenuBarHeight, auxHeight, physicalNotchHeight),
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
            menuBarHeight: visibleMenuBarHeight,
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
