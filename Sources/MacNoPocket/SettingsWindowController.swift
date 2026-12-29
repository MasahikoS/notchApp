import AppKit
import MacNoPocketCore
import MacNoPocketLiveSystem
import MacNoPocketProductivity
import SwiftUI

/// Independent standard NSWindow for Settings (never placed on full-screen Spaces per Spec §4).
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let preferences: CorePreferences
    private let shellState: PocketShellState
    private let geometryProvider: NotchGeometryProvider
    private let haptics: HapticsService
    private let accessibility: AccessibilityMonitor
    private let clipboardStore: ClipboardStore
    private let focusStore: FocusStore
    private let calendarStore: CalendarStore
    private let devStatusStore: DevStatusStore

    private var window: NSWindow?

    init(
        preferences: CorePreferences,
        shellState: PocketShellState,
        geometryProvider: NotchGeometryProvider,
        haptics: HapticsService,
        accessibility: AccessibilityMonitor,
        clipboardStore: ClipboardStore,
        focusStore: FocusStore,
        calendarStore: CalendarStore,
        devStatusStore: DevStatusStore
    ) {
        self.preferences = preferences
        self.shellState = shellState
        self.geometryProvider = geometryProvider
        self.haptics = haptics
        self.accessibility = accessibility
        self.clipboardStore = clipboardStore
        self.focusStore = focusStore
        self.calendarStore = calendarStore
        self.devStatusStore = devStatusStore
        super.init()
    }

    func showWindow() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate()
            return
        }

        let contentView = CoreSettingsView(
            preferences: preferences,
            shellState: shellState,
            geometryProvider: geometryProvider,
            haptics: haptics,
            accessibility: accessibility,
            clipboardStore: clipboardStore,
            focusStore: focusStore,
            calendarStore: calendarStore,
            devStatusStore: devStatusStore
        )

        let hosting = NSHostingView(rootView: contentView)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 640),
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
        NSApplication.shared.activate()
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
    @Bindable var clipboardStore: ClipboardStore
    @Bindable var focusStore: FocusStore
    @Bindable var calendarStore: CalendarStore
    @Bindable var devStatusStore: DevStatusStore

    @State private var newExcludedBundleID: String = ""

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
                    Slider(value: $preferences.glassSmokeIntensity, in: 0.25...0.75, step: 0.01)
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

            Section("集中（ポモドーロタイマー）") {
                Stepper("作業時間: \(focusStore.settings.workMinutes) 分", value: $focusStore.settings.workMinutes, in: 5...90, step: 5)
                Stepper("短休憩: \(focusStore.settings.shortBreakMinutes) 分", value: $focusStore.settings.shortBreakMinutes, in: 1...30, step: 1)
                Stepper("長休憩: \(focusStore.settings.longBreakMinutes) 分", value: $focusStore.settings.longBreakMinutes, in: 5...45, step: 5)
                Toggle("フェーズ終了時にサウンドを鳴らす", isOn: $focusStore.settings.soundEnabled)
            }

            Section("クリップボード履歴（オプトイン・ローカル保存）") {
                Toggle("クリップボード履歴を記録する", isOn: Binding(
                    get: { clipboardStore.settings.isRecordingEnabled },
                    set: { clipboardStore.setRecordingEnabled($0) }
                ))

                LabeledContent("OS アクセス状態") {
                    Text(clipboardStore.accessState.localizedLabel)
                        .foregroundStyle(.secondary)
                }

                Picker("保持件数上限", selection: $clipboardStore.settings.maxItemCount) {
                    Text("50 件").tag(50)
                    Text("100 件").tag(100)
                    Text("200 件").tag(200)
                }

                Picker("保持期間", selection: $clipboardStore.settings.retentionDays) {
                    Text("7 日").tag(7)
                    Text("14 日").tag(14)
                    Text("30 日").tag(30)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("除外アプリ（Bundle ID）")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ForEach(clipboardStore.settings.excludedBundleIDs, id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.caption.monospaced())
                            Spacer()
                            Button("削除") {
                                clipboardStore.removeExcludedBundleID(bundleID)
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                    }

                    HStack {
                        TextField("例: com.example.passwordapp", text: $newExcludedBundleID)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                        Button("追加") {
                            clipboardStore.addExcludedBundleID(newExcludedBundleID)
                            newExcludedBundleID = ""
                        }
                        .disabled(newExcludedBundleID.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }

            Section("ローカル AI / IDE 連携 & 権限状態") {
                LabeledContent("Unix Socket（0600）") {
                    Text(devStatusStore.isListening ? "待受中" : "停止")
                        .foregroundStyle(devStatusStore.isListening ? .green : .secondary)
                }
                Text(devStatusStore.socketPath)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)

                LabeledContent("カレンダー権限") {
                    Text(calendarStore.authState.localizedLabel)
                        .foregroundStyle(.secondary)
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
                        .foregroundStyle(accessibility.reduceTransparency ? Color.orange : Color.secondary)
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

            Section("プライバシー・権限") {
                Text("起動直後の外部通信および権限リクエストは行いません。クリップボード・画面領域キャプチャ・カレンダー・マイク・音声認識・オートメーションは、各機能を使用するときだけ個別に確認します。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 640)
    }
}
