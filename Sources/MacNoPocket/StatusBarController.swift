import AppKit
import MacNoPocketLiveSystem

/// Menu bar status item displaying configurable free-space readout (`◐ 248GB` / `248GB` / icon / standard)
/// with threshold color shifts and quick access to Cache Watchdog, Dynamic Island toggle, pin, and Settings.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let storageSummaryItem: NSMenuItem
    private let pinMenuItem: NSMenuItem

    private let onToggleExpand: () -> Void
    private let onTogglePin: () -> Void
    private let onOpenSettings: () -> Void
    private let onOpenCacheWatchDetail: () -> Void
    private let onScanCacheNow: () -> Void
    private let isPinnedProvider: () -> Bool

    private var lastSummaryTitle: String = "ストレージ: 計測中…"

    init(
        onToggleExpand: @escaping () -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenCacheWatchDetail: @escaping () -> Void,
        onScanCacheNow: @escaping () -> Void,
        isPinnedProvider: @escaping () -> Bool
    ) {
        self.onToggleExpand = onToggleExpand
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
        self.onOpenCacheWatchDetail = onOpenCacheWatchDetail
        self.onScanCacheNow = onScanCacheNow
        self.isPinnedProvider = isPinnedProvider
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.storageSummaryItem = NSMenuItem(title: "ストレージ: 計測中…", action: nil, keyEquivalent: "")
        self.storageSummaryItem.isEnabled = false
        self.pinMenuItem = NSMenuItem(title: "展開状態をピン留め", action: #selector(handleTogglePin), keyEquivalent: "")

        super.init()

        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "circle.lefthalf.filled",
                accessibilityDescription: "Macのポケット / キャッシュ見張り番"
            )
            button.toolTip = "Macのポケット（キャッシュ見張り番）"
        }

        let cacheDetailItem = NSMenuItem(
            title: "キャッシュ見張り番（詳細・掃除）を開く…",
            action: #selector(handleOpenCacheWatchDetail),
            keyEquivalent: ""
        )
        cacheDetailItem.target = self

        let scanNowItem = NSMenuItem(
            title: "今すぐキャッシュをスキャン",
            action: #selector(handleScanCacheNow),
            keyEquivalent: ""
        )
        scanNowItem.target = self

        let toggleItem = NSMenuItem(
            title: "ポケットを開く / 閉じる",
            action: #selector(handleToggleExpand),
            keyEquivalent: ""
        )
        toggleItem.target = self

        pinMenuItem.target = self

        let settingsItem = NSMenuItem(
            title: "設定…",
            action: #selector(handleOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self

        let quitItem = NSMenuItem(
            title: "Macのポケットを終了",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self

        menu.delegate = self
        menu.addItem(storageSummaryItem)
        menu.addItem(cacheDetailItem)
        menu.addItem(scanNowItem)
        menu.addItem(.separator())
        menu.addItem(toggleItem)
        menu.addItem(pinMenuItem)
        menu.addItem(.separator())
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func updateStorageDisplay(
        mode: CacheMenuBarDisplayMode,
        freeCompact: String,
        freeSummary: String,
        safeCleanableBytes: Int64,
        hasVolumeData: Bool,
        isBelowThreshold: Bool,
        isCritical: Bool
    ) {
        if hasVolumeData {
            if safeCleanableBytes >= CacheByteFormatter.displayMinimumThresholdBytes {
                lastSummaryTitle = "ストレージ: \(freeSummary)（安全掃除可 \(CacheByteFormatter.formatGB(safeCleanableBytes))）"
            } else {
                lastSummaryTitle = "ストレージ: \(freeSummary)"
            }
        } else {
            lastSummaryTitle = "ストレージ: 計測中…"
        }
        storageSummaryItem.title = lastSummaryTitle

        guard let button = statusItem.button else { return }
        let tintColor: NSColor? = {
            guard hasVolumeData else { return nil }
            if isCritical { return .systemRed }
            if isBelowThreshold { return .systemOrange }
            return nil
        }()

        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize(for: .small) + 0.5, weight: .medium)

        switch mode {
        case .off:
            statusItem.length = NSStatusItem.squareLength
            let icon = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Macのポケット")
            icon?.isTemplate = true
            button.image = icon
            button.contentTintColor = nil
            button.title = ""
            button.toolTip = "Macのポケット"

        case .iconOnly:
            statusItem.length = NSStatusItem.squareLength
            let icon = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "キャッシュ見張り番")
            icon?.isTemplate = (tintColor == nil)
            button.image = icon
            button.contentTintColor = tintColor
            button.title = ""
            button.toolTip = lastSummaryTitle

        case .capacityOnly:
            statusItem.length = NSStatusItem.variableLength
            button.image = nil
            button.contentTintColor = tintColor
            let text = hasVolumeData ? freeCompact : "--GB"
            var attrs: [NSAttributedString.Key: Any] = [.font: font]
            if let tintColor {
                attrs[.foregroundColor] = tintColor
            }
            button.attributedTitle = NSAttributedString(string: text, attributes: attrs)
            button.toolTip = lastSummaryTitle

        case .iconAndCapacity:
            statusItem.length = NSStatusItem.variableLength
            let icon = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "キャッシュ見張り番")
            icon?.isTemplate = (tintColor == nil)
            button.image = icon
            button.imagePosition = .imageLeading
            button.contentTintColor = tintColor
            let text = hasVolumeData ? " \(freeCompact)" : " --"
            var attrs: [NSAttributedString.Key: Any] = [.font: font]
            if let tintColor {
                attrs[.foregroundColor] = tintColor
            }
            button.attributedTitle = NSAttributedString(string: text, attributes: attrs)
            button.toolTip = lastSummaryTitle
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        storageSummaryItem.title = lastSummaryTitle
        pinMenuItem.state = isPinnedProvider() ? .on : .off
    }

    @objc private func handleOpenCacheWatchDetail() {
        onOpenCacheWatchDetail()
    }

    @objc private func handleScanCacheNow() {
        onScanCacheNow()
    }

    @objc private func handleToggleExpand() {
        onToggleExpand()
    }

    @objc private func handleTogglePin() {
        onTogglePin()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings()
    }

    @objc private func handleQuit() {
        NSApplication.shared.terminate(nil)
    }
}
