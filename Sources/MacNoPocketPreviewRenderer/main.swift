import AppKit
import CoreAudio
import CoreImage
import Foundation
import MacNoPocketCore
import MacNoPocketLiveSystem
import MacNoPocketProductivity
import SwiftUI

/// Headless offscreen renderer for Stage 5 real-device UX overhaul preview verification on macOS CI runners.
///
/// Renders the real `MacNoPocketCore`, `MacNoPocketProductivity`, and `MacNoPocketLiveSystem` SwiftUI views.
/// Behind-window `NSGlassEffectView` WindowServer refraction cannot run headlessly,
/// so translucent scenes pre-blur the desktop backdrop bitmap with CoreImage
/// `CIGaussianBlur` and mask it to the exact silhouette, while scene 04 renders the
/// real Reduce Transparency opaque charcoal path.
@MainActor
private enum PreviewRenderer {
    private static let ciContext = CIContext(options: nil)

    static func run() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let outputArg = CommandLine.arguments.dropFirst().first ?? "./build/previews"
        let outputDir = URL(fileURLWithPath: outputArg, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let fixturesRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacNoPocketPreviewFixtures-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: fixturesRoot) }
        let sampleFilesDir = fixturesRoot.appendingPathComponent("files", isDirectory: true)
        try FileManager.default.createDirectory(at: sampleFilesDir, withIntermediateDirectories: true)

        let proposalPDF = sampleFilesDir.appendingPathComponent("企画書_2026.pdf")
        let screenshotPNG = sampleFilesDir.appendingPathComponent("screenshot_UI.png")
        let memoTXT = sampleFilesDir.appendingPathComponent("議事録_メモ.txt")
        let mockupPNG = sampleFilesDir.appendingPathComponent("mockup_header.png")

        try Data(repeating: 0x25, count: 24 * 1024).write(to: proposalPDF)
        try Data(repeating: 0x89, count: 12 * 1024).write(to: screenshotPNG)
        try Data(String(repeating: "Macのポケット議事録メモ\n", count: 40).utf8).write(to: memoTXT)
        try Data(repeating: 0x89, count: 18 * 1024).write(to: mockupPNG)

        let preferences = CorePreferences(defaults: UserDefaults(suiteName: "MacNoPocketPreviewRenderer.ephemeral") ?? .standard)
        let smokeIntensity = preferences.glassSmokeIntensity // 0.56 default

        print("=== MacNoPocketPreviewRenderer ===")
        print("Output directory: \(outputDir.path), smokeIntensity: \(smokeIntensity)")

        let expandedCanvasSize = CGSize(width: 900, height: 470)
        let notchedBackdropPair = try renderBackdropPair(
            SimulatedDesktopBackdrop(
                size: expandedCanvasSize,
                menuBarHeight: 32,
                showSplitWindows: true,
                warmWallpaper: false,
                compactMenuItems: false
            ),
            size: expandedCanvasSize,
            blurRadius: 18.0
        )

        let floatingBackdropPair = try renderBackdropPair(
            SimulatedDesktopBackdrop(
                size: expandedCanvasSize,
                menuBarHeight: 24,
                showSplitWindows: true,
                warmWallpaper: false,
                compactMenuItems: false
            ),
            size: expandedCanvasSize,
            blurRadius: 18.0
        )

        let restingScreenSize = CGSize(width: 584, height: 268)
        let restingNotchedBackdropPair = try renderBackdropPair(
            SimulatedDesktopBackdrop(
                size: restingScreenSize,
                menuBarHeight: 32,
                showSplitWindows: false,
                warmWallpaper: true,
                compactMenuItems: true
            ),
            size: restingScreenSize,
            blurRadius: 14.0
        )
        let restingFloatingBackdropPair = try renderBackdropPair(
            SimulatedDesktopBackdrop(
                size: restingScreenSize,
                menuBarHeight: 24,
                showSplitWindows: false,
                warmWallpaper: true,
                compactMenuItems: false
            ),
            size: restingScreenSize,
            blurRadius: 14.0
        )

        // Non-square 320x200 album artwork with crisp border and corner labels to prove zero cropping.
        let wideAlbumArtPNG = try createNonSquareTestAlbumArtPNG()
        let notchedGeo = makeNotchedGeometry(canvasSize: expandedCanvasSize)

        // 00: Full 14-inch MacBook Pro screen scale (1512x982 pt, default 5 tabs, .shelf)
        let fullMacBookSize = CGSize(width: 1512, height: 982)
        let fullMacBookBackdrop = try renderBackdropPair(
            SimulatedDesktopBackdrop(
                size: fullMacBookSize,
                menuBarHeight: 32,
                showSplitWindows: true,
                warmWallpaper: false,
                compactMenuItems: false
            ),
            size: fullMacBookSize,
            blurRadius: 18.0,
            scale: 1.0
        )
        let fullMacBookGeo = makeNotchedGeometry(canvasSize: fullMacBookSize)
        try renderTabScene(
            filename: "00_macbook_full_screen_scale.png",
            geometry: fullMacBookGeo,
            canvasSize: fullMacBookSize,
            sharpBackdrop: fullMacBookBackdrop.sharp,
            blurredBackdrop: fullMacBookBackdrop.blurred,
            smokeIntensity: smokeIntensity,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            reduceTransparency: false,
            increaseContrast: false,
            scale: 1.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-00",
            sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "14インチ MacBook Pro 実画面比率（1512×982 pt）・初期 5 タブ / 統一固定サイズ（本体 560×204 pt）",
            snippetCount: 4
        )

        // 01: Expanded Shelf (default 5 tabs)
        try renderTabScene(
            filename: "01_expanded_shelf_default5.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            sharpBackdrop: notchedBackdropPair.sharp,
            blurredBackdrop: notchedBackdropPair.blurred,
            smokeIntensity: smokeIntensity,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            reduceTransparency: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-01",
            sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "01 一時置き場（初期 5 タブ構成・単一固定フレーム・ノッチ下に Top Safe Inset 36pt 確保）",
            snippetCount: 4
        )

        // 02: Resting states comparison (notched = completely invisible; non-notched = subtle 56x4pt handle)
        let comparisonSize = CGSize(width: 1240, height: 380)
        try renderPNG(
            RestingComparisonPreview(
                screenSize: restingScreenSize,
                notchedBackdrop: restingNotchedBackdropPair,
                floatingBackdrop: restingFloatingBackdropPair
            ),
            size: comparisonSize,
            to: outputDir.appendingPathComponent("02_resting_comparison.png")
        )

        // 03: Expanded floating pill (non-notched display, default 5 tabs, pinned)
        let floatingGeo = makeFloatingGeometry(canvasSize: expandedCanvasSize, menuBarHeight: 24)
        let floatingState = PocketShellState(geometry: floatingGeo, visibleTabs: PocketTab.defaultVisibleTabs)
        floatingState.selectedTab = .shelf
        floatingState.isPinned = true
        floatingState.setExpandedImmediatelyForPreview(true)
        let floatingStorage = LocalStorageManager(
            baseDirectory: fixturesRoot.appendingPathComponent("storage-03-floating", isDirectory: true)
        )
        let floatingProd = makeSampleCoordinator(
            shellState: floatingState,
            storage: floatingStorage,
            proposalPDF: proposalPDF,
            screenshotPNG: screenshotPNG,
            memoTXT: memoTXT,
            mockupPNG: mockupPNG,
            snippetCount: 4
        )
        let floatingLive = makeSampleLiveCoordinator(
            shellState: floatingState,
            albumArtPNG: wideAlbumArtPNG
        )
        let floatingSlots = makeSlots(
            productivity: floatingProd,
            liveSystem: floatingLive,
            shellState: floatingState,
            increaseContrast: false,
            snippetsInitiallyEditing: false
        )
        try renderPNG(
            ExpandedFloatingPillPreview(
                canvasSize: expandedCanvasSize,
                geometry: floatingGeo,
                state: floatingState,
                sharpBackdrop: floatingBackdropPair.sharp,
                blurredBackdrop: floatingBackdropPair.blurred,
                smokeIntensity: smokeIntensity,
                slots: floatingSlots,
                badge: "03 外部ディスプレイ（ノッチなし）浮遊展開・メニューバー直下 4pt・初期 5 タブ / ピン留め ON"
            ),
            size: expandedCanvasSize,
            to: outputDir.appendingPathComponent("03_expanded_floating_pill.png")
        )

        // 04: Reduce Transparency + Increase Contrast opaque charcoal fallback
        try renderTabScene(
            filename: "04_accessibility_reduce_transparency.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            sharpBackdrop: notchedBackdropPair.sharp,
            blurredBackdrop: notchedBackdropPair.blurred,
            smokeIntensity: smokeIntensity,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            reduceTransparency: true,
            increaseContrast: true,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-04",
            sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "04 Reduce Transparency + Increase Contrast（実コードパス不透明チャコール背景）",
            snippetCount: 4
        )

        // 05: Media player with non-square 320x200 artwork proving uncropped square aspectRatio(.fit)
        try renderTabScene(
            filename: "05_media_player_square_artwork.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            sharpBackdrop: notchedBackdropPair.sharp,
            blurredBackdrop: notchedBackdropPair.blurred,
            smokeIntensity: smokeIntensity,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .media,
            isPinned: false,
            reduceTransparency: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-05",
            sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "05 音楽（非正方形 320×200 画像を 96×96 正方形枠内に .fit 無欠損表示・TL/TR/BL/BR 端欠けなし）",
            snippetCount: 4
        )

        // 06–08: Remaining default 5 tabs
        let remainingDefaultTabs: [(filename: String, tab: PocketTab, badge: String)] = [
            ("06_pdf_merger.png", .pdfMerger, "06 PDF 結合（統一固定サイズ 560×204 pt・内部 ScrollView）"),
            ("07_image_converter.png", .imageConverter, "07 画像変換（統一固定サイズ 560×204 pt・ガラス調 1600 px 入力欄）"),
            ("08_clipboard.png", .clipboard, "08 クリップボード履歴（統一固定サイズ 560×204 pt・内部 ScrollView）")
        ]
        for (idx, item) in remainingDefaultTabs.enumerated() {
            try renderTabScene(
                filename: item.filename,
                geometry: notchedGeo,
                canvasSize: expandedCanvasSize,
                sharpBackdrop: notchedBackdropPair.sharp,
                blurredBackdrop: notchedBackdropPair.blurred,
                smokeIntensity: smokeIntensity,
                visibleTabs: PocketTab.defaultVisibleTabs,
                selectedTab: item.tab,
                isPinned: false,
                reduceTransparency: false,
                increaseContrast: false,
                scale: 2.0,
                fixturesRoot: fixturesRoot,
                storageName: "storage-def-\(idx)",
                sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
                albumArtPNG: wideAlbumArtPNG,
                outputDir: outputDir,
                badge: item.badge,
                snippetCount: 4
            )
        }

        // 09: Snippets list with 9 items exercising internal ScrollView overflow + strict Top Safe Inset
        try renderTabScene(
            filename: "09_snippets_list_long.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            sharpBackdrop: notchedBackdropPair.sharp,
            blurredBackdrop: notchedBackdropPair.blurred,
            smokeIntensity: smokeIntensity,
            visibleTabs: PocketTab.defaultVisibleTabs + [.snippets],
            selectedTab: .snippets,
            isPinned: false,
            reduceTransparency: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-09-snippets",
            sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "09 定型文一覧 9 件（初期非表示・設定で ON 時・Top Safe Inset 維持＆内部 ScrollView）",
            snippetCount: 9
        )

        // 10: Snippets editor mode exercising bounded TextEditor + strict Top Safe Inset
        try renderTabScene(
            filename: "10_snippets_editor.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            sharpBackdrop: notchedBackdropPair.sharp,
            blurredBackdrop: notchedBackdropPair.blurred,
            smokeIntensity: smokeIntensity,
            visibleTabs: PocketTab.defaultVisibleTabs + [.snippets],
            selectedTab: .snippets,
            isPinned: false,
            reduceTransparency: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-10-snippets-editor",
            sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "10 定型文エディタ（ノッチ領域へ一切食い込まず・固定高さ内で TextEditor 完結）",
            snippetCount: 9,
            snippetsInitiallyEditing: true
        )

        // 11–17: Opt-in standalone tabs (default hidden, toggleable in Settings)
        let optInTabs: [(filename: String, tab: PocketTab, badge: String, enableWeatherPreview: Bool)] = [
            ("11_ocr.png", .ocr, "11 OCR（初期非表示・統一固定サイズ 560×204 pt）", false),
            ("12_focus.png", .focus, "12 集中ポモドーロ（初期非表示・独立タブ・24:15）", false),
            ("13_calendar.png", .calendar, "13 カレンダー（初期非表示・独立タブ・内部 ScrollView）", false),
            ("14_dev_status.png", .devStatus, "14 開発連携 AI / IDE（初期非表示・独立タブ）", false),
            ("15_system.png", .system, "15 システム・音声出力（初期非表示・独立タブ・84%）", false),
            ("16_voice.png", .voice, "16 音声・翻訳（初期非表示・独立タブ）", false),
            ("17_weather.png", .weather, "17 天気（初期非表示・初期通信ゼロ・任意有効化例）", true)
        ]
        for (idx, item) in optInTabs.enumerated() {
            try renderTabScene(
                filename: item.filename,
                geometry: notchedGeo,
                canvasSize: expandedCanvasSize,
                sharpBackdrop: notchedBackdropPair.sharp,
                blurredBackdrop: notchedBackdropPair.blurred,
                smokeIntensity: smokeIntensity,
                visibleTabs: PocketTab.defaultVisibleTabs + [item.tab],
                selectedTab: item.tab,
                isPinned: false,
                reduceTransparency: false,
                increaseContrast: false,
                scale: 2.0,
                fixturesRoot: fixturesRoot,
                storageName: "storage-opt-\(idx)",
                sampleFiles: (proposalPDF, screenshotPNG, memoTXT, mockupPNG),
                albumArtPNG: wideAlbumArtPNG,
                outputDir: outputDir,
                badge: item.badge,
                snippetCount: 4,
                enableWeatherPreview: item.enableWeatherPreview
            )
        }

        print("All 18 preview PNGs rendered successfully.")
    }

    private static func renderTabScene(
        filename: String,
        geometry: NotchDisplayGeometry,
        canvasSize: CGSize,
        sharpBackdrop: NSImage,
        blurredBackdrop: NSImage,
        smokeIntensity: Double,
        visibleTabs: [PocketTab],
        selectedTab: PocketTab,
        isPinned: Bool,
        reduceTransparency: Bool,
        increaseContrast: Bool,
        scale: CGFloat,
        fixturesRoot: URL,
        storageName: String,
        sampleFiles: (proposalPDF: URL, screenshotPNG: URL, memoTXT: URL, mockupPNG: URL),
        albumArtPNG: Data,
        outputDir: URL,
        badge: String,
        snippetCount: Int,
        snippetsInitiallyEditing: Bool = false,
        enableWeatherPreview: Bool = false
    ) throws {
        let state = PocketShellState(geometry: geometry, visibleTabs: visibleTabs)
        state.selectedTab = selectedTab
        state.isPinned = isPinned
        state.setExpandedImmediatelyForPreview(true)

        let storage = LocalStorageManager(
            baseDirectory: fixturesRoot.appendingPathComponent(storageName, isDirectory: true)
        )
        let prod = makeSampleCoordinator(
            shellState: state,
            storage: storage,
            proposalPDF: sampleFiles.proposalPDF,
            screenshotPNG: sampleFiles.screenshotPNG,
            memoTXT: sampleFiles.memoTXT,
            mockupPNG: sampleFiles.mockupPNG,
            snippetCount: snippetCount
        )
        let live = makeSampleLiveCoordinator(
            shellState: state,
            albumArtPNG: albumArtPNG
        )
        if enableWeatherPreview {
            live.weather.loadPreviewState(
                locationQuery: "東京",
                snapshot: WeatherSnapshot(
                    locationName: "東京",
                    temperatureCelsius: 19.2,
                    apparentTemperatureCelsius: 18.5,
                    highCelsius: 22.0,
                    lowCelsius: 13.0,
                    weatherCode: 2,
                    isDay: true,
                    fetchedAt: Date()
                )
            )
        }

        let slots = makeSlots(
            productivity: prod,
            liveSystem: live,
            shellState: state,
            increaseContrast: increaseContrast,
            snippetsInitiallyEditing: snippetsInitiallyEditing
        )

        try renderPNG(
            ExpandedNotchedPreview(
                canvasSize: canvasSize,
                geometry: geometry,
                state: state,
                sharpBackdrop: sharpBackdrop,
                blurredBackdrop: blurredBackdrop,
                smokeIntensity: smokeIntensity,
                reduceTransparency: reduceTransparency,
                increaseContrast: increaseContrast,
                slots: slots,
                badgeText: badge
            ),
            size: canvasSize,
            scale: scale,
            to: outputDir.appendingPathComponent(filename)
        )
    }

    private static func makeNotchedGeometry(canvasSize: CGSize) -> NotchDisplayGeometry {
        let notchWidth: CGFloat = 200
        let notchHeight: CGFloat = 32
        let snapshot = ScreenSnapshot(
            displayID: 1,
            frame: CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height),
            visibleFrame: CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height - notchHeight),
            safeAreaTop: notchHeight,
            auxiliaryTopLeftArea: CGRect(x: 0, y: canvasSize.height - notchHeight, width: (canvasSize.width - notchWidth) / 2, height: notchHeight),
            auxiliaryTopRightArea: CGRect(x: (canvasSize.width + notchWidth) / 2, y: canvasSize.height - notchHeight, width: (canvasSize.width - notchWidth) / 2, height: notchHeight),
            backingScaleFactor: 2.0,
            isBuiltIn: true,
            localizedName: "MacBook Pro"
        )
        return NotchGeometryProvider.computeGeometry(from: snapshot)
    }

    private static func makeFloatingGeometry(canvasSize: CGSize, menuBarHeight: CGFloat) -> NotchDisplayGeometry {
        let snapshot = ScreenSnapshot(
            displayID: 2,
            frame: CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height),
            visibleFrame: CGRect(x: 0, y: 0, width: canvasSize.width, height: canvasSize.height - menuBarHeight),
            safeAreaTop: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            backingScaleFactor: 2.0,
            isBuiltIn: false,
            localizedName: "External Display"
        )
        return NotchGeometryProvider.computeGeometry(from: snapshot)
    }

    /// Creates a deliberately non-square 320x200 artwork PNG with a crisp border and corner markers
    /// (`TL`, `TR`, `BL`, `BR`) so visual review proves `MediaArtworkView` never crops edges or corners.
    private static func createNonSquareTestAlbumArtPNG() throws -> Data {
        let size = CGSize(width: 320, height: 200)
        let artView = ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.14, green: 0.09, blue: 0.36),
                    Color(red: 0.56, green: 0.16, blue: 0.58),
                    Color(red: 0.94, green: 0.34, blue: 0.52)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.84, blue: 0.44),
                            Color(red: 0.98, green: 0.36, blue: 0.56)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 108, height: 108)
                .offset(y: -4)

            VStack(spacing: 4) {
                Spacer()
                ForEach(0..<4, id: \.self) { idx in
                    Rectangle()
                        .fill(Color(red: 0.12, green: 0.06, blue: 0.28).opacity(0.68))
                        .frame(height: CGFloat(2 + idx))
                }
            }
            .padding(.bottom, 28)

            // Corner markers & crisp outer border to detect any accidental cropping.
            VStack {
                HStack {
                    cornerTag("TL")
                    Spacer()
                    cornerTag("TR")
                }
                Spacer()
                HStack {
                    cornerTag("BL")
                    Spacer()
                    cornerTag("BR")
                }
            }
            .padding(8)

            Text("320×200")
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.95))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.45)))

            Rectangle()
                .strokeBorder(Color.white.opacity(0.92), lineWidth: 5)
        }
        .frame(width: size.width, height: size.height)

        let rep = try renderBitmap(artView, size: size, scale: 1.0)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 5, userInfo: [
                NSLocalizedDescriptionKey: "Failed to encode non-square sample album artwork PNG"
            ])
        }
        return png
    }

    private static func cornerTag(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 15, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color.black)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.yellow))
    }

    private static func makeSampleLiveCoordinator(
        shellState: PocketShellState,
        albumArtPNG: Data
    ) -> LiveSystemCoordinator {
        let live = LiveSystemCoordinator(
            shellState: shellState,
            haptics: HapticsService(isEnabled: false),
            autoStartDevSocket: false
        )

        let sampleDevices: [AudioOutputDeviceInfo] = [
            AudioOutputDeviceInfo(
                id: 101,
                name: "AirPods Pro",
                transportType: kAudioDeviceTransportTypeBluetooth,
                isDefault: true,
                volume: 0.68,
                isVolumeSettable: true,
                isMuted: false
            ),
            AudioOutputDeviceInfo(
                id: 102,
                name: "MacBook Pro スピーカー",
                transportType: kAudioDeviceTransportTypeBuiltIn,
                isDefault: false,
                volume: 0.52,
                isVolumeSettable: true,
                isMuted: false
            ),
            AudioOutputDeviceInfo(
                id: 103,
                name: "External Monitor (HDMI)",
                transportType: kAudioDeviceTransportTypeHDMI,
                isDefault: false,
                volume: nil,
                isVolumeSettable: false,
                isMuted: false
            )
        ]

        live.media.loadPreviewState(
            track: MediaTrackSnapshot(
                source: .appleMusic,
                title: "Midnight City",
                artist: "M83",
                album: "Hurry Up, We're Dreaming",
                duration: 243,
                position: 84,
                isPlaying: true,
                artworkPNGData: albumArtPNG,
                sampledAt: Date()
            ),
            outputDevices: sampleDevices
        )

        live.focus.loadPreviewState(
            phase: .work,
            remaining: 24 * 60 + 15,
            completedSessions: 2,
            isRunning: true
        )

        let now = Date()
        live.calendar.loadPreviewEvents([
            UpcomingCalendarEvent(
                id: "evt-1",
                title: "デザインレビュー（Liquid Glass UI）",
                startDate: now.addingTimeInterval(15 * 60),
                endDate: now.addingTimeInterval(60 * 60),
                isAllDay: false,
                calendarName: "仕事",
                location: "Zoom",
                meetingURL: URL(string: "https://zoom.us/j/1234567890")
            ),
            UpcomingCalendarEvent(
                id: "evt-2",
                title: "Swift 6.3 ビルド確認 MTG",
                startDate: now.addingTimeInterval(135 * 60),
                endDate: now.addingTimeInterval(180 * 60),
                isAllDay: false,
                calendarName: "開発",
                location: "Google Meet",
                meetingURL: URL(string: "https://meet.google.com/abc-defg-hij")
            ),
            UpcomingCalendarEvent(
                id: "evt-3",
                title: "スプリント振り返り",
                startDate: now.addingTimeInterval(300 * 60),
                endDate: now.addingTimeInterval(345 * 60),
                isAllDay: false,
                calendarName: "開発",
                location: "会議室 B",
                meetingURL: nil
            )
        ])

        live.devStatus.ingest(
            DevStatusEvent(
                state: .completed,
                source: "Swift CLI",
                title: "MacNoPocketCoreCheck",
                message: "統一フレーム・タブ設定・Top Safe Inset PASS",
                progress: 100,
                updatedAt: now.addingTimeInterval(-180)
            )
        )
        live.devStatus.ingest(
            DevStatusEvent(
                state: .running,
                source: "Claude Code",
                title: "Stage 5 UI 改修検証",
                message: "MacNoPocketLiveSystemCheck 実行中",
                progress: 72,
                updatedAt: now
            )
        )

        live.systemStatus.loadPreviewState(
            battery: SystemBatteryInfo(
                hasBattery: true,
                percentage: 84,
                isCharging: false,
                isPluggedIn: false,
                timeRemainingMinutes: 315
            ),
            devices: sampleDevices
        )

        live.voice.language = .japanese
        live.voice.transcript = "明日の午前10時から Liquid Glass のデザインレビューを開始します。"
        live.voice.translatedText = "The Liquid Glass design review will start at 10:00 AM tomorrow."
        live.voice.permissionState = .ready

        return live
    }

    private static func makeSampleCoordinator(
        shellState: PocketShellState,
        storage: LocalStorageManager,
        proposalPDF: URL,
        screenshotPNG: URL,
        memoTXT: URL,
        mockupPNG: URL,
        snippetCount: Int
    ) -> ProductivityCoordinator {
        let coordinator = ProductivityCoordinator(
            shellState: shellState,
            haptics: HapticsService(isEnabled: false),
            storage: storage
        )

        coordinator.shelf.addFiles([memoTXT, screenshotPNG, proposalPDF])

        // Keep Clipboard recording OFF so headless CI never touches NSPasteboard.general.
        let now = Date()
        coordinator.clipboard.insertManualEntry(
            ClipboardEntry(kind: .image, imageFilename: "screenshot_UI.png", createdAt: now.addingTimeInterval(-360), isPinned: false)
        )
        coordinator.clipboard.insertManualEntry(
            ClipboardEntry(kind: .text, textContent: "swift build -c release && ./scripts/build_app.sh", createdAt: now.addingTimeInterval(-180), isPinned: false)
        )
        coordinator.clipboard.insertManualEntry(
            ClipboardEntry(kind: .text, textContent: "お世話になっております。明日の 10:00 より仕様レビューをお願いいたします。", createdAt: now.addingTimeInterval(-60), isPinned: false)
        )
        coordinator.clipboard.insertManualEntry(
            ClipboardEntry(kind: .text, textContent: "https://developer.apple.com/documentation/vision", createdAt: now.addingTimeInterval(-10), isPinned: true)
        )

        let snippetSeeds: [(title: String, body: String, keyword: String, category: String)] = [
            ("挨拶メール", "お世話になっております。{{date_jp}} の進捗をご共有いたします。", "hi", "仕事"),
            ("議事録テンプレ", "# {{date}} 定例ミーティング\n- 議題:\n- 決定事項:", "mtg", "記録"),
            ("リリースビルド", "swift build -c release && ./scripts/build_app.sh", "rel", "開発"),
            ("引用スタンプ", "[{{datetime}}] {{clipboard}}", "clip", "記録"),
            ("PR レビュー依頼", "ご確認をお願いいたします。変更点・未検証項目を本文にまとめています。", "pr", "開発"),
            ("障害一次報告", "現在事象を調査中です。確認でき次第 {{time}} 目安で追報いたします。", "inc", "運用"),
            ("感謝メッセージ", "迅速なご対応ありがとうございました。引き続きよろしくお願いいたします。", "thx", "仕事"),
            ("日程候補送付", "下記の日程でご都合いかがでしょうか。\n- 候補1:\n- 候補2:", "cal", "仕事"),
            ("動作確認チェック", "- ビルド成功\n- 実機未検証項目を明記\n- スクリーンショット添付", "chk", "開発")
        ]
        for seed in snippetSeeds.prefix(snippetCount) {
            coordinator.snippets.add(
                title: seed.title,
                body: seed.body,
                shortcutKeyword: seed.keyword,
                category: seed.category
            )
        }

        coordinator.ocr.sourceDescription = "screenshot_UI.png"
        coordinator.ocr.extractedText = """
        Macのポケット — OCR プレビュー
        Vision オンデバイス OCR（日本語 / English）
        外部送信ゼロで端末内のみでテキストを抽出します。
        """

        coordinator.imageConverter.addFiles([screenshotPNG, mockupPNG])
        coordinator.imageConverter.format = .jpeg
        coordinator.imageConverter.quality = 0.85
        coordinator.imageConverter.isResizeEnabled = true
        coordinator.imageConverter.maxDimensionText = "1600"

        coordinator.pdfMerger.items = [
            PDFMergeInputItem(url: proposalPDF, displayName: "表紙_企画書.pdf", pageCount: 1, isImage: false),
            PDFMergeInputItem(url: proposalPDF, displayName: "仕様書_本文.pdf", pageCount: 2, isImage: false),
            PDFMergeInputItem(url: screenshotPNG, displayName: "screenshot_UI.png", pageCount: 1, isImage: true)
        ]

        return coordinator
    }

    private static func makeSlots(
        productivity: ProductivityCoordinator,
        liveSystem: LiveSystemCoordinator,
        shellState: PocketShellState,
        increaseContrast: Bool,
        snippetsInitiallyEditing: Bool
    ) -> PocketModuleSlots {
        PocketModuleSlots(
            contentForTab: { tab in
                switch tab {
                case .shelf:
                    return AnyView(
                        ShelfCardView(
                            store: productivity.shelf,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onSendToOCR: { _ in },
                            onSendToImageConverter: { _ in },
                            onSendToPDFMerger: { _ in },
                            onDropFeedback: {}
                        )
                    )
                case .media:
                    return AnyView(
                        MediaModuleView(
                            store: liveSystem.media,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            reduceMotion: true,
                            onFeedback: {}
                        )
                    )
                case .pdfMerger:
                    return AnyView(
                        PDFMergerModuleView(
                            store: productivity.pdfMerger,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .imageConverter:
                    return AnyView(
                        ImageConverterModuleView(
                            store: productivity.imageConverter,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .clipboard:
                    return AnyView(
                        ClipboardModuleView(
                            store: productivity.clipboard,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .snippets:
                    return AnyView(
                        SnippetModuleView(
                            store: productivity.snippets,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            initialIsEditing: snippetsInitiallyEditing,
                            initialDraftTitle: snippetsInitiallyEditing ? "週次進捗レポート" : "",
                            initialDraftKeyword: snippetsInitiallyEditing ? "rep" : "",
                            initialDraftCategory: snippetsInitiallyEditing ? "仕事" : "一般",
                            initialDraftBody: snippetsInitiallyEditing ? "# {{date_jp}} 進捗\n- 完了: ノッチ食い込み修正・固定サイズ統一\n- 次回: 実機での Liquid Glass 透過確認\n- 備考: テキスト領域は固定高さ内でスクロールします。\n- 追加行 5\n- 追加行 6" : "",
                            onFeedback: {}
                        )
                    )
                case .ocr:
                    return AnyView(
                        OCRModuleView(
                            store: productivity.ocr,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onSaveAsSnippet: { _ in },
                            onFeedback: {}
                        )
                    )
                case .focus:
                    return AnyView(
                        FocusModuleView(
                            store: liveSystem.focus,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .calendar:
                    return AnyView(
                        CalendarModuleView(
                            store: liveSystem.calendar,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .devStatus:
                    return AnyView(
                        DevStatusModuleView(
                            store: liveSystem.devStatus,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .system:
                    return AnyView(
                        SystemStatusModuleView(
                            store: liveSystem.systemStatus,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .voice:
                    return AnyView(
                        VoiceModuleView(
                            store: liveSystem.voice,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                case .weather:
                    return AnyView(
                        WeatherModuleView(
                            store: liveSystem.weather,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            onFeedback: {}
                        )
                    )
                }
            }
        )
    }

    static func renderBitmap<V: View>(
        _ view: V,
        size: CGSize,
        scale: CGFloat = 2.0
    ) throws -> NSBitmapImageRep {
        let root = view
            .frame(width: size.width, height: size.height)
            .preferredColorScheme(.dark)

        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.wantsLayer = true

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        window.setContentSize(size)
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        hosting.layoutSubtreeIfNeeded()

        let pixelsWide = max(1, Int((size.width * scale).rounded()))
        let pixelsHigh = max(1, Int((size.height * scale).rounded()))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to allocate NSBitmapImageRep"
            ])
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep
    }

    static func renderBackdropPair<V: View>(
        _ backdrop: V,
        size: CGSize,
        blurRadius: Double,
        scale: CGFloat = 2.0
    ) throws -> (sharp: NSImage, blurred: NSImage) {
        let sharpRep = try renderBitmap(backdrop, size: size, scale: scale)
        guard let sharpCG = sharpRep.cgImage else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Failed to extract CGImage from backdrop bitmap"
            ])
        }

        let sharpImage = NSImage(cgImage: sharpCG, size: size)
        let ciInput = CIImage(cgImage: sharpCG)
        let blurredCI = ciInput
            .clampedToExtent()
            .applyingGaussianBlur(sigma: blurRadius * Double(scale))
            .cropped(to: ciInput.extent)

        guard let blurredCG = ciContext.createCGImage(blurredCI, from: ciInput.extent) else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "CoreImage CIGaussianBlur failed"
            ])
        }

        let blurredImage = NSImage(cgImage: blurredCG, size: size)
        return (sharpImage, blurredImage)
    }

    static func renderPNG<V: View>(
        _ view: V,
        size: CGSize,
        scale: CGFloat = 2.0,
        to url: URL
    ) throws {
        let rep = try renderBitmap(view, size: size, scale: scale)
        guard let png = rep.representation(using: .png, properties: [:]), !png.isEmpty else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Failed to encode PNG for \(url.lastPathComponent)"
            ])
        }

        try png.write(to: url)
        print("WROTE: \(url.lastPathComponent) (\(rep.pixelsWide)x\(rep.pixelsHigh)px, \(png.count) bytes)")
    }
}

// MARK: - Expanded Notched Display

private struct ExpandedNotchedPreview: View {
    let canvasSize: CGSize
    let geometry: NotchDisplayGeometry
    let state: PocketShellState
    let sharpBackdrop: NSImage
    let blurredBackdrop: NSImage
    let smokeIntensity: Double
    let reduceTransparency: Bool
    let increaseContrast: Bool
    let slots: PocketModuleSlots
    let badgeText: String

    var body: some View {
        let cardSize = geometry.expandedCardSize()
        let silhouette = OverlaySilhouetteShape(
            isNotched: true,
            isExpanded: true,
            notchWidth: geometry.notchWidth,
            notchHeight: geometry.notchHeight,
            shoulderRadius: DesignTokens.expandedNotchShoulderRadius,
            bottomCornerRadius: DesignTokens.expandedOuterRadius
        )

        ZStack(alignment: .top) {
            Image(nsImage: sharpBackdrop)
                .resizable()
                .frame(width: canvasSize.width, height: canvasSize.height)

            if reduceTransparency {
                GlassSurfaceView(
                    silhouette: silhouette,
                    nativeCornerRadius: DesignTokens.expandedOuterRadius,
                    smokeIntensity: smokeIntensity,
                    preferClearGlassOnTahoe: false,
                    reduceTransparency: true,
                    increaseContrast: increaseContrast
                )
                .frame(width: cardSize.width, height: cardSize.height)
            } else {
                SimulatedGlassPanelBackdrop(
                    canvasSize: canvasSize,
                    panelSize: cardSize,
                    panelTopOffset: 0,
                    blurredBackdrop: blurredBackdrop,
                    silhouette: silhouette,
                    smokeIntensity: smokeIntensity,
                    increaseContrast: increaseContrast
                )
            }

            PocketExpandedShellView(
                state: state,
                reduceTransparency: reduceTransparency,
                increaseContrast: increaseContrast,
                reduceMotion: false,
                slots: slots,
                onSelectTab: { _ in },
                onTogglePin: {},
                onOpenSettings: {}
            )
            .frame(width: cardSize.width, height: cardSize.height, alignment: .top)

            SimulatedHardwareNotchCutout(width: geometry.notchWidth, height: geometry.notchHeight)

            previewBadge(badgeText)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 10)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .clipped()
    }
}

// MARK: - Scene 02: Resting States Comparison (Notched = Completely Invisible)

private struct RestingComparisonPreview: View {
    let screenSize: CGSize
    let notchedBackdrop: (sharp: NSImage, blurred: NSImage)
    let floatingBackdrop: (sharp: NSImage, blurred: NSImage)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Macのポケット — 閉状態（Resting States）比較")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
                Spacer()
                Text("ノッチあり = 完全非表示 / ノッチなし = メニューバー内の極小ハンドル（56×4 pt）")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
            }

            HStack(spacing: 24) {
                notchedCard
                floatingPillCard
            }
        }
        .padding(24)
        .frame(width: 1240, height: 380)
        .background(Color(red: 0.10, green: 0.11, blue: 0.14))
    }

    private var notchedCard: some View {
        let notchWidth: CGFloat = 176
        let notchHeight: CGFloat = 32
        let snapshot = ScreenSnapshot(
            displayID: 1,
            frame: CGRect(x: 0, y: 0, width: screenSize.width, height: screenSize.height),
            visibleFrame: CGRect(x: 0, y: 0, width: screenSize.width, height: screenSize.height - notchHeight),
            safeAreaTop: notchHeight,
            auxiliaryTopLeftArea: CGRect(x: 0, y: screenSize.height - notchHeight, width: (screenSize.width - notchWidth) / 2, height: notchHeight),
            auxiliaryTopRightArea: CGRect(x: (screenSize.width + notchWidth) / 2, y: screenSize.height - notchHeight, width: (screenSize.width - notchWidth) / 2, height: notchHeight),
            backingScaleFactor: 2.0,
            isBuiltIn: true,
            localizedName: "MacBook Pro"
        )
        let geo = NotchGeometryProvider.computeGeometry(from: snapshot)
        let triggerSize = geo.collapsedPanelFrame().size

        return VStack(alignment: .leading, spacing: 8) {
            Text("ノッチあり（UI 要素ゼロ・完全非表示／物理ノッチ矩形のみホバー判定）")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))

            ZStack(alignment: .top) {
                Image(nsImage: notchedBackdrop.sharp)
                    .resizable()
                    .frame(width: screenSize.width, height: screenSize.height)

                PocketCollapsedView(geometry: geo, nonNotchedStyle: .minimalHandle)
                    .frame(width: triggerSize.width, height: triggerSize.height)

                SimulatedHardwareNotchCutout(width: notchWidth, height: notchHeight)
            }
            .frame(width: screenSize.width, height: screenSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )
        }
    }

    private var floatingPillCard: some View {
        let menuBarHeight: CGFloat = 24
        let snapshot = ScreenSnapshot(
            displayID: 2,
            frame: CGRect(x: 0, y: 0, width: screenSize.width, height: screenSize.height),
            visibleFrame: CGRect(x: 0, y: 0, width: screenSize.width, height: screenSize.height - menuBarHeight),
            safeAreaTop: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            backingScaleFactor: 2.0,
            isBuiltIn: false,
            localizedName: "External Display"
        )
        let geo = NotchGeometryProvider.computeGeometry(from: snapshot)
        let collapsedFrame = geo.collapsedPanelFrame()
        let topOffset = screenSize.height - collapsedFrame.maxY

        return VStack(alignment: .leading, spacing: 8) {
            Text("ノッチなし（外部画面・メニューバー内に極小 56×4 pt ハンドルのみ／非表示も選択可）")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))

            ZStack(alignment: .top) {
                Image(nsImage: floatingBackdrop.sharp)
                    .resizable()
                    .frame(width: screenSize.width, height: screenSize.height)

                PocketCollapsedView(geometry: geo, nonNotchedStyle: .minimalHandle)
                    .frame(width: collapsedFrame.width, height: collapsedFrame.height)
                    .padding(.top, topOffset)
            }
            .frame(width: screenSize.width, height: screenSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )
        }
    }
}

