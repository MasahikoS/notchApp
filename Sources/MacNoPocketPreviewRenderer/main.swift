import AppKit
import CoreAudio
import Foundation
import MacNoPocketCore
import MacNoPocketLiveSystem
import MacNoPocketProductivity
import SwiftUI

/// Headless offscreen renderer for Stage 6 real-device 5-point overhaul verification on macOS CI runners.
///
/// Renders the real `MacNoPocketCore`, `MacNoPocketProductivity`, and `MacNoPocketLiveSystem` SwiftUI views
/// using the actual pure-black `GlassSurfaceView` + `OverlaySilhouetteShape` outer silhouette (21 PNGs).
@MainActor
private enum PreviewRenderer {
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
        let screenshotThumbData = try createColorfulThumbnailPNG(
            primary: Color(red: 0.16, green: 0.56, blue: 0.94),
            secondary: Color(red: 0.36, green: 0.86, blue: 0.72),
            label: "UI"
        )
        try screenshotThumbData.write(to: screenshotPNG)

        try Data(String(repeating: "Macのポケット議事録メモ\n", count: 40).utf8).write(to: memoTXT)

        let mockupThumbData = try createColorfulThumbnailPNG(
            primary: Color(red: 0.88, green: 0.34, blue: 0.56),
            secondary: Color(red: 0.98, green: 0.72, blue: 0.28),
            label: "HDR"
        )
        try mockupThumbData.write(to: mockupPNG)

        let thumbImages: [String: NSImage] = [
            screenshotPNG.standardizedFileURL.path: NSImage(data: screenshotThumbData) ?? NSImage(),
            mockupPNG.standardizedFileURL.path: NSImage(data: mockupThumbData) ?? NSImage()
        ]

        print("=== MacNoPocketPreviewRenderer (Stage 7 Subtractive Craft Polish) ===")
        print("Output directory: \(outputDir.path)")

        let expandedCanvasSize = CGSize(width: 900, height: 470)
        let notchedBackdrop = try renderImage(
            SimulatedDesktopBackdrop(
                size: expandedCanvasSize,
                menuBarHeight: 32,
                showSplitWindows: true,
                warmWallpaper: false,
                compactMenuItems: false
            ),
            size: expandedCanvasSize
        )
        let floatingBackdrop = try renderImage(
            SimulatedDesktopBackdrop(
                size: expandedCanvasSize,
                menuBarHeight: 24,
                showSplitWindows: true,
                warmWallpaper: false,
                compactMenuItems: false
            ),
            size: expandedCanvasSize
        )

        let restingScreenSize = CGSize(width: 584, height: 268)
        let restingNotchedBackdrop = try renderImage(
            SimulatedDesktopBackdrop(
                size: restingScreenSize,
                menuBarHeight: 32,
                showSplitWindows: false,
                warmWallpaper: true,
                compactMenuItems: true
            ),
            size: restingScreenSize
        )
        let restingFloatingBackdrop = try renderImage(
            SimulatedDesktopBackdrop(
                size: restingScreenSize,
                menuBarHeight: 24,
                showSplitWindows: false,
                warmWallpaper: true,
                compactMenuItems: false
            ),
            size: restingScreenSize
        )

        let wideAlbumArtPNG = try createNonSquareTestAlbumArtPNG()
        let notchedGeo = makeNotchedGeometry(canvasSize: expandedCanvasSize)
        let sampleFiles = (proposalPDF, screenshotPNG, memoTXT, mockupPNG)

        // 00: Full 14-inch MacBook Pro screen scale (1512x982 pt, pure black merged with notch)
        let fullMacBookSize = CGSize(width: 1512, height: 982)
        let fullMacBookBackdrop = try renderImage(
            SimulatedDesktopBackdrop(
                size: fullMacBookSize,
                menuBarHeight: 32,
                showSplitWindows: true,
                warmWallpaper: false,
                compactMenuItems: false
            ),
            size: fullMacBookSize,
            scale: 1.0
        )
        let fullMacBookGeo = makeNotchedGeometry(canvasSize: fullMacBookSize)
        try renderTabScene(
            filename: "00_macbook_full_screen_scale.png",
            geometry: fullMacBookGeo,
            canvasSize: fullMacBookSize,
            backdrop: fullMacBookBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            increaseContrast: false,
            scale: 1.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-00",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "00 14インチ MacBook Pro 実画面比率（1512×982 pt）・引き算＆同心角丸ポリッシュ",
            shelfViewMode: .list
        )

