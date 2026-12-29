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
        ignoresMouseEvents = true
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

/// Container NSView handling click-through hit testing against the visible expanded card silhouette
/// and spring-loaded drag entry (while collapsed hover is driven strictly by global NSEvent coordinates).
@MainActor
public final class InteractiveTrackingContainerView: NSView {
    public var activeHitPathProvider: ((CGRect, Bool) -> CGPath)?
    public var activeDragRectProvider: ((CGRect, Bool) -> CGRect)?
    public var onDragEntered: (() -> Void)?
    public var onDragExited: (() -> Void)?
    public var onDragPerformed: (([URL]) -> Void)?

    private var isDragSessionInside: Bool = false

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        registerForDraggedTypes([.fileURL, .URL, .string])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        guard bounds.contains(localPoint) else { return nil }

        if let path = activeHitPathProvider?(bounds, isFlipped), !path.contains(localPoint) {
            return nil
        }

        return super.hitTest(point)
    }

    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let localPoint = convert(sender.draggingLocation, from: nil)
        let activeRect = activeDragRectProvider?(bounds, isFlipped) ?? bounds
        if activeRect.contains(localPoint) {
            isDragSessionInside = true
            onDragEntered?()
            // Never request .move; source files must never be moved or deleted.
            return .copy
        }
        isDragSessionInside = false
        return []
    }

    public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let localPoint = convert(sender.draggingLocation, from: nil)
        let activeRect = activeDragRectProvider?(bounds, isFlipped) ?? bounds
        if activeRect.contains(localPoint) {
            if !isDragSessionInside {
                isDragSessionInside = true
                onDragEntered?()
            }
            return .copy
        }
        if isDragSessionInside {
            isDragSessionInside = false
            onDragExited?()
        }
        return []
    }

    public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        if isDragSessionInside {
            isDragSessionInside = false
            onDragExited?()
        }
    }

    public override func draggingEnded(_ sender: any NSDraggingInfo) {
        if isDragSessionInside {
            isDragSessionInside = false
            onDragExited?()
        }
    }

    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let localPoint = convert(sender.draggingLocation, from: nil)
        let activeRect = activeDragRectProvider?(bounds, isFlipped) ?? bounds
        guard isDragSessionInside || activeRect.contains(localPoint) else {
            return false
        }
        let pasteboard = sender.draggingPasteboard
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        onDragPerformed?(urls)
        isDragSessionInside = false
        onDragExited?()
        return true
    }
}

/// Manages the single fixed-frame overlay `NSPanel` lifecycle, strict global-coordinate hover
/// sensing (`ignoresMouseEvents = true` at rest), staggered interruptible Dynamic Island morphing,
/// keyboard shortcuts, and sleep/lock suspension.
///
/// NOTE: `panel.setFrame` is NEVER called during expand, collapse, or tab switches — only on
/// initial `show()` and display geometry changes (`onGeometryChanged`).
@MainActor
public final class OverlayPanelController {
    public enum ExpandReason {
        case hover
        case click
        case drag
        case menu
        case modalRestore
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
    private var transitionStageTask: Task<Void, Never>?
    private var shellHideTask: Task<Void, Never>?
    private var lastCollapseStartedAt: ContinuousClock.Instant?
    private var isSystemAsleep: Bool = false

    nonisolated(unsafe) private var globalPointerMonitor: Any?
    nonisolated(unsafe) private var localPointerMonitor: Any?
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

        let fixedFrame = shellState.geometry.fixedPanelFrame()
        self.panel = PocketOverlayPanel(contentRect: fixedFrame)
        self.containerView = InteractiveTrackingContainerView(frame: NSRect(origin: .zero, size: fixedFrame.size))

        var actions = PocketRootActions()
        let rootView = PocketRootView(
            state: shellState,
            preferences: preferences,
            accessibility: accessibility,
            actions: actions,
            slots: slots
        )
        self.hostingView = NSHostingView(rootView: rootView)
        self.hostingView.sizingOptions = []
        self.hostingView.translatesAutoresizingMaskIntoConstraints = false