// MARK: - Scene 03: Expanded Floating Pill (Non-Notched)

private struct ExpandedFloatingPillPreview: View {
    let canvasSize: CGSize
    let geometry: NotchDisplayGeometry
    let state: PocketShellState
    let sharpBackdrop: NSImage
    let blurredBackdrop: NSImage
    let smokeIntensity: Double
    let slots: PocketModuleSlots
    let badge: String

    var body: some View {
        let cardSize = geometry.expandedCardSize()
        let topOffset = geometry.expandedCardTopOffset()
        let silhouette = OverlaySilhouetteShape(
            isNotched: false,
            isExpanded: true,
            notchWidth: 0,
            notchHeight: 0,
            shoulderRadius: 0,
            bottomCornerRadius: DesignTokens.expandedOuterRadius
        )

        ZStack(alignment: .top) {
            Image(nsImage: sharpBackdrop)
                .resizable()
                .frame(width: canvasSize.width, height: canvasSize.height)

            SimulatedGlassPanelBackdrop(
                canvasSize: canvasSize,
                panelSize: cardSize,
                panelTopOffset: topOffset,
                blurredBackdrop: blurredBackdrop,
                silhouette: silhouette,
                smokeIntensity: smokeIntensity,
                increaseContrast: false
            )

            PocketExpandedShellView(
                state: state,
                reduceTransparency: false,
                increaseContrast: false,
                reduceMotion: false,
                slots: slots,
                onSelectTab: { _ in },
                onTogglePin: {},
                onOpenSettings: {}
            )
            .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
            .padding(.top, topOffset)

            previewBadge(badge)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 10)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .clipped()
    }
}