        // 01: Shelf List mode
        try renderTabScene(
            filename: "01_expanded_shelf_list.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-01-list",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "01 一時置き場（一覧・中央揃えタブ・枠線引き算・同心角丸 24/16/8/4pt）",
            shelfViewMode: .list
        )

        // 01b: Shelf Grid mode with real thumbnails
        try renderTabScene(
            filename: "01b_expanded_shelf_grid.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-01b-grid",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "01b 一時置き場（グリッド・枠線なしトーン面＆同心角丸）",
            shelfViewMode: .grid
        )

        // 01c: Shelf Empty state (calm secondary icon, cleaned title, borderless at rest)
        try renderTabScene(
            filename: "01c_expanded_shelf_empty.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-01c-empty",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "01c 一時置き場 空状態（静かなグレーアイコン・非ドラッグ時枠線なし）",
            shelfViewMode: .list,
            populateShelf: false
        )

        // 01d: 9-tab overflow proving tab strip stays strictly left of Pin + Settings
        try renderTabScene(
            filename: "01d_tabbar_many_tabs.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs + [.snippets, .ocr, .focus, .calendar],
            selectedTab: .shelf,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-01d-many-tabs",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "01d 9タブ有効時（横スクロール領域が右端ピン／設定ボタンと非干渉）",
            shelfViewMode: .list
        )

        // 02: Resting comparison (notched = completely invisible; non-notched = 56x4pt handle)
        let comparisonSize = CGSize(width: 1240, height: 380)
        try renderPNG(
            RestingComparisonPreview(
                screenSize: restingScreenSize,
                notchedBackdrop: restingNotchedBackdrop,
                floatingBackdrop: restingFloatingBackdrop
            ),
            size: comparisonSize,
            to: outputDir.appendingPathComponent("02_resting_comparison.png")
        )

