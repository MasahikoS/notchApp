import AppKit

/// Minimal menu bar item to toggle, pin, open Settings, or quit cleanly.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let pinMenuItem: NSMenuItem

    private let onToggleExpand: () -> Void
    private let onTogglePin: () -> Void
    private let onOpenSettings: () -> Void
    private let isPinnedProvider: () -> Bool

    init(
        onToggleExpand: @escaping () -> Void,
        onTogglePin: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        isPinnedProvider: @escaping () -> Bool
    ) {
        self.onToggleExpand = onToggleExpand
        self.onTogglePin = onTogglePin
        self.onOpenSettings = onOpenSettings
        self.isPinnedProvider = isPinnedProvider
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.pinMenuItem = NSMenuItem(title: "展開状態をピン留め", action: #selector(handleTogglePin), keyEquivalent: "")

        super.init()

        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "rectangle.topthird.inset.filled",
                accessibilityDescription: "Macのポケット"
            )
            button.toolTip = "Macのポケット"
        }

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
        menu.addItem(toggleItem)
        menu.addItem(pinMenuItem)
        menu.addItem(.separator())
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pinMenuItem.state = isPinnedProvider() ? .on : .off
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