// MARK: - Simulated Backdrop & Glass Layer Helpers

private struct SimulatedGlassPanelBackdrop: View {
    let canvasSize: CGSize
    let panelSize: CGSize
    let panelTopOffset: CGFloat
    let blurredBackdrop: NSImage
    let silhouette: OverlaySilhouetteShape
    let smokeIntensity: Double
    let increaseContrast: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Image(nsImage: blurredBackdrop)
                .resizable()
                .frame(width: canvasSize.width, height: canvasSize.height)
                .overlay(
                    DesignTokens.visualEffectTint(
                        smokeIntensity: smokeIntensity,
                        increaseContrast: increaseContrast
                    )
                )
                .mask(alignment: .top) {
                    silhouette
                        .frame(width: panelSize.width, height: panelSize.height)
                        .padding(.top, panelTopOffset)
                }

            silhouette
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.09),
                            Color.white.opacity(0.02),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
                .frame(width: panelSize.width, height: panelSize.height)
                .padding(.top, panelTopOffset)

            silhouette
                .stroke(
                    DesignTokens.rimGradient(increaseContrast: increaseContrast),
                    lineWidth: DesignTokens.rimLineWidth(increaseContrast: increaseContrast)
                )
                .frame(width: panelSize.width, height: panelSize.height)
                .padding(.top, panelTopOffset)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
    }
}