        // 03: Expanded floating pill (non-notched black Dynamic Island)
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
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            snippetCount: 4,
            shelfViewMode: .grid,
            populateShelf: true,
            populatePDF: true,
            populateImages: true
        )
        let floatingLive = makeSampleLiveCoordinator(shellState: floatingState, albumArtPNG: wideAlbumArtPNG)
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
                backdrop: floatingBackdrop,
                slots: floatingSlots,
                badge: "03 外部ディスプレイ（ノッチなし）ブラック浮遊展開・グリッド表示・ピン留め ON"
            ),
            size: expandedCanvasSize,
            to: outputDir.appendingPathComponent("03_expanded_floating_pill.png")
        )

        // 04: Increase Contrast crisp rim & elevated dark-neutral inner cards on pure black
        try renderTabScene(
            filename: "04_accessibility_increase_contrast.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .shelf,
            isPinned: false,
            increaseContrast: true,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-04-contrast",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "04 Increase Contrast（純黒外枠＋強調リム＆高コントラスト境界線）",
            shelfViewMode: .list
        )

        // 05: Media player on pitch-black shell with 320x200 uncropped square artwork
        try renderTabScene(
            filename: "05_media_player_square_artwork.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .media,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-05-media",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "05 音楽（上下バランス調整・細身スライダー・枠線なし操作・MacBook Air スピーカー表示）"
        )

        // 06 / 06b: PDF Merger populated & empty
        try renderTabScene(
            filename: "06_pdf_merger.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .pdfMerger,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-06-pdf",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "06 PDF 結合（doc.on.doc アイコン・36pt 固定ツールバー・枠線引き算）",
            populatePDF: true
        )
        try renderTabScene(
            filename: "06b_pdf_merger_empty.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .pdfMerger,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-06b-pdf-empty",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "06b PDF 結合 空状態（見出し整理＆静かなグレーアイコン）",
            populatePDF: false
        )

        // 07 / 07b: Image Converter populated & empty
        try renderTabScene(
            filename: "07_image_converter.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .imageConverter,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-07-img",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "07 画像変換（細身画質スライダー・フォーカス時のみ入力枠線）",
            populateImages: true
        )
        try renderTabScene(
            filename: "07b_image_converter_empty.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .imageConverter,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-07b-img-empty",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "07b 画像変換 空状態（静かなグレーアイコン・PDF 結合とアンカー完全一致）",
            populateImages: false
        )

        // 08: Clipboard list, 08b: Image Force Touch/inline preview, 08c: Long text inline preview
        try renderTabScene(
            filename: "08_clipboard.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .clipboard,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-08-clip",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "08 履歴（実画像サムネイル・解像度・等幅時刻・強押し／Space プレビュー対応）"
        )
        try renderTabScene(
            filename: "08b_clipboard_preview_image.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .clipboard,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-08b-clip-img",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "08b 履歴 ノッチ内画像プレビュー（scaledToFit 無欠損・固定枠内）",
            clipboardPreviewMode: .image
        )
        try renderTabScene(
            filename: "08c_clipboard_preview_text.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs,
            selectedTab: .clipboard,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-08c-clip-txt",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "08c 履歴 ノッチ内長文プレビュー（スクロール・テキスト選択対応）",
            clipboardPreviewMode: .text
        )

        // 09 & 10: Snippets list (9 items) and editor
        try renderTabScene(
            filename: "09_snippets_list_long.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs + [.snippets],
            selectedTab: .snippets,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-09-snippets",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "09 定型文一覧 9 件（控えめカテゴリ・枠線なしコピー・内部 ScrollView）",
            snippetCount: 9
        )
        try renderTabScene(
            filename: "10_snippets_editor.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs + [.snippets],
            selectedTab: .snippets,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-10-snippets-editor",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "10 定型文エディタ（36pt 固定ツールバー・フォーカス時のみ枠線）",
            snippetCount: 9,
            snippetsInitiallyEditing: true
        )

        // 11–17: Opt-in standalone tabs
        let optInTabs: [(filename: String, tab: PocketTab, badge: String, enableWeatherPreview: Bool)] = [
            ("11_ocr.png", .ocr, "11 OCR（フォーカス時のみ枠線・純黒一体シェル）", false),
            ("12_focus.png", .focus, "12 集中ポモドーロ（控えめフェーズ・枠線なし操作）", false),
            ("13_calendar.png", .calendar, "13 カレンダー（2 カラム：月グリッド＆選択日予定リスト）", false),
            ("14_dev_status.png", .devStatus, "14 開発連携 AI / IDE（枠線なしトーン面カード）", false),
            ("15_system.png", .system, "15 システム・音声出力（細身音量スライダー・84%）", false),
            ("16_voice.png", .voice, "16 音声・翻訳（控えめ言語チップ・枠線なしコピー）", false),
            ("17_weather.png", .weather, "17 天気（初期 OFF・任意有効化例）", true)
        ]
        for (idx, item) in optInTabs.enumerated() {
            try renderTabScene(
                filename: item.filename,
                geometry: notchedGeo,
                canvasSize: expandedCanvasSize,
                backdrop: notchedBackdrop,
                visibleTabs: PocketTab.defaultVisibleTabs + [item.tab],
                selectedTab: item.tab,
                isPinned: false,
                increaseContrast: false,
                scale: 2.0,
                fixturesRoot: fixturesRoot,
                storageName: "storage-opt-\(idx)",
                sampleFiles: sampleFiles,
                thumbImages: thumbImages,
                clipboardThumbData: screenshotThumbData,
                albumArtPNG: wideAlbumArtPNG,
                outputDir: outputDir,
                badge: item.badge,
                enableWeatherPreview: item.enableWeatherPreview
            )
        }

        // 18 / 18b: CacheWatch in-notch overview & opaque clean-preview overlay
        try renderTabScene(
            filename: "18_cache_watch.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs + [.cacheWatch],
            selectedTab: .cacheWatch,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-18-cache",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "18 キャッシュ見張り番（空き 248 GB / 512 GB・安全/注意/表示のみ）",
            cacheWatchInitialMode: .overview
        )

        try renderTabScene(
            filename: "18b_cache_watch_clean_preview.png",
            geometry: notchedGeo,
            canvasSize: expandedCanvasSize,
            backdrop: notchedBackdrop,
            visibleTabs: PocketTab.defaultVisibleTabs + [.cacheWatch],
            selectedTab: .cacheWatch,
            isPinned: false,
            increaseContrast: false,
            scale: 2.0,
            fixturesRoot: fixturesRoot,
            storageName: "storage-18b-cache-clean",
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: screenshotThumbData,
            albumArtPNG: wideAlbumArtPNG,
            outputDir: outputDir,
            badge: "18b キャッシュ見張り番 掃除プレビュー（起動中除外・直近7日保護・不透明背景）",
            cacheWatchInitialMode: .cleanPreview
        )

        // 18c: Standalone CacheWatchDetailView (30-day stacked bar chart & summary)
        let detailState = PocketShellState(geometry: notchedGeo, visibleTabs: PocketTab.defaultVisibleTabs + [.cacheWatch])
        let detailLive = makeSampleLiveCoordinator(shellState: detailState, albumArtPNG: wideAlbumArtPNG)
        let detailWindowSize = CGSize(width: 720, height: 600)
        try renderPNG(
            CacheWatchDetailView(store: detailLive.cacheWatch, initialTab: .trend)
                .frame(width: detailWindowSize.width, height: detailWindowSize.height)
                .background(Color(nsColor: .windowBackgroundColor)),
            size: detailWindowSize,
            scale: 2.0,
            to: outputDir.appendingPathComponent("18c_cache_watch_detail_window.png")
        )

        print("All 28 preview PNGs rendered successfully.")
    }

    private enum ClipboardPreviewMode {
        case none
        case image
        case text
    }

    private static func renderTabScene(
        filename: String,
        geometry: NotchDisplayGeometry,
        canvasSize: CGSize,
        backdrop: NSImage,
        visibleTabs: [PocketTab],
        selectedTab: PocketTab,
        isPinned: Bool,
        increaseContrast: Bool,
        scale: CGFloat,
        fixturesRoot: URL,
        storageName: String,
        sampleFiles: (proposalPDF: URL, screenshotPNG: URL, memoTXT: URL, mockupPNG: URL),
        thumbImages: [String: NSImage],
        clipboardThumbData: Data,
        albumArtPNG: Data,
        outputDir: URL,
        badge: String,
        snippetCount: Int = 4,
        snippetsInitiallyEditing: Bool = false,
        enableWeatherPreview: Bool = false,
        shelfViewMode: ShelfViewMode = .list,
        populateShelf: Bool = true,
        populatePDF: Bool = true,
        populateImages: Bool = true,
        clipboardPreviewMode: ClipboardPreviewMode = .none,
        cacheWatchInitialMode: CacheWatchModuleView.InitialPreviewMode = .overview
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
            sampleFiles: sampleFiles,
            thumbImages: thumbImages,
            clipboardThumbData: clipboardThumbData,
            snippetCount: snippetCount,
            shelfViewMode: shelfViewMode,
            populateShelf: populateShelf,
            populatePDF: populatePDF,
            populateImages: populateImages,
            includeLongClipboardText: clipboardPreviewMode == .text
        )
        let live = makeSampleLiveCoordinator(shellState: state, albumArtPNG: albumArtPNG)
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

        let previewEntryID: UUID? = {
            switch clipboardPreviewMode {
            case .none:
                return nil
            case .image:
                return prod.clipboard.entries.first(where: { $0.kind == .image })?.id
            case .text:
                return prod.clipboard.entries.first(where: { $0.kind == .text && ($0.textContent?.count ?? 0) > 80 })?.id
            }
        }()

        let slots = makeSlots(
            productivity: prod,
            liveSystem: live,
            shellState: state,
            increaseContrast: increaseContrast,
            snippetsInitiallyEditing: snippetsInitiallyEditing,
            clipboardPreviewEntryID: previewEntryID,
            cacheWatchInitialMode: cacheWatchInitialMode
        )

        try renderPNG(
            ExpandedNotchedPreview(
                canvasSize: canvasSize,
                geometry: geometry,
                state: state,
                backdrop: backdrop,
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

    private static func createColorfulThumbnailPNG(
        primary: Color,
        secondary: Color,
        label: String
    ) throws -> Data {
        let size = CGSize(width: 160, height: 112)
        let view = ZStack {
            LinearGradient(
                colors: [primary, secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.18))
                .padding(14)
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 72, height: 8)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.white.opacity(0.55))
                    .frame(width: 52, height: 6)
                Text(label)
                    .font(.system(size: 16, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.white)
            }
        }
        .frame(width: size.width, height: size.height)

        let rep = try renderBitmap(view, size: size, scale: 1.0)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 6, userInfo: [
                NSLocalizedDescriptionKey: "Failed to encode thumbnail fixture PNG"
            ])
        }
        return png
    }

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
            autoStartDevSocket: false,
            autoStartCacheWatch: false
        )

        let sampleDevices: [AudioOutputDeviceInfo] = [
            AudioOutputDeviceInfo(
                id: 101,
                name: "MacBook Air スピーカー",
                transportType: kAudioDeviceTransportTypeBuiltIn,
                isDefault: true,
                volume: 0.68,
                isVolumeSettable: true,
                isMuted: false
            ),
            AudioOutputDeviceInfo(
                id: 102,
                name: "AirPods Pro",
                transportType: kAudioDeviceTransportTypeBluetooth,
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
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let todayDay = calendar.component(.day, from: now)
        let offsetA = todayDay <= 20 ? 2 : -2
        let offsetB = todayDay <= 20 ? 5 : -5
        let offsetC = todayDay >= 10 ? -6 : 9
        let otherDayA = calendar.date(byAdding: .day, value: offsetA, to: todayStart) ?? now
        let otherDayB = calendar.date(byAdding: .day, value: offsetB, to: todayStart) ?? now
        let otherDayC = calendar.date(byAdding: .day, value: offsetC, to: todayStart) ?? now

        live.calendar.loadPreviewEvents(
            [
                UpcomingCalendarEvent(
                    id: "evt-1",
                    title: "デザインレビュー（Dynamic Island）",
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
                    title: "UI 実機テスト振り返り",
                    startDate: otherDayA.addingTimeInterval(11 * 3600),
                    endDate: otherDayA.addingTimeInterval(12 * 3600),
                    isAllDay: false,
                    calendarName: "仕事",
                    location: "会議室 B",
                    meetingURL: nil
                ),
                UpcomingCalendarEvent(
                    id: "evt-4",
                    title: "リリース判定チェック",
                    startDate: otherDayB.addingTimeInterval(15 * 3600),
                    endDate: otherDayB.addingTimeInterval(16 * 3600),
                    isAllDay: false,
                    calendarName: "開発",
                    location: "Zoom",
                    meetingURL: URL(string: "https://zoom.us/j/9876543210")
                ),
                UpcomingCalendarEvent(
                    id: "evt-5",
                    title: "スプリント計画",
                    startDate: otherDayC.addingTimeInterval(10 * 3600),
                    endDate: otherDayC.addingTimeInterval(11 * 3600),
                    isAllDay: false,
                    calendarName: "仕事",
                    location: "Google Meet",
                    meetingURL: URL(string: "https://meet.google.com/xyz-uvwx-rst")
                )
            ],
            selectedDate: now,
            displayedMonth: now,
            calendar: calendar
        )

        live.devStatus.ingest(
            DevStatusEvent(
                state: .completed,
                source: "Swift CLI",
                title: "MacNoPocketCoreCheck",
                message: "厳密ノッチ座標・統一36ptツールバー PASS",
                progress: 100,
                updatedAt: now.addingTimeInterval(-180)
            )
        )
        live.devStatus.ingest(
            DevStatusEvent(
                state: .running,
                source: "Claude Code",
                title: "Stage 6 純黒一体型 UI 検証",
                message: "MacNoPocketLiveSystemCheck 実行中",
                progress: 78,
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
        live.voice.transcript = "明日の午前10時から Dynamic Island のデザインレビューを開始します。"
        live.voice.translatedText = "The Dynamic Island design review will start at 10:00 AM tomorrow."
        live.voice.permissionState = .ready

        let byID = Dictionary(uniqueKeysWithValues: CacheCategoryDefinition.defaultCatalog.map { ($0.id, $0) })
        let staleDate = now.addingTimeInterval(-14 * 86_400)
        let recentDate = now.addingTimeInterval(-2 * 86_400)
        let gb: Int64 = 1_000_000_000
        var cwResults: [CacheCategoryScanResult] = []
        if let def = byID["davinci_resolve_cache"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 18_400_000_000,
                    resolvedPaths: ["~/Movies/CacheClip"],
                    lastModified: recentDate,
                    cleanableEntries: [
                        CacheCleanableEntry(url: URL(fileURLWithPath: "/tmp/davinci/clip1"), sizeBytes: 18_400_000_000, lastModified: staleDate, isRecentProtected: false)
                    ],
                    runningAppBlockingName: "DaVinci Resolve"
                )
            )
        }
        if let def = byID["xcode_derived_data"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 9_200_000_000,
                    resolvedPaths: ["~/Library/Developer/Xcode/DerivedData"],
                    lastModified: staleDate,
                    cleanableEntries: [
                        CacheCleanableEntry(url: URL(fileURLWithPath: "/tmp/xcode/MacNoPocket-abc"), sizeBytes: 5_800_000_000, lastModified: staleDate, isRecentProtected: false),
                        CacheCleanableEntry(url: URL(fileURLWithPath: "/tmp/xcode/LegacyApp-xyz"), sizeBytes: 3_400_000_000, lastModified: staleDate, isRecentProtected: false)
                    ]
                )
            )
        }
        if let def = byID["adobe_media_cache"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 6_100_000_000,
                    resolvedPaths: ["~/Library/Application Support/Adobe/Common/Media Cache Files"],
                    lastModified: recentDate,
                    cleanableEntries: [
                        CacheCleanableEntry(url: URL(fileURLWithPath: "/tmp/adobe/old_proj"), sizeBytes: 4_900_000_000, lastModified: staleDate, isRecentProtected: false),
                        CacheCleanableEntry(url: URL(fileURLWithPath: "/tmp/adobe/active_proj"), sizeBytes: 1_200_000_000, lastModified: recentDate, isRecentProtected: true)
                    ]
                )
            )
        }
        if let def = byID["blender_temp"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 2_300_000_000,
                    resolvedPaths: ["~/Library/Caches/Blender"],
                    lastModified: staleDate,
                    cleanableEntries: []
                )
            )
        }
        if let def = byID["browser_cache"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 1_800_000_000,
                    resolvedPaths: ["~/Library/Caches/Google/Chrome"],
                    lastModified: recentDate,
                    cleanableEntries: []
                )
            )
        }
        if let def = byID["ios_backups"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 42_000_000_000,
                    resolvedPaths: ["~/Library/Application Support/MobileSync/Backup"],
                    lastModified: now.addingTimeInterval(-5 * 86_400),
                    cleanableEntries: [],
                    detailNote: def.displayOnlyGuidance
                )
            )
        }
        if let def = byID["homebrew_cache"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 60_000_000,
                    resolvedPaths: ["~/Library/Caches/Homebrew"],
                    lastModified: staleDate,
                    cleanableEntries: []
                )
            )
        }
        if let def = byID["gradle_cache"] {
            cwResults.append(
                CacheCategoryScanResult(
                    definition: def,
                    totalBytes: 30_000_000,
                    resolvedPaths: ["~/.gradle/caches"],
                    lastModified: staleDate,
                    cleanableEntries: []
                )
            )
        }

        let currentSafeBytes: Int64 = 33_790_000_000
        let currentCautionBytes: Int64 = 4_100_000_000
        let currentProtectedBytes: Int64 = 42_000_000_000
        var snapshots: [CacheDailySnapshot] = []
        for dayOffset in (0..<30).reversed() {
            let d = now.addingTimeInterval(-Double(dayOffset) * 86_400)
            let safeB: Int64
            if dayOffset == 7 {
                safeB = currentSafeBytes - 3_200_000_000
            } else {
                let ramp = Double(29 - dayOffset) / 29.0
                safeB = Int64(24_000_000_000 + ramp * Double(currentSafeBytes - 24_000_000_000) + Double((dayOffset % 4) * 350_000_000))
            }
            let effectiveSafe = (dayOffset == 0) ? currentSafeBytes : safeB
            let effectiveCaution = (dayOffset == 0) ? currentCautionBytes : Int64(3_500_000_000 + Int64((29 - dayOffset) * 20_000_000))
            let effectiveFree = (dayOffset == 0) ? 248 * gb : (256 * gb - Int64(29 - dayOffset) * 280_000_000)
            snapshots.append(
                CacheDailySnapshot(
                    date: d,
                    freeBytes: effectiveFree,
                    totalBytes: 512 * gb,
                    safeCacheBytes: effectiveSafe,
                    cautionCacheBytes: effectiveCaution,
                    protectedCacheBytes: currentProtectedBytes
                )
            )
        }
        let prevMonth = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let history: [CacheCleanupRecord] = [
            CacheCleanupRecord(date: prevMonth, categoryNames: ["DaVinci Resolve キャッシュ", "Xcode DerivedData"], freedBytes: 32_000_000_000, itemCount: 14),
            CacheCleanupRecord(date: now.addingTimeInterval(-6 * 86_400), categoryNames: ["Adobe Media Cache"], freedBytes: 6_400_000_000, itemCount: 8)
        ]

        live.cacheWatch.loadPreviewState(
            volume: VolumeCapacityInfo(totalBytes: 512 * gb, availableImportantBytes: 248 * gb, availableStandardBytes: 236 * gb, measuredAt: now),
            results: cwResults,
            snapshots: snapshots,
            history: history,
            fullDiskAccessState: .granted
        )

        return live
    }

    private static func makeSampleCoordinator(
        shellState: PocketShellState,
        storage: LocalStorageManager,
        sampleFiles: (proposalPDF: URL, screenshotPNG: URL, memoTXT: URL, mockupPNG: URL),
        thumbImages: [String: NSImage],
        clipboardThumbData: Data,
        snippetCount: Int,
        shelfViewMode: ShelfViewMode,
        populateShelf: Bool,
        populatePDF: Bool,
        populateImages: Bool,
        includeLongClipboardText: Bool = false
    ) -> ProductivityCoordinator {
        let coordinator = ProductivityCoordinator(
            shellState: shellState,
            haptics: HapticsService(isEnabled: false),
            storage: storage
        )

        coordinator.shelf.viewMode = shelfViewMode
        if populateShelf {
            coordinator.shelf.addFiles([sampleFiles.memoTXT, sampleFiles.mockupPNG, sampleFiles.screenshotPNG, sampleFiles.proposalPDF])
            for item in coordinator.shelf.items {
                if let img = thumbImages[item.filePath] {
                    coordinator.shelf.setPreviewThumbnail(img, for: item)
                }
            }
        }

        // Keep Clipboard recording OFF so headless CI never touches NSPasteboard.general.
        let now = Date()
        try? storage.ensureDirectory(at: storage.clipboardImagesDirectory)
        let clipImgURL = storage.clipboardImagesDirectory.appendingPathComponent("screenshot_UI.png")
        try? clipboardThumbData.write(to: clipImgURL)
        let clipImageEntry = ClipboardEntry(
            kind: .image,
            imageFilename: "screenshot_UI.png",
            imagePixelWidth: 160,
            imagePixelHeight: 112,
            createdAt: now.addingTimeInterval(-360),
            isPinned: false
        )
        coordinator.clipboard.insertManualEntry(clipImageEntry)
        if let clipNSImage = NSImage(data: clipboardThumbData) {
            coordinator.clipboard.setPreviewImage(clipNSImage, dimensions: "160×112", for: clipImageEntry.id)
        }
        coordinator.clipboard.insertManualEntry(
            ClipboardEntry(kind: .text, textContent: "swift build -c release && ./scripts/build_app.sh", createdAt: now.addingTimeInterval(-180), isPinned: false)
        )
        coordinator.clipboard.insertManualEntry(
            ClipboardEntry(kind: .text, textContent: "お世話になっております。明日の 10:00 より仕様レビューをお願いいたします。", createdAt: now.addingTimeInterval(-60), isPinned: false)
        )
        if includeLongClipboardText {
            let longText = """
            【Macのポケット Stage 8 リリース確認メモ】
            1. クリップボード履歴でトラックパッド強押し（Force Touch: event.stage == 2）中のみノッチ内で拡大プレビューを表示し、離脱・mouseUp・mouseExited で即時クローズします。
            2. 非 Force Touch 環境では行選択＋Space キー、または目のアイコンの長押し（タップで固定表示）でも同一プレビューを確認できます。
            3. カレンダーは固定カード内に 2 カラム構成（左：6×7 月グリッド、右：選択日予定リスト）で収まり、予定のある日に小さなドットを表示します。
            4. タブボタンのレイアウト幅を予約（固定アイコン枠＋非表示 Semibold テキスト）し、選択切替時の左右ブレを抑制しました。
            5. NSOpenPanel / NSSavePanel 表示中はオーバーレイを一時非表示にし、完了・キャンセル後に元のタブを復帰します。
            6. 実機未検証項目：Force Touch の押し心地・Space 長押し感触・ファイルダイアログ重なり動作・EventKit 月間取得。
            """
            coordinator.clipboard.insertManualEntry(
                ClipboardEntry(kind: .text, textContent: longText, createdAt: now.addingTimeInterval(-30), isPinned: false)
            )
        }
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

        coordinator.imageConverter.format = .jpeg
        coordinator.imageConverter.quality = 0.85
        coordinator.imageConverter.isResizeEnabled = true
        coordinator.imageConverter.maxDimensionText = "1600"
        if populateImages {
            coordinator.imageConverter.addFiles([sampleFiles.screenshotPNG, sampleFiles.mockupPNG])
        }

        if populatePDF {
            coordinator.pdfMerger.items = [
                PDFMergeInputItem(url: sampleFiles.proposalPDF, displayName: "表紙_企画書.pdf", pageCount: 1, isImage: false),
                PDFMergeInputItem(url: sampleFiles.proposalPDF, displayName: "仕様書_本文.pdf", pageCount: 2, isImage: false),
                PDFMergeInputItem(url: sampleFiles.screenshotPNG, displayName: "screenshot_UI.png", pageCount: 1, isImage: true)
            ]
        }

        return coordinator
    }

    private static func makeSlots(
        productivity: ProductivityCoordinator,
        liveSystem: LiveSystemCoordinator,
        shellState: PocketShellState,
        increaseContrast: Bool,
        snippetsInitiallyEditing: Bool,
        clipboardPreviewEntryID: UUID? = nil,
        cacheWatchInitialMode: CacheWatchModuleView.InitialPreviewMode = .overview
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
                            initialPreviewEntryID: clipboardPreviewEntryID,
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
                            initialDraftBody: snippetsInitiallyEditing ? "# {{date_jp}} 進捗\n- 完了: 純黒一体型シェル・厳密ホバー判定\n- 次回: 実機での Dynamic Island モーフィング確認\n- 備考: テキスト領域は固定高さ内でスクロールします。\n- 追加行 5" : "",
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
                case .cacheWatch:
                    return AnyView(
                        CacheWatchModuleView(
                            store: liveSystem.cacheWatch,
                            shellState: shellState,
                            increaseContrast: increaseContrast,
                            initialMode: cacheWatchInitialMode,
                            onOpenDetail: {},
                            onOpenFDA: {},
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

    static func renderImage<V: View>(
        _ view: V,
        size: CGSize,
        scale: CGFloat = 2.0
    ) throws -> NSImage {
        let rep = try renderBitmap(view, size: size, scale: scale)
        guard let cg = rep.cgImage else {
            throw NSError(domain: "MacNoPocketPreviewRenderer", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Failed to extract CGImage from rendered bitmap"
            ])
        }
        return NSImage(cgImage: cg, size: size)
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

// MARK: - Expanded Notched Display (Pure Black Merged with Hardware Notch)

private struct ExpandedNotchedPreview: View {
    let canvasSize: CGSize
    let geometry: NotchDisplayGeometry
    let state: PocketShellState
    let backdrop: NSImage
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
            Image(nsImage: backdrop)
                .resizable()
                .frame(width: canvasSize.width, height: canvasSize.height)

            ZStack(alignment: .top) {
                GlassSurfaceView(
                    silhouette: silhouette,
                    nativeCornerRadius: DesignTokens.expandedOuterRadius,
                    increaseContrast: increaseContrast
                )
                .frame(width: cardSize.width, height: cardSize.height)

                PocketExpandedShellView(
                    state: state,
                    reduceTransparency: true,
                    increaseContrast: increaseContrast,
                    reduceMotion: false,
                    slots: slots,
                    onSelectTab: { _ in },
                    onTogglePin: {},
                    onOpenSettings: {}
                )
                .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
            }
            .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
            .clipShape(silhouette)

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
    let notchedBackdrop: NSImage
    let floatingBackdrop: NSImage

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
        .background(Color(red: 0.08, green: 0.08, blue: 0.10))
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
            Text("ノッチあり（UI 要素ゼロ・ignoresMouseEvents = true／物理ノッチ矩形 ±1pt のみ進入判定）")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))

            ZStack(alignment: .top) {
                Image(nsImage: notchedBackdrop)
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
            Text("ノッチなし（外部画面・メニューバー内に極小 56×4 pt ハンドルのみ）")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))

            ZStack(alignment: .top) {
                Image(nsImage: floatingBackdrop)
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

// MARK: - Scene 03: Expanded Floating Pill (Non-Notched Pure Black)

private struct ExpandedFloatingPillPreview: View {
    let canvasSize: CGSize
    let geometry: NotchDisplayGeometry
    let state: PocketShellState
    let backdrop: NSImage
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
            Image(nsImage: backdrop)
                .resizable()
                .frame(width: canvasSize.width, height: canvasSize.height)

            ZStack(alignment: .top) {
                GlassSurfaceView(
                    silhouette: silhouette,
                    nativeCornerRadius: DesignTokens.expandedOuterRadius,
                    increaseContrast: false
                )
                .frame(width: cardSize.width, height: cardSize.height)

                PocketExpandedShellView(
                    state: state,
                    reduceTransparency: true,
                    increaseContrast: false,
                    reduceMotion: false,
                    slots: slots,
                    onSelectTab: { _ in },
                    onTogglePin: {},
                    onOpenSettings: {}
                )
                .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
            }
            .frame(width: cardSize.width, height: cardSize.height, alignment: .top)
            .clipShape(silhouette)
            .padding(.top, topOffset)

            previewBadge(badge)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 10)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .clipped()
    }
}

// MARK: - Simulated Hardware Notch & Desktop Backdrop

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
            .background(Color.black.opacity(0.75))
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
                    codeLine("struct OverlaySilhouetteShape: Shape {", color: .cyan.opacity(0.85))
                    codeLine("    var shoulderRadius: CGFloat", color: .white.opacity(0.80))
                    codeLine("    var bottomCornerRadius: CGFloat", color: .orange.opacity(0.85))
                    codeLine("    // Dynamic Island morphing", color: .green.opacity(0.82))
                    codeLine("    static let notchSurface = Color.black", color: .yellow.opacity(0.85))
                    codeLine("}", color: .cyan.opacity(0.85))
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
        .background(Capsule().fill(Color.black.opacity(0.68)))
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
