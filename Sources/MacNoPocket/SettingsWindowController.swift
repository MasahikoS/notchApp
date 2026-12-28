import AppKit
import MacNoPocketCore
import SwiftUI

/// Independent standard NSWindow for Settings (never placed on full-screen Spaces per Spec §4).
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let preferences: CorePreferences
    private let shellState: PocketShellState
    private let geometryProvider: NotchGeometryProvider
    private let haptics: HapticsService
    private let accessibility: AccessibilityMonitor

    private var window: NSWindow?

    init(
        preferences: CorePreferences,
        shellState: PocketShellState,
        geometryProvider: NotchGeometryProvider,
        haptics: HapticsService,
        accessibility: AccessibilityMonitor
    ) {
        self.preferences = preferences
        self.shellState = shellState
        self.geometryProvider = geometryProvider
        self.haptics = haptics
        self.accessibility = accessibility
        super.init()
    }

    func showWindow() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
            return
        }

        let contentView = CoreSettingsView(
            preferences: preferences,
            shellState: shellState,
            geometryProvider: geometryProvider,
            haptics: haptics,
            accessibility: accessibility
        )

        let hosting = NSHostingView(rootView: contentView)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 500),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "Macのポケット — 設定"
        win.contentView = hosting
        win.center()
        win.isReleasedWhenClosed = false
        // Explicitly omit .fullScreenAuxiliary so Settings never overlays a full-screen Space (Spec §4).
        win.collectionBehavior = [.moveToActiveSpace]
        win.delegate = self

        window = win
        win.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        shellState.isPopoverOrMenuPresented = false
    }
}

private struct CoreSettingsView: View {
    @Bindable var preferences: CorePreferences
    @Bindable var shellState: PocketShellState
    let geometryProvider: NotchGeometryProvider
    let haptics: HapticsService
    let accessibility: AccessibilityMonitor

    var body: some View {
        Form {
            Section("外観・Liquid Glass") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("スモーク濃度（可読性保護ティント）")
                        Spacer()
                        Text("\(Int((preferences.glassSmokeIntensity * 100).rounded()))%")
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $preferences.glassSmokeIntensity, in: 0.15...0.55, step: 0.01)
                }

                Toggle("macOS 26 Tahoe で Clear ガラスを優先", isOn: $preferences.preferClearGlassOnTahoe)
                Text("背景は真っ黒な不透明塗りつぶしにせず、背後の作業ウィンドウがわずかに透過・屈折する質感になります。macOS 14–15 では NSVisualEffectView（.hudWindow）へ自動フォールバックします。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("操作・アニメーション・Haptic") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("ホバー展開遅延")
                        Spacer()
                        Text(String(format: "%.2f 秒", preferences.hoverOpenDelay))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $preferences.hoverOpenDelay, in: 0.05...0.50, step: 0.01)
                }

                Toggle("展開状態をピン留め（自動縮小しない）", isOn: $shellState.isPinned)

                Toggle("Haptic Feedback（Force Touch トラックパッド）", isOn: $preferences.isHapticsEnabled)
                    .onChange(of: preferences.isHapticsEnabled) { _, enabled in
                        haptics.isEnabled = enabled
                    }

                HStack {
                    Spacer()
                    Button("テスト振動（.generic）") {
                        haptics.isEnabled = preferences.isHapticsEnabled
                        haptics.trigger(.hoverEnter)
                    }
                    .disabled(!preferences.isHapticsEnabled)
                }
            }

            Section("対象ディスプレイ") {
                Picker("表示先", selection: $preferences.displaySelectionMode) {
                    ForEach(DisplaySelectionMode.allCases) { mode in
                        Text(mode.localizedTitle).tag(mode)
                    }
                }
                .onChange(of: preferences.displaySelectionMode) { _, newMode in
                    geometryProvider.selectionMode = newMode
                    shellState.geometry = geometryProvider.currentGeometry
                }

                LabeledContent("現在の判定") {
                    Text(shellState.geometry.summaryLabel)
                        .foregroundStyle(.secondary)
                }
            }

            Section("アクセシビリティ状態（システム設定に連動）") {
                LabeledContent("透明度を下げる") {
                    Text(accessibility.reduceTransparency ? "ON（不透明チャコール）" : "OFF（透過ガラス）")
                        .foregroundStyle(accessibility.reduceTransparency ? .orange : .secondary)
                }
                LabeledContent("コントラストを上げる") {
                    Text(accessibility.increaseContrast ? "ON（強調境界線）" : "OFF")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("視差効果を減らす") {
                    Text(accessibility.reduceMotion ? "ON（フェード切替）" : "OFF")
                        .foregroundStyle(.secondary)
                }
            }

            Section("プライバシー・権限（段階 1）") {
                Text("起動直後の外部通信および権限リクエストは行いません。クリップボード・カレンダー・マイク・音声認識・オートメーションは、段階 2 以降で機能を利用するときだけ個別に確認します。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 500)
    }
}
