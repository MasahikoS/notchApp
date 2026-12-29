import AppKit
import QuartzCore
import SwiftUI

/// Non-activating borderless floating panel anchored at NSStatusWindowLevel (25).
@MainActor
public final class PocketOverlayPanel: NSPanel {
    public var allowsKeyFocus: Bool = false
    public var onEscapePressed: (() -> Void)?

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    public override var canBecomeKey: Bool {
        allowsKeyFocus
    }

    public override var canBecomeMain: Bool {
        false
    }

    public override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }
}

/// Container NSView handling hover tracking areas, click-through silhouette hit-testing,
/// and spring-loaded drag entry without any polling timers.
@MainActor
public final class InteractiveTrackingContainerView: NSView {
    public var silhouettePathProvider: ((CGRect, Bool) -> CGPath)?
    public var onPointerEntered: (() -> Void)?
    public var onPointerExited: (() -> Void)?
    public var onDragEntered: (() -> Void)?
    public var onDragExited: (() -> Void)?
    public var onDragPerformed: (([URL]) -> Void)?

    private var trackingArea: NSTrackingArea?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        registerForDraggedTypes([.fileURL, .URL, .string])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        guard bounds.contains(localPoint) else { return nil }

        if let path = silhouettePathProvider?(bounds, isFlipped), !path.contains(localPoint) {
            return nil
        }

        return super.hitTest(point)
    }

    public override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onPointerEntered?()
    }

    public override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onPointerExited?()
    }

    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        onDragEntered?()
        // Never request .move; source files must never be moved or deleted (Spec §2.1).
        return .copy
    }

    public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        return .copy
    }

    public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        onDragExited?()
    }

    public override func draggingEnded(_ sender: any NSDraggingInfo) {
        onDragExited?()
    }

    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        onDragPerformed?(urls)
        onDragExited?()
        return true
    }
}

/// Manages the overlay NSPanel lifecycle, hover delay/hysteresis, keyboard shortcuts,
/// outside-click dismissal, screen sleep cleanup, and frame synchronization.
@MainActor
public final class OverlayPanelController {
    public enum ExpandReason {
        case hover
        case click
        case drag
        case menu
    }

    public enum CollapseReason {
        case hoverExit
        case outsideClick
        case escape
        case menu
        case sleep
    }

    public let panel: PocketOverlayPanel
    public let shellState: PocketShellState
    public let preferences: CorePreferences
    public let geometryProvider: NotchGeometryProvider
    public let haptics: HapticsService
    public let accessibility: AccessibilityMonitor
    public var onOpenSettings: (() -> Void)?
    public var onFilesDropped: (([URL]) -> Void)?
    public var onExpandedChanged: ((Bool) -> Void)?
    public var onSelectedTabChanged: ((PocketTab) -> Void)?

    private let containerView: InteractiveTrackingContainerView
    private let hostingView: NSHostingView<PocketRootView>
    private let slots: PocketModuleSlots

    private var hoverOpenTask: Task<Void, Never>?
    private var hoverExitTask: Task<Void, Never>?
    private var panelShrinkTask: Task<Void, Never>?

    nonisolated(unsafe) private var outsideClickMonitor: Any?
    nonisolated(unsafe) private var localKeyMonitor: Any?
    nonisolated(unsafe) private var sleepObservers: [NSObjectProtocol] = []

    public init(
        shellState: PocketShellState,
        preferences: CorePreferences,
        geometryProvider: NotchGeometryProvider,
        haptics: HapticsService,
        accessibility: AccessibilityMonitor,
        slots: PocketModuleSlots = PocketModuleSlots(),
        onOpenSettings: (() -> Void)? = nil
    ) {
        self.shellState = shellState
        self.preferences = preferences
        self.geometryProvider = geometryProvider
        self.haptics = haptics
        self.accessibility = accessibility
        self.slots = slots
        self.onOpenSettings = onOpenSettings

        let initialFrame = shellState.geometry.collapsedPanelFrame()
        self.panel = PocketOverlayPanel(contentRect: initialFrame)
        self.containerView = InteractiveTrackingContainerView(frame: NSRect(origin: .zero, size: initialFrame.size))

        var actions = PocketRootActions()
        let rootView = PocketRootView(
            state: shellState,
            preferences: preferences,
            accessibility: accessibility,
            actions: actions,
            slots: slots
        )
        self.hostingView = NSHostingView(rootView: rootView)
        self.hostingView.translatesAutoresizingMaskIntoConstraints = false

        containerView.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: containerView.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        panel.contentView = containerView

        // Wire callbacks now that stored properties are initialized.
        actions = PocketRootActions(
            onToggleExpand: { [weak self] in
                guard let self else { return }
                if self.shellState.isExpanded {
                    self.collapse(reason: .menu, force: true)
                } else {
                    self.expand(reason: .click)
                }
            },
            onSelectTab: { [weak self] tab in
                guard let self else { return }
                withAnimation(DesignTokens.tabAnimation(reduceMotion: self.accessibility.reduceMotion)) {
                    self.shellState.selectedTab = tab
                }
                self.haptics.trigger(.stateChange)
            },
            onTogglePin: { [weak self] in
                guard let self else { return }
                self.shellState.isPinned.toggle()
                self.haptics.trigger(.stateChange)
            },
            onOpenSettings: { [weak self] in
                self?.onOpenSettings?()
            }
        )
        self.hostingView.rootView = PocketRootView(
            state: shellState,
            preferences: preferences,
            accessibility: accessibility,
            actions: actions,
            slots: slots
        )

        wireContainerAndObservers()
    }