        containerView.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: containerView.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        panel.contentView = containerView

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
                self.setSelectedTab(tab)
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
        if let globalPointerMonitor {
            NSEvent.removeMonitor(globalPointerMonitor)
        }
        if let localPointerMonitor {
            NSEvent.removeMonitor(localPointerMonitor)
        }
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
        applyFixedDisplayFrame()
        panel.ignoresMouseEvents = !shellState.isExpanded
        panel.orderFrontRegardless()
        if !isSystemAsleep {
            installPointerMonitors()
        }
    }

    public func setSelectedTab(_ tab: PocketTab) {
        withAnimation(MotionTokens.tabSwitch(reduceMotion: accessibility.reduceMotion)) {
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

    /// Expands via Dynamic Island shape morphing from exact physical notch dimensions;
    /// freely interruptible mid-collapse without lock flags.
    public func expand(reason: ExpandReason) {
        cancelHoverTasks()
        transitionStageTask?.cancel()
        transitionStageTask = nil
        shellHideTask?.cancel()
        shellHideTask = nil
        lastCollapseStartedAt = nil

        let wasExpanded = shellState.isExpanded
        haptics.isEnabled = preferences.isHapticsEnabled

        if !wasExpanded {
            let previousFrame = shellState.geometry.fixedPanelFrame()
            geometryProvider.refresh()
            shellState.geometry = geometryProvider.currentGeometry
            if shellState.geometry.fixedPanelFrame() != previousFrame {
                applyFixedDisplayFrame()
            }

            shellState.isExpanded = true
            shellState.isExpandingMotion = true
            panel.ignoresMouseEvents = false
            panel.allowsKeyFocus = true
            onExpandedChanged?(true)
            installExpandedMonitors()

            if reason == .click || reason == .menu {
                panel.makeKey()
                haptics.trigger(.stateChange)
            } else if reason == .hover {
                haptics.trigger(.hoverEnter)
            }
        } else {
            shellState.isExpandingMotion = true
        }

        if accessibility.reduceMotion {
            shellState.isShellExpanded = true
            withAnimation(MotionTokens.reduceMotionFade) {
                shellState.isShellVisible = true
                shellState.isContentVisible = true
            }
        } else {
            // Ensure opaque black shell is mounted immediately inside the physical notch from frame 0.
            shellState.isShellVisible = true

            // Stage 1: morph outer black Dynamic Island shape downward from physical notch.
            withAnimation(MotionTokens.expand(reduceMotion: false)) {
                shellState.isShellExpanded = true
            }

            // Stage 2: reveal clipped content ~60ms later with opacity + scale + blur settle.
            transitionStageTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: MotionTokens.contentRevealDelay, clock: .continuous)
                guard !Task.isCancelled, let self, self.shellState.isExpanded else { return }
                withAnimation(MotionTokens.contentFadeIn(reduceMotion: false)) {
                    self.shellState.isContentVisible = true
                }
            }
        }
    }

    /// Collapses via content dissolve first, then tight black silhouette retraction back into the notch.
    public func collapse(reason: CollapseReason, force: Bool = false) {
        cancelHoverTasks()

        if !force && (shellState.shouldPreventAutoCollapse || isFirstResponderTextEditing()) {
            return
        }
        guard shellState.isExpanded || shellState.isShellExpanded || shellState.isShellVisible || force else { return }

        transitionStageTask?.cancel()
        transitionStageTask = nil
        shellHideTask?.cancel()
        shellHideTask = nil
        removeExpandedMonitors()

        if reason == .escape || reason == .menu {
            haptics.trigger(.stateChange)
        }

        shellState.isExpanded = false
        shellState.isExpandingMotion = false
        lastCollapseStartedAt = ContinuousClock.now
        panel.ignoresMouseEvents = true
        panel.allowsKeyFocus = false
        panel.resignKey()
        onExpandedChanged?(false)

        if accessibility.reduceMotion || reason == .sleep {
            withAnimation(MotionTokens.reduceMotionFade) {
                shellState.isContentVisible = false
                shellState.isShellVisible = false
            }
            shellState.isShellExpanded = false
        } else {
            // Stage 1: dissolve inner content quickly (0.09s) before outer silhouette contracts.
            withAnimation(MotionTokens.contentFadeOut(reduceMotion: false)) {
                shellState.isContentVisible = false
            }

            // Stage 2: retract solid black shape smoothly back into the physical notch (~80ms later).
            transitionStageTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: MotionTokens.shellCollapseDelay, clock: .continuous)
                guard !Task.isCancelled, let self, !self.shellState.isExpanded else { return }
                withAnimation(MotionTokens.collapse(reduceMotion: false)) {
                    self.shellState.isShellExpanded = false
                }
            }

