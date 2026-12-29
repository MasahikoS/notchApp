import AppKit
import SwiftUI

/// Lightweight public-API AppKit event receiver capturing Force Touch deep press (`event.stage == 2`)
/// on Clipboard history rows without blocking trackpad scrolling or trailing row buttons.
struct ClipboardForceTouchOverlay: NSViewRepresentable {
    let onSelect: () -> Void
    let onForcePreviewChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ForceTouchRowCaptureView {
        let view = ForceTouchRowCaptureView()
        view.onSelect = onSelect
        view.onForcePreviewChanged = onForcePreviewChanged
        return view
    }

    func updateNSView(_ nsView: ForceTouchRowCaptureView, context: Context) {
        nsView.onSelect = onSelect
        nsView.onForcePreviewChanged = onForcePreviewChanged
    }
}

@MainActor
final class ForceTouchRowCaptureView: NSView {
    var onSelect: (() -> Void)?
    var onForcePreviewChanged: ((Bool) -> Void)?

    private var isForcePreviewActive: Bool = false
    private var trackingAreaRef: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryDeepClick)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        onSelect?()
        super.mouseDown(with: event)
    }

    override func pressureChange(with event: NSEvent) {
        if event.stage == 2 {
            if !isForcePreviewActive {
                isForcePreviewActive = true
                onForcePreviewChanged?(true)
            }
        } else if isForcePreviewActive {
            endForcePreviewIfNeeded()
        }
    }

    override func mouseUp(with event: NSEvent) {
        endForcePreviewIfNeeded()
        super.mouseUp(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        endForcePreviewIfNeeded()
        super.mouseExited(with: event)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            endForcePreviewIfNeeded()
        }
    }

    private func endForcePreviewIfNeeded() {
        guard isForcePreviewActive else { return }
        isForcePreviewActive = false
        onForcePreviewChanged?(false)
    }
}
