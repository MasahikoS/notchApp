import AppKit
import MacNoPocketCore
import MacNoPocketLiveSystem
import MacNoPocketProductivity
import ServiceManagement
import SwiftUI

/// Independent standard NSWindow for Settings (never placed on full-screen Spaces per Spec §4).
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let preferences: CorePreferences
    private let shellState: PocketShellState
    private let geometryProvider: NotchGeometryProvider
    private let haptics: HapticsService
    private let accessibility: AccessibilityMonitor
    private let powerMonitor: PowerEfficiencyMonitor
    private let clipboardStore: ClipboardStore
    private let focusStore: FocusStore
    private let calendarStore: CalendarStore
    private let devStatusStore: DevStatusStore
    private let weatherStore: WeatherStore
    private let cacheWatchStore: CacheWatchStore
    private let onOpenCacheWatchDetail: (CacheWatchDetailTab) -> Void

    private var window: NSWindow?

    init(
        preferences: CorePreferences,
        shellState: PocketShellState,
        geometryProvider: NotchGeometryProvider,
        haptics: HapticsService,
        accessibility: AccessibilityMonitor,
        powerMonitor: PowerEfficiencyMonitor,
        clipboardStore: ClipboardStore,
        focusStore: FocusStore,
        calendarStore: CalendarStore,
        devStatusStore: DevStatusStore,
        weatherStore: WeatherStore,
        cacheWatchStore: CacheWatchStore,
        onOpenCacheWatchDetail: @escaping (CacheWatchDetailTab) -> Void
    ) {
        self.preferences = preferences
        self.shellState = shellState
        self.geometryProvider = geometryProvider
        self.haptics = haptics
        self.accessibility = accessibility
        self.powerMonitor = powerMonitor
        self.clipboardStore = clipboardStore
        self.focusStore = focusStore
        self.calendarStore = calendarStore
        self.devStatusStore = devStatusStore
        self.weatherStore = weatherStore
        self.cacheWatchStore = cacheWatchStore
        self.onOpenCacheWatchDetail = onOpenCacheWatchDetail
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
            powerMonitor: powerMonitor,
            clipboardStore: clipboardStore,
            focusStore: focusStore,
            calendarStore: calendarStore,
            devStatusStore: devStatusStore,
            weatherStore: weatherStore,
            cacheWatchStore: cacheWatchStore,
            onOpenCacheWatchDetail: onOpenCacheWatchDetail
        )

        let hosting = NSHostingView(rootView: contentView)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 700),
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
    let powerMonitor: PowerEfficiencyMonitor
    @Bindable var clipboardStore: ClipboardStore
    @Bindable var focusStore: FocusStore
    @Bindable var calendarStore: CalendarStore
    @Bindable var devStatusStore: DevStatusStore
    @Bindable var weatherStore: WeatherStore
    @Bindable var cacheWatchStore: CacheWatchStore
    let onOpenCacheWatchDetail: (CacheWatchDetailTab) -> Void

    @State private var newExcludedBundleID: String = ""
    @State private var launchAtLoginEnabled: Bool = false
    @State private var launchAtLoginMessage: String?

    private let weekdayChoices: [(Int, String)] = [
        (1, "日曜"), (2, "月曜"), (3, "火曜"), (4, "水曜"),
        (5, "木曜"), (6, "金曜"), (7, "土曜")
    ]

    var body: some View {
        Form {
            Section("使用する機能（表示するタブ）") {
                Text("初期状態は「一時置き場・音楽・PDF 結合・画像変換・クリップボード履歴」の 5 タブです。キャッシュ見張り番などの機能はいつでも ON にしてタブバーに追加でき、並び順も変更できます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(Array(preferences.orderedTabs.enumerated()), id: \.element.id) { index, tab in
                    let isEnabled = preferences.isTabEnabled(tab)
                    let isSoleEnabled = isEnabled && preferences.enabledTabs.count <= 1
                    HStack(spacing: 8) {
                        Toggle(isOn: Binding(
                            get: { preferences.isTabEnabled(tab) },
                            set: { preferences.setTab(tab, enabled: $0) }
                        )) {
                            Label(tab.title, systemImage: tab.systemImage)
                        }
                        .disabled(isSoleEnabled)

                        Spacer(minLength: 4)

                        Button {
                            preferences.moveTab(tab, direction: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == 0)
                        .accessibilityLabel("\(tab.title)を前へ移動")

                        Button {
                            preferences.moveTab(tab, direction: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                        .disabled(index == preferences.orderedTabs.count - 1)
                        .accessibilityLabel("\(tab.title)を後ろへ移動")
                    }
                }

                HStack {
                    Text("表示中: \(preferences.visibleTabs.count) / \(PocketTab.allCases.count) タブ")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("デフォルト（5 タブ）に戻す") {
                        preferences.resetTabsToDefault()
                    }
                    .controlSize(.small)
                }
            }

            Section("キャッシュ見張り番（ストレージ監視）") {
                Toggle("ダイナミックアイランドのタブに表示", isOn: Binding(
                    get: { preferences.isTabEnabled(.cacheWatch) },
                    set: { preferences.setTab(.cacheWatch, enabled: $0) }
                ))
                .disabled(preferences.isTabEnabled(.cacheWatch) && preferences.enabledTabs.count <= 1)

                Text("OFF の場合もメニューバー表示・詳細ウインドウからいつでも利用できます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("メニューバー表示", selection: $cacheWatchStore.settings.menuBarDisplayMode) {
                    ForEach(CacheMenuBarDisplayMode.allCases) { mode in
                        Text(mode.localizedTitle).tag(mode)
                    }
                }

                Picker("スキャン頻度", selection: $cacheWatchStore.settings.scanFrequency) {
                    ForEach(CacheScanFrequency.allCases) { freq in
                        Text(freq.localizedTitle).tag(freq)
                    }
                }

                Stepper(
                    "空き容量しきい値: \(cacheWatchStore.settings.freeSpaceThresholdGB) GB",
                    value: $cacheWatchStore.settings.freeSpaceThresholdGB,
                    in: 20...500,
                    step: 10
                )
                .font(.body.monospacedDigit())

                Picker("直近更新の保護期間", selection: $cacheWatchStore.settings.recentExclusionDays) {
                    Text("保護なし").tag(0)
                    Text("3 日以内を除外").tag(3)
                    Text("7 日以内を除外（推奨）").tag(7)
                    Text("14 日以内を除外").tag(14)
                    Text("30 日以内を除外").tag(30)
                }

                Toggle("週次まとめ通知を送る（初期 OFF）", isOn: $cacheWatchStore.settings.weeklyDigestEnabled)
                    .onChange(of: cacheWatchStore.settings.weeklyDigestEnabled) { _, enabled in
                        if enabled {
                            Task { _ = await cacheWatchStore.requestNotificationAuthorization() }
                        }
                    }

                if cacheWatchStore.settings.weeklyDigestEnabled {
                    HStack {
                        Picker("通知曜日", selection: $cacheWatchStore.settings.weeklyDigestWeekday) {
                            ForEach(weekdayChoices, id: \.0) { day, label in
                                Text(label).tag(day)
                            }
                        }
                        Picker("通知時刻", selection: $cacheWatchStore.settings.weeklyDigestHour) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(String(format: "%02d:00", hour)).tag(hour)
                            }
                        }
                    }
                }

                Toggle("空き容量がしきい値未満になったとき 1 回通知", isOn: $cacheWatchStore.settings.lowSpaceAlertEnabled)
                    .onChange(of: cacheWatchStore.settings.lowSpaceAlertEnabled) { _, enabled in
                        if enabled {
                            Task { _ = await cacheWatchStore.requestNotificationAuthorization() }
                        }
                    }

                LabeledContent("通知権限") {
                    HStack(spacing: 8) {
                        Text(cacheWatchStore.notificationAuthSummary)
                            .foregroundStyle(.secondary)
                        Button("許可を確認") {
                            Task { _ = await cacheWatchStore.requestNotificationAuthorization() }
                        }
                        .controlSize(.small)
                    }
                }

                Toggle("ログイン時に自動起動（SMAppService）", isOn: Binding(
                    get: { launchAtLoginEnabled },
                    set: { setLaunchAtLogin($0) }
                ))

                if let msg = launchAtLoginMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Button("詳細・30日グラフ・掃除履歴を開く…") {
                        onOpenCacheWatchDetail(.trend)
                    }
                    .controlSize(.small)

                    Button("フルディスクアクセス説明") {
                        onOpenCacheWatchDetail(.permissions)
                    }
                    .controlSize(.small)

                    Spacer()

                    Button("今すぐスキャン") {
                        Task { await cacheWatchStore.scanNow(force: true) }
                    }
                    .controlSize(.small)
                    .disabled(cacheWatchStore.isScanning)
                }
            }

            Section("外観・ノッチ一体型デザイン・折りたたみ表示") {
                Picker("ノッチなし画面の閉状態", selection: $preferences.nonNotchedCollapsedStyle) {
                    ForEach(NonNotchedCollapsedStyle.allCases) { style in
                        Text(style.localizedTitle).tag(style)
                    }
                }

                Text("展開パネルは物理ノッチ・黒メニューバーに完全に溶け込む不透明ブラックで統一し、ノッチそのものが下へ滑らかに広がる Dynamic Island 風モーフィングを採用しています。物理ノッチがある画面では閉状態は完全非表示になります。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("操作・アニメーション・Haptic") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("ノッチ進入判定時間")
                        Spacer()
                        Text(String(format: "%.2f 秒", preferences.hoverOpenDelay))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $preferences.hoverOpenDelay, in: 0.04...0.30, step: 0.01)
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

            Section("天気（任意・初期 OFF / 外部通信ゼロ）") {
                Toggle("天気データを取得する（天気タブ）", isOn: $weatherStore.settings.isEnabled)

                if weatherStore.settings.isEnabled {
                    HStack {
                        TextField("地域名（例: 東京 / Osaka / Sapporo）", text: $weatherStore.settings.locationQuery)
                            .textFieldStyle(.roundedBorder)
                        Button("更新") {
                            Task { await weatherStore.refreshIfNeeded(force: true) }
                        }
                        .disabled(weatherStore.settings.trimmedLocationQuery.isEmpty || weatherStore.isLoading)
                    }

                    if let snap = weatherStore.snapshot {
                        HStack(spacing: 6) {
                            Image(systemName: snap.systemImage)
                                .foregroundStyle(.cyan)
                            Text("\(snap.locationName): \(snap.formattedTemperature)（\(snap.conditionDescription)）")
                                .font(.caption)
                            Spacer()
                            Text("最終更新 \(snap.formattedUpdateTime)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else if let error = weatherStore.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Text("初期状態は完全 OFF です。有効化して地域名を指定した場合のみ、展開時または手動更新時に Open-Meteo HTTPS API から取得します（30分キャッシュ・閉状態でのバックグラウンド通信なし・位置情報権限不要）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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

                HStack(spacing: 8) {
                    permissionSettingsButton("カレンダー", anchor: "Privacy_Calendars")
                    permissionSettingsButton("オートメーション", anchor: "Privacy_Automation")
                    permissionSettingsButton("マイク", anchor: "Privacy_Microphone")
                    permissionSettingsButton("音声認識", anchor: "Privacy_SpeechRecognition")
                    permissionSettingsButton("FDA", anchor: "Privacy_AllFiles")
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

            Section("省電力・バッテリー最適化") {
                LabeledContent("macOS 低電力モード") {
                    Text(powerMonitor.isLowPowerModeEnabled ? "ON（ポーリング延長・波形自動静止）" : "OFF（標準・Timer Coalescing 有効）")
                        .foregroundStyle(powerMonitor.isLowPowerModeEnabled ? Color.orange : Color.secondary)
                }
                Text("閉状態・画面スリープ・ロック時はポーリングと描画ループを完全停止し、展開中も表示中タブ以外の更新を止めることでバッテリー消費を最小化します（App Nap 対応）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("アクセシビリティ状態（システム設定に連動）") {
                LabeledContent("透明度を下げる") {
                    Text(accessibility.reduceTransparency ? "ON（不透明ブラック）" : "OFF（不透明ブラック統一）")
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
                Text("起動直後の外部通信および権限リクエストは行いません。クリップボード・画面領域キャプチャ・カレンダー・マイク・音声認識・オートメーション・通知は、各機能を使用するときだけ個別に確認します。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 580, height: 700)
        .onAppear {
            syncLaunchAtLoginState()
            Task { await cacheWatchStore.refreshNotificationStatus() }
        }
    }

    private func syncLaunchAtLoginState() {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            launchAtLoginEnabled = false
            launchAtLoginMessage = "ログイン時起動は .app バンドル起動時のみ有効です。"
            return
        }
        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
        launchAtLoginMessage = nil
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            launchAtLoginEnabled = false
            launchAtLoginMessage = "ログイン時起動は .app バンドル起動時のみ有効です。"
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
            launchAtLoginMessage = nil
        } catch {
            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
            launchAtLoginMessage = "変更に失敗しました: \(error.localizedDescription)"
        }
    }

    private func permissionSettingsButton(_ title: String, anchor: String) -> some View {
        Button(title) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
                NSWorkspace.shared.open(url)
            }
        }
        .controlSize(.small)
    }
}