            // Stage 3: hide resting shell once the 0.24s collapse spring settles completely.
            shellHideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: MotionTokens.shellHideAfterCollapseDelay, clock: .continuous)
                guard !Task.isCancelled, let self, !self.shellState.isExpanded, !self.shellState.isShellExpanded else { return }
                self.shellState.isShellVisible = false
            }
        }
    }

    /// Temporarily hides the overlay panel completely so NSOpenPanel / NSSavePanel stays unobstructed.
    public func suspendForModalPanel() -> Bool {
        let wasExpanded = shellState.isExpanded
        shellState.isSuspendedForModalPanel = true
        cancelHoverTasks()
        transitionStageTask?.cancel()
        transitionStageTask = nil
        shellHideTask?.cancel()
        shellHideTask = nil
        removeExpandedMonitors()

        panel.ignoresMouseEvents = true
        panel.allowsKeyFocus = false
        panel.resignKey()
        panel.orderOut(nil)

        shellState.isExpanded = false
        shellState.isExpandingMotion = false
        shellState.isContentVisible = false
        shellState.isShellExpanded = false
        shellState.isShellVisible = false

        if wasExpanded {
            onExpandedChanged?(false)
        }
        return wasExpanded
    }

    /// Brings the overlay panel back after NSOpenPanel / NSSavePanel completes or cancels.
    public func resumeAfterModalPanel(restoreExpanded: Bool, targetTab: PocketTab? = nil) {
        shellState.isSuspendedForModalPanel = false
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        if !isSystemAsleep {
            installPointerMonitors()
        }

        if restoreExpanded {
            if let targetTab, shellState.visibleTabs.contains(targetTab) {
                shellState.selectedTab = targetTab
            }
            expand(reason: .modalRestore)
        }
    }

    private func wireContainerAndObservers() {
        panel.onEscapePressed = { [weak self] in
            guard let self else { return }
            if self.shellState.onEscapeKeyPressed?() == true {
                return
            }
            self.collapse(reason: .escape, force: true)
        }

        shellState.onBeginModalPanelSuspension = { [weak self] in
            self?.suspendForModalPanel() ?? false
        }
        shellState.onEndModalPanelSuspension = { [weak self] restoreExpanded, targetTab in
            self?.resumeAfterModalPanel(restoreExpanded: restoreExpanded, targetTab: targetTab)
        }

        containerView.activeHitPathProvider = { [weak self] bounds, isFlipped in
            guard let self else { return CGPath(rect: bounds, transform: nil) }
            return self.activeHitPath(in: bounds, isFlipped: isFlipped)
        }
        containerView.activeDragRectProvider = { [weak self] bounds, isFlipped in
            guard let self else { return bounds }
            return self.activeDragRect(in: bounds, isFlipped: isFlipped)
        }

        containerView.onDragEntered = { [weak self] in
            guard let self, !self.shellState.isSuspendedForModalPanel else { return }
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
            self.applyFixedDisplayFrame()
        }

        shellState.onTabChanged = { [weak self] tab in
            self?.onSelectedTabChanged?(tab)
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let suspendNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in suspendNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isSystemAsleep = true
                    self.removePointerMonitors()
                    self.collapse(reason: .sleep, force: true)
                }
            }
            sleepObservers.append(token)
        }

        let resumeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in resumeNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isSystemAsleep = false
                    self.installPointerMonitors()
                }
            }
            sleepObservers.append(token)
        }
    }

    // MARK: - Strict Global-Coordinate Pointer Sensing

    private func installPointerMonitors() {
        guard globalPointerMonitor == nil, localPointerMonitor == nil else { return }

        globalPointerMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]
        ) { [weak self] event in
            let eventType = event.type
            Task { @MainActor [weak self] in
                self?.handlePointerEvent(
                    isDragging: eventType == .leftMouseDragged,
                    isLeftClick: eventType == .leftMouseDown
                )
            }
        }

        localPointerMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]
        ) { [weak self] event in
            let eventType = event.type
            MainActor.assumeIsolated {
                self?.handlePointerEvent(
                    isDragging: eventType == .leftMouseDragged,
                    isLeftClick: eventType == .leftMouseDown
                )
            }
            return event
        }
    }

    private func removePointerMonitors() {
        if let globalPointerMonitor {
            NSEvent.removeMonitor(globalPointerMonitor)
            self.globalPointerMonitor = nil
        }
        if let localPointerMonitor {
            NSEvent.removeMonitor(localPointerMonitor)
            self.localPointerMonitor = nil
        }
    }

    private func handlePointerEvent(isDragging: Bool, isLeftClick: Bool) {
        guard !shellState.isSuspendedForModalPanel else { return }

        let mouse = NSEvent.mouseLocation

        if !shellState.isExpanded && preferences.displaySelectionMode == .activeCursor {
            if !shellState.geometry.screenFrame.contains(mouse) {
                geometryProvider.refresh()
                shellState.geometry = geometryProvider.currentGeometry
            }
        }

        let geo = shellState.geometry
        let collapsedHit = geo.collapsedGlobalHitRect(tolerance: 1.0)
        let expandedHit = geo.expandedGlobalHitRect()

        if shellState.isExpanded {
            if geo.isPointInsideExpandedInteractiveRegion(mouse, triggerTolerance: 1.0) {
                hoverExitTask?.cancel()
                hoverExitTask = nil
            } else if !shellState.shouldPreventAutoCollapse && !isFirstResponderTextEditing() && hoverExitTask == nil {
                let hysteresisNanos = UInt64(preferences.hoverExitHysteresis * 1_000_000_000)
                hoverExitTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .nanoseconds(hysteresisNanos), clock: .continuous)
                    guard !Task.isCancelled, let self, self.shellState.isExpanded else { return }
                    let currentMouse = NSEvent.mouseLocation
                    if !self.shellState.geometry.isPointInsideExpandedInteractiveRegion(currentMouse, triggerTolerance: 1.0) {
                        self.collapse(reason: .hoverExit)
                    }
                    self.hoverExitTask = nil
                }
            }
            return
        }

        // Currently collapsed: allow seamless reversal if cursor re-enters during retraction.
        let isCollapsingMidFlight: Bool
        if shellState.isShellVisible {
            if shellState.isShellExpanded {
                isCollapsingMidFlight = true
            } else if let lastCollapseStartedAt {
                isCollapsingMidFlight = lastCollapseStartedAt.duration(to: ContinuousClock.now) < .milliseconds(260)
            } else {
                isCollapsingMidFlight = false
            }
        } else {
            isCollapsingMidFlight = false
        }

        if isCollapsingMidFlight && expandedHit.contains(mouse) {
            expand(reason: .hover)
            return
        }

        if collapsedHit.contains(mouse) {
            if isLeftClick {
                expand(reason: .click)
            } else if hoverOpenTask == nil {
                let delayNanos = UInt64(preferences.hoverOpenDelay * 1_000_000_000)
                hoverOpenTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .nanoseconds(delayNanos), clock: .continuous)
                    guard !Task.isCancelled, let self, !self.shellState.isExpanded, !self.shellState.isSuspendedForModalPanel else { return }
                    self.hoverOpenTask = nil
                    let currentMouse = NSEvent.mouseLocation
                    if self.shellState.geometry.collapsedGlobalHitRect(tolerance: 1.0).contains(currentMouse) {
                        self.expand(reason: isDragging ? .drag : .hover)
                    }
                }
            }
        } else {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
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
                if !self.shellState.geometry.expandedGlobalHitRect().contains(mouse) {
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
        if keyCode == 53 { // Escape: close inline preview first before collapsing panel.
            if shellState.onEscapeKeyPressed?() == true {
                return true
            }
            collapse(reason: .escape, force: true)
            return true
        }

        if isFirstResponderTextEditing() {
            return false
        }

        if keyCode == 49 && !hasCommand { // Space: toggle inline preview when active tab supports it.
            if shellState.onSpaceKeyPressed?() == true {
                return true
            }
        }

        if hasCommand,
           let chars = charactersIgnoringModifiers,
           let digit = Int(chars),
           (1...9).contains(digit) {
            withAnimation(MotionTokens.tabSwitch(reduceMotion: accessibility.reduceMotion)) {
                shellState.selectTab(shortcutDigit: digit)
            }
            haptics.trigger(.stateChange)
            return true
        }

        if keyCode == 123 { // Left arrow
            withAnimation(MotionTokens.tabSwitch(reduceMotion: accessibility.reduceMotion)) {
                shellState.selectPreviousTab()
            }
            return true
        }
        if keyCode == 124 { // Right arrow
            withAnimation(MotionTokens.tabSwitch(reduceMotion: accessibility.reduceMotion)) {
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

    private func applyFixedDisplayFrame() {
        let fixedFrame = shellState.geometry.fixedPanelFrame()
        panel.setFrame(fixedFrame, display: true)
    }

    private func activeDragRect(in bounds: CGRect, isFlipped: Bool) -> CGRect {
        let swiftUIRect = shellState.isExpanded
            ? shellState.geometry.expandedCardRectInPanel()
            : shellState.geometry.collapsedTriggerRectInPanel()
        return convertSwiftUIRectToAppKit(swiftUIRect, bounds: bounds, isFlipped: isFlipped)
    }

    private func activeHitPath(in bounds: CGRect, isFlipped: Bool) -> CGPath {
        guard shellState.isExpanded else {
            return CGMutablePath()
        }

        let geo = shellState.geometry
        let cardSwiftUI = geo.expandedCardRectInPanel()
        let silhouette = OverlaySilhouetteShape(
            isNotched: geo.isNotched,
            isExpanded: true,
            notchWidth: geo.notchWidth,
            notchHeight: geo.notchHeight,
            shoulderRadius: geo.isNotched ? DesignTokens.expandedNotchShoulderRadius : 0,
            bottomCornerRadius: DesignTokens.expandedOuterRadius
        )

        let cardAppKit = convertSwiftUIRectToAppKit(cardSwiftUI, bounds: bounds, isFlipped: isFlipped)
        let rawCardPath = silhouette.appKitCGPath(in: cardAppKit, isFlipped: isFlipped)
        let translate = CGAffineTransform(translationX: cardAppKit.minX, y: cardAppKit.minY)
        let path = CGMutablePath()
        path.addPath(rawCardPath, transform: translate)

        if !geo.isNotched {
            let triggerRect = convertSwiftUIRectToAppKit(geo.collapsedTriggerRectInPanel(), bounds: bounds, isFlipped: isFlipped)
            path.addRect(triggerRect)
        }
        return path
    }

    private func convertSwiftUIRectToAppKit(_ rect: CGRect, bounds: CGRect, isFlipped: Bool) -> CGRect {
        if isFlipped {
            return rect
        }
        return CGRect(
            x: rect.minX,
            y: bounds.height - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}