    deinit {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in sleepObservers {
            wsCenter.removeObserver(observer)
        }
    }

    public func show() {
        applyFrame(expanded: shellState.isExpanded)
        panel.orderFrontRegardless()
    }

    public func setSelectedTab(_ tab: PocketTab) {
        withAnimation(DesignTokens.tabAnimation(reduceMotion: accessibility.reduceMotion)) {
            shellState.selectedTab = tab
        }
    }

    public func toggleExpanded() {
        if shellState.isExpanded {
            collapse(reason: .menu, force: true)
        } else {
            expand(reason: .menu)
        }
    }

    public func togglePinned() {
        shellState.isPinned.toggle()
        haptics.trigger(.stateChange)
    }

    public func expand(reason: ExpandReason) {
        cancelHoverTasks()
        panelShrinkTask?.cancel()
        panelShrinkTask = nil

        if shellState.isExpanded {
            return
        }

        haptics.isEnabled = preferences.isHapticsEnabled
        geometryProvider.refresh()
        shellState.geometry = geometryProvider.currentGeometry

        let targetFrame = shellState.geometry.expandedPanelFrame(for: shellState.selectedTab)
        panel.allowsKeyFocus = true
        panel.setFrame(targetFrame, display: true)
        containerView.updateTrackingAreas()

        if reason == .click || reason == .menu {
            panel.makeKey()
            haptics.trigger(.stateChange)
        } else if reason == .hover {
            haptics.trigger(.hoverEnter)
        }

        withAnimation(DesignTokens.openAnimation(reduceMotion: accessibility.reduceMotion)) {
            shellState.isExpanded = true
        }
        onExpandedChanged?(true)

        installExpandedMonitors()
    }