private struct SimulatedHardwareNotchCutout: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: 10,
            bottomTrailingRadius: 10,
            topTrailingRadius: 0,
            style: .continuous
        )
        .fill(Color.black)
        .frame(width: width, height: height)
        .overlay(
            Circle()
                .fill(Color(red: 0.14, green: 0.18, blue: 0.25))
                .frame(width: 7, height: 7)
        )
    }
}

private struct SimulatedDesktopBackdrop: View {
    let size: CGSize
    let menuBarHeight: CGFloat
    let showSplitWindows: Bool
    let warmWallpaper: Bool
    let compactMenuItems: Bool

    var body: some View {
        ZStack(alignment: .top) {
            if warmWallpaper {
                LinearGradient(
                    colors: [
                        Color(red: 0.27, green: 0.42, blue: 0.72),
                        Color(red: 0.64, green: 0.56, blue: 0.74),
                        Color(red: 0.91, green: 0.73, blue: 0.56)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.20, green: 0.34, blue: 0.66),
                        Color(red: 0.38, green: 0.52, blue: 0.78),
                        Color(red: 0.58, green: 0.62, blue: 0.80)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            if showSplitWindows {
                splitWindows
                    .padding(.top, menuBarHeight + 56)
                    .padding(.horizontal, 48)
            } else {
                singleBrowserWindow
                    .padding(.top, menuBarHeight + 66)
                    .padding(.horizontal, 44)
            }

            HStack(spacing: 12) {
                Text("Finder")
                    .font(.system(size: 11, weight: .semibold))
                Text("File")
                Text("Edit")
                if !compactMenuItems {
                    Text("View")
                    Text("Go")
                    Text("Window")
                }
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.100")
                Text("09:41")
                    .monospacedDigit()
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.92))
            .padding(.horizontal, 14)
            .frame(height: menuBarHeight)
            .background(Color.black.opacity(0.18))
        }
        .frame(width: size.width, height: size.height)
    }

    private var splitWindows: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                windowTitleBar(dark: true)
                VStack(alignment: .leading, spacing: 7) {
                    codeLine("import SwiftUI", color: .pink.opacity(0.88))
                    codeLine("import AppKit", color: .pink.opacity(0.88))
                    codeLine("struct GlassSurfaceView: View {", color: .cyan.opacity(0.85))
                    codeLine("    let silhouette: OverlaySilhouetteShape", color: .white.opacity(0.80))
                    codeLine("    let smokeIntensity: Double = 0.56", color: .orange.opacity(0.85))
                    codeLine("    var body: some View {", color: .green.opacity(0.82))
                    codeLine("        NSGlassEffectView()", color: .yellow.opacity(0.85))
                    codeLine("            .clipShape(silhouette)", color: .white.opacity(0.75))
                    codeLine("    }", color: .white.opacity(0.75))
                    codeLine("}", color: .cyan.opacity(0.85))
                    codeLine("// Liquid Glass translucency check", color: .gray.opacity(0.80))
                    codeLine("let contrastTarget = 4.5", color: .purple.opacity(0.82))
                }
                .padding(16)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 0.11, green: 0.12, blue: 0.15))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 14, y: 8)

            VStack(alignment: .leading, spacing: 0) {
                windowTitleBar(dark: false)
                VStack(alignment: .leading, spacing: 10) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color(red: 0.88, green: 0.90, blue: 0.94))
                        .frame(width: 170, height: 14)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(red: 0.92, green: 0.93, blue: 0.96))
                        .frame(maxWidth: .infinity)
                        .frame(height: 10)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(red: 0.92, green: 0.93, blue: 0.96))
                        .frame(width: 240, height: 10)
                    Text("White browser backdrop test — legibility check")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(red: 0.22, green: 0.25, blue: 0.30))
                        .padding(.top, 4)
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(red: 0.94, green: 0.96, blue: 0.99))
                        .frame(height: 130)
                }
                .padding(18)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        }
    }

    private var singleBrowserWindow: some View {
        VStack(alignment: .leading, spacing: 0) {
            windowTitleBar(dark: false)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.86, green: 0.89, blue: 0.94))
                    .frame(width: 180, height: 12)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.91, green: 0.93, blue: 0.96))
                    .frame(maxWidth: .infinity)
                    .frame(height: 10)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.91, green: 0.93, blue: 0.96))
                    .frame(width: 260, height: 10)
            }
            .padding(16)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 6)
    }

    private func windowTitleBar(dark: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 9, height: 9)
            Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 9, height: 9)
            Circle().fill(Color(red: 0.15, green: 0.79, blue: 0.25)).frame(width: 9, height: 9)
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(dark ? Color.white.opacity(0.05) : Color(red: 0.94, green: 0.95, blue: 0.97))
    }

    private func codeLine(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

private func previewBadge(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(Color.white.opacity(0.86))
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.60)))
}

MainActor.assumeIsolated {
    do {
        try PreviewRenderer.run()
        exit(0)
    } catch {
        fputs("ERROR: \(error)\n", stderr)
        exit(1)
    }
}
