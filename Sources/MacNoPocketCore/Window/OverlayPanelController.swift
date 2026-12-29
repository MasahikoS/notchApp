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

/// Container NSView handling scoped hover tracking, click-through hit testing,
/// and scoped spring-loaded drag entry inside the single fixed-frame panel.
@MainActor
public final class InteractiveTrackingContainerView: NSView {
    public var activeHitPathProvider: ((CGRect, Bool) -> CGPath)?
    public var activeTrackingRectProvider: ((CGRect, Bool) -> CGRect)?
    public var onPointerEntered: (() -> Void)?
    public var onPointerExited: (() -> Void)?
    public var onDragEntered: (() -> Void)?
    public var onDragExited: (() -> Void)?
    public var onDragPerformed: (([URL]) -> Void)?

    private var trackingArea: NSTrackingArea?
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

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let targetRect = activeTrackingRectProvider?(bounds, isFlipped) ?? bounds
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways]
        if let win = window {
            let localMouse = convert(win.mouseLocationOutsideOfEventStream, from: nil)
            if targetRect.contains(localMouse) {
                options.insert(.assumeInside)
            }
        }
        let area = NSTrackingArea(
            rect: targetRect,
            options: options,
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        guard bounds.contains(localPoint) else { return nil }

        if let path = activeHitPathProvider?(bounds, isFlipped), !path.contains(localPoint) {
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
        let localPoint = convert(sender.draggingLocation, from: nil)
        let activeRect = activeTrackingRectProvider?(bounds, isFlipped) ?? bounds
        if activeRect.contains(localPoint) {
            isDragSessionInside = true
            onDragEntered?()
            // Never request .move; source files must never be moved or deleted (Spec §2.1).
            return .copy
        }
        isDragSessionInside = false
        return []
    }

    public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let localPoint = convert(sender.draggingLocation, from: nil)
        let activeRect = activeTrackingRectProvider?(bounds, isFlipped) ?? bounds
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
        let activeRect = activeTrackingRectProvider?(bounds, isFlipped) ?? bounds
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

/// Manages the single fixed-frame overlay `NSPanel` lifecycle, scoped hover trigger,
/// staggered interruptible SwiftUI transitions, keyboard shortcuts, and sleep/lock cleanup.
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
    private var lastCollapseStartedAt: ContinuousClock.Instant?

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
        panel.orderFrontRegardless()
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

    /// Expands with staggered outer-shell-first motion; freely interruptible mid-collapse.
    public func expand(reason: ExpandReason) {
        cancelHoverTasks()
        transitionStageTask?.cancel()
        transitionStageTask = nil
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
            panel.allowsKeyFocus = true
            containerView.updateTrackingAreas()
            onExpandedChanged?(true)
            installExpandedMonitors()

            if reason == .click || reason == .menu {
                panel.makeKey()
                haptics.trigger(.stateChange)
            } else if reason == .hover {
                haptics.trigger(.hoverEnter)
            }
        }

        let reduceMotion = accessibility.reduceMotion
        if reduceMotion {
            withAnimation(MotionTokens.reduceMotionFade) {
                shellState.isShellExpanded = true
                shellState.isContentVisible = true
            }
        } else {
            // Stage 1: outer glass silhouette begins expanding downward from the notch.
            withAnimation(MotionTokens.expand(reduceMotion: false)) {
                shellState.isShellExpanded = true
            }
            // Stage 2: reveal inner content ~60ms later to avoid text squash on initial pop.
            transitionStageTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: MotionTokens.contentRevealDelay, clock: .continuous)
                guard !Task.isCancelled, let self, self.shellState.isExpanded else { return }
                withAnimation(MotionTokens.contentFadeIn(reduceMotion: false)) {
                    self.shellState.isContentVisible = true
                }
            }
        }
    }

    /// Collapses with staggered content-first fade-out; freely interruptible mid-expand.
    public func collapse(reason: CollapseReason, force: Bool = false) {
        cancelHoverTasks()

        if !force && (shellState.shouldPreventAutoCollapse || isFirstResponderTextEditing()) {
            return
        }
        guard shellState.isExpanded || shellState.isShellExpanded || force else { return }

        transitionStageTask?.cancel()
        transitionStageTask = nil
        removeExpandedMonitors()

        if reason == .escape || reason == .menu {
            haptics.trigger(.stateChange)
        }

        shellState.isExpanded = false
        lastCollapseStartedAt = ContinuousClock.now
        onExpandedChanged?(false)

        let reduceMotion = accessibility.reduceMotion
        if reduceMotion || reason == .sleep {
            withAnimation(MotionTokens.reduceMotionFade) {
                shellState.isContentVisible = false
                shellState.isShellExpanded = false
            }
            panel.allowsKeyFocus = false
            panel.resignKey()
            containerView.updateTrackingAreas()
        } else {
            // Stage 1: fade inner content out crisply before the outer shell retracts.
            withAnimation(MotionTokens.contentFadeOut(reduceMotion: false)) {
                shellState.isContentVisible = false
            }
            // Stage 2: retract outer glass shell ~70ms later and shrink tracking back to trigger rect.
            transitionStageTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: MotionTokens.shellCollapseDelay, clock: .continuous)
                guard !Task.isCancelled, let self, !self.shellState.isExpanded else { return }
                withAnimation(MotionTokens.collapse(reduceMotion: false)) {
                    self.shellState.isShellExpanded = false
                }
                self.panel.allowsKeyFocus = false
                self.panel.resignKey()
                self.containerView.updateTrackingAreas()
            }
        }
    }

    private func wireContainerAndObservers() {
        panel.onEscapePressed = { [weak self] in
            self?.collapse(reason: .escape, force: true)
        }

        containerView.activeTrackingRectProvider = { [weak self] bounds, isFlipped in
            guard let self else { return bounds }
            return self.activeTrackingRect(in: bounds, isFlipped: isFlipped)
        }

        containerView.activeHitPathProvider = { [weak self] bounds, isFlipped in
            guard let self else { return CGPath(rect: bounds, transform: nil) }
            return self.activeHitPath(in: bounds, isFlipped: isFlipped)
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
            self.applyFixedDisplayFrame()
        }

        shellState.onTabChanged = { [weak self] tab in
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
        // Allow reversing an in-progress collapse immediately without waiting for hoverOpenDelay.
        guard !shellState.isExpanded else { return }

        let isCollapsingMidFlight: Bool
        if shellState.isShellExpanded {
            isCollapsingMidFlight = true
        } else if let lastCollapseStartedAt {
            isCollapsingMidFlight = lastCollapseStartedAt.duration(to: ContinuousClock.now) < .milliseconds(350)
        } else {
            isCollapsingMidFlight = false
        }

        if isCollapsingMidFlight {
            expand(reason: .hover)
            return
        }

        hoverOpenTask?.cancel()
        let delayNanos = UInt64(preferences.hoverOpenDelay * 1_000_000_000)
        hoverOpenTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .nanoseconds(delayNanos), clock: .continuous)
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
            try? await Task.sleep(for: .nanoseconds(hysteresisNanos), clock: .continuous)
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

        // Command+1..9 switches among currently visible tabs.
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

        // Left / Right arrows cycle visible tabs when not typing.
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
        containerView.updateTrackingAreas()
    }

    private func activeTrackingRect(in bounds: CGRect, isFlipped: Bool) -> CGRect {
        if shellState.isExpanded {
            return bounds
        }
        let triggerSwiftUI = shellState.geometry.collapsedTriggerRectInPanel()
        return convertSwiftUIRectToAppKit(triggerSwiftUI, bounds: bounds, isFlipped: isFlipped)
    }

    private func activeHitPath(in bounds: CGRect, isFlipped: Bool) -> CGPath {
        if !shellState.isExpanded {
            let triggerRect = activeTrackingRect(in: bounds, isFlipped: isFlipped)
            return CGPath(rect: triggerRect, transform: nil)
        }

        let geo = shellState.geometry
        let cardSize = geo.expandedCardSize()
        let topOffset = geo.expandedCardTopOffset()
        let cardSwiftUI = CGRect(x: 0, y: topOffset, width: cardSize.width, height: cardSize.height)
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
            // Keep trigger rect active above the floating card gap so pointer stays captured cleanly.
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
