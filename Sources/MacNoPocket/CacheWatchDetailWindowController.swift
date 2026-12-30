import AppKit
import MacNoPocketLiveSystem
import SwiftUI

/// Independent standard NSWindow hosting `CacheWatchDetailView`
/// (30-day stacked chart, cleanup history, category thresholds, and Full Disk Access explainer).
@MainActor
final class CacheWatchDetailWindowController: NSObject, NSWindowDelegate {
    private let cacheWatchStore: CacheWatchStore
    private var window: NSWindow?

    init(cacheWatchStore: CacheWatchStore) {
        self.cacheWatchStore = cacheWatchStore
        super.init()
    }

    func showWindow(initialTab: CacheWatchDetailTab = .trend) {
        if let existing = window {
            existing.contentView = NSHostingView(
                rootView: CacheWatchDetailView(store: cacheWatchStore, initialTab: initialTab)
            )
            existing.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate()
            return
        }

        let hosting = NSHostingView(
            rootView: CacheWatchDetailView(store: cacheWatchStore, initialTab: initialTab)
        )
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "キャッシュ見張り番 — 詳細・掃除"
        win.contentView = hosting
        win.minSize = NSSize(width: 680, height: 540)
        win.center()
        win.isReleasedWhenClosed = false
        win.collectionBehavior = [.moveToActiveSpace]
        win.delegate = self

        window = win
        win.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate()
    }
}