    public func collapse(reason: CollapseReason, force: Bool = false) {
        cancelHoverTasks()

        if !force && (shellState.shouldPreventAutoCollapse || isFirstResponderTextEditing()) {
            return
        }
        guard shellState.isExpanded || force else { return }

        removeExpandedMonitors()

        if reason == .escape || reason == .menu {
            haptics.trigger(.stateChange)
        }

        withAnimation(DesignTokens.closeAnimation(reduceMotion: accessibility.reduceMotion)) {
            shellState.isExpanded = false
        }
        onExpandedChanged?(false)

        panelShrinkTask?.cancel()
        let reduceMotion = accessibility.reduceMotion
        if reduceMotion || reason == .sleep {
            finishCollapseFrameShrink()
        } else {
            panelShrinkTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard !Task.isCancelled else { return }
                self?.finishCollapseFrameShrink()
            }
        }
    }

    private func finishCollapseFrameShrink() {
        guard !shellState.isExpanded else { return }
        panel.allowsKeyFocus = false
        panel.resignKey()
        let collapsedFrame = shellState.geometry.collapsedPanelFrame()
        panel.setFrame(collapsedFrame, display: true)
        containerView.updateTrackingAreas()
    }

    private func wireContainerAndObservers() {
        panel.onEscapePressed = { [weak self] in
            self?.collapse(reason: .escape, force: true)
        }

        containerView.silhouettePathProvider = { [weak self] bounds, isFlipped in
            guard let self else { return CGPath(rect: bounds, transform: nil) }
            let silhouette = self.currentSilhouette()
            return silhouette.appKitCGPath(in: bounds, isFlipped: isFlipped)
        }

        containerView.onPointerEntered = { [weak self] in
            self?.handlePointerEntered()
        }
        containerView.onPointerExited = { [weak self] in
            self?.handlePointerExited()
        }
        containerView.onDragEntered = { [weak self] in
            guard let self else { return }
            self.shellState.isDraggingOverPanel = true
            self.expand(reason: .drag)
        }
        containerView.onDragExited = { [weak self] in
            guard let self else { return }
            self.shellState.isDraggingOverPanel = false
        }
        containerView.onDragPerformed = { [weak self] urls in
            guard let self else { return }
            self.haptics.isEnabled = self.preferences.isHapticsEnabled
            if !urls.isEmpty {
                self.onFilesDropped?(urls)
                self.haptics.trigger(.dropSuccess)
            }
        }

        geometryProvider.onGeometryChanged = { [weak self] updated in
            guard let self else { return }
            self.shellState.geometry = updated
            self.applyFrame(expanded: self.shellState.isExpanded)
        }

        shellState.onTabChanged = { [weak self] tab in
            self?.resizePanelForTabChange()
            self?.onSelectedTabChanged?(tab)
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let collapseNotifications: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in collapseNotifications {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.collapse(reason: .sleep, force: true)
                }
            }
            sleepObservers.append(token)
        }
    }

    private func handlePointerEntered() {
        hoverExitTask?.cancel()
        hoverExitTask = nil
        guard !shellState.isExpanded else { return }

        hoverOpenTask?.cancel()
        let delayNanos = UInt64(preferences.hoverOpenDelay * 1_000_000_000)
        hoverOpenTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            guard !Task.isCancelled else { return }
            self?.expand(reason: .hover)
        }
    }

    private func handlePointerExited() {
        hoverOpenTask?.cancel()
        hoverOpenTask = nil
        guard shellState.isExpanded else { return }
        guard !shellState.shouldPreventAutoCollapse && !isFirstResponderTextEditing() else { return }

        hoverExitTask?.cancel()
        let hysteresisNanos = UInt64(preferences.hoverExitHysteresis * 1_000_000_000)
        hoverExitTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: hysteresisNanos)
            guard !Task.isCancelled else { return }
            self?.collapse(reason: .hoverExit)
        }
    }

    private func cancelHoverTasks() {
        hoverOpenTask?.cancel()
        hoverOpenTask = nil
        hoverExitTask?.cancel()
        hoverExitTask = nil
    }

    private func installExpandedMonitors() {
        removeExpandedMonitors()

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.shellState.isExpanded else { return }
                let mouse = NSEvent.mouseLocation
                if !self.panel.frame.contains(mouse) {
                    self.collapse(reason: .outsideClick)
                }
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let keyCode = event.keyCode
            let hasCommand = event.modifierFlags.contains(.command)
            let chars = event.charactersIgnoringModifiers
            let handled = MainActor.assumeIsolated {
                guard self.shellState.isExpanded else { return false }
                return self.handleKeyDown(
                    keyCode: keyCode,
                    hasCommand: hasCommand,
                    charactersIgnoringModifiers: chars
                )
            }
            return handled ? nil : event
        }
    }

    private func removeExpandedMonitors() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func handleKeyDown(
        keyCode: UInt16,
        hasCommand: Bool,
        charactersIgnoringModifiers: String?
    ) -> Bool {
        // Esc always collapses (even when a control has focus).
        if keyCode == 53 {
            collapse(reason: .escape, force: true)
            return true
        }

        if isFirstResponderTextEditing() {
            return false
        }

        // Command+1..5 switches tabs.
        if hasCommand,
           let chars = charactersIgnoringModifiers,
           let digit = Int(chars),
           (1...5).contains(digit) {
            withAnimation(DesignTokens.tabAnimation(reduceMotion: accessibility.reduceMotion)) {
                shellState.selectTab(shortcutDigit: digit)
            }
            haptics.trigger(.stateChange)
            return true
        }

        // Left / Right arrows cycle tabs when not typing.
        if keyCode == 123 { // Left arrow
            withAnimation(DesignTokens.tabAnimation(reduceMotion: accessibility.reduceMotion)) {
                shellState.selectPreviousTab()
            }
            return true
        }
        if keyCode == 124 { // Right arrow
            withAnimation(DesignTokens.tabAnimation(reduceMotion: accessibility.reduceMotion)) {
                shellState.selectNextTab()
            }
            return true
        }

        return false
    }

    private func isFirstResponderTextEditing() -> Bool {
        guard let responder = panel.firstResponder else { return false }
        return responder is NSText || responder is NSTextView
    }

    private func applyFrame(expanded: Bool) {
        let frame = expanded
            ? shellState.geometry.expandedPanelFrame(for: shellState.selectedTab)
            : shellState.geometry.collapsedPanelFrame()
        panel.setFrame(frame, display: true)
        containerView.updateTrackingAreas()
    }

    private func resizePanelForTabChange() {
        guard shellState.isExpanded else { return }
        let targetFrame = shellState.geometry.expandedPanelFrame(for: shellState.selectedTab)
        guard panel.frame != targetFrame else { return }
        if accessibility.reduceMotion {
            panel.setFrame(targetFrame, display: true)
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.20
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        }
        containerView.updateTrackingAreas()
    }

    private func currentSilhouette() -> OverlaySilhouetteShape {
        let geo = shellState.geometry
        if shellState.isExpanded {
            return OverlaySilhouetteShape(
                isNotched: geo.isNotched,
                isExpanded: true,
                notchWidth: geo.notchWidth,
                notchHeight: geo.notchHeight,
                shoulderRadius: geo.isNotched ? DesignTokens.expandedNotchShoulderRadius : 0,
                bottomCornerRadius: DesignTokens.expandedOuterRadius
            )
        } else {
            return OverlaySilhouetteShape(
                isNotched: geo.isNotched,
                isExpanded: false,
                notchWidth: geo.notchWidth,
                notchHeight: geo.notchHeight,
                shoulderRadius: geo.isNotched ? DesignTokens.collapsedNotchShoulderRadius : 0,
                bottomCornerRadius: geo.isNotched
                    ? DesignTokens.collapsedNotchBottomRadius
                    : DesignTokens.floatingPillCornerRadius
            )
        }
    }
}
