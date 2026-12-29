import AppKit
import CoreImage
import Foundation
import MacNoPocketCore
import MacNoPocketProductivity
import SwiftUI

/// Headless offscreen renderer for Stage 1 & Stage 2 UI layout review on macOS CI runners.
///
/// Renders the real `MacNoPocketCore` and `MacNoPocketProductivity` SwiftUI views.
/// Behind-window `NSGlassEffectView` WindowServer refraction cannot run headlessly,
/// so translucent scenes pre-blur the desktop backdrop bitmap with CoreImage
/// `CIGaussianBlur` and mask it to the exact silhouette, while scene 4 renders the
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

        // Pre-render backdrops (sharp + CoreImage Gaussian-blurred) so cacheDisplay captures true frost.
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

        // Scene 1: Expanded notched panel (.pocket 3-column overview)
        try renderPNG(
            ExpandedNotchedPreview(
                canvasSize: expandedCanvasSize,
                sharpBackdrop: notchedBackdropPair.sharp,
                blurredBackdrop: notchedBackdropPair.blurred,
                smokeIntensity: smokeIntensity,
                selectedTab: .pocket,
                isPinned: false,
                reduceTransparency: false,
                increaseContrast: false
            ),
            size: expandedCanvasSize,
            to: outputDir.appendingPathComponent("01_expanded_notched_pocket.png")
        )

        // Scene 2: Resting states comparison (notched bar vs non-notched floating pill)
        let comparisonSize = CGSize(width: 1240, height: 380)
        try renderPNG(
            RestingComparisonPreview(
                screenSize: restingScreenSize,
                notchedBackdrop: restingNotchedBackdropPair,
                floatingBackdrop: restingFloatingBackdropPair,
                smokeIntensity: smokeIntensity
            ),
            size: comparisonSize,
            to: outputDir.appendingPathComponent("02_resting_comparison.png")
        )

        // Scene 3: Expanded floating pill (non-notched display, 8pt below menu bar, .tools empty state, pinned)
        try renderPNG(
            ExpandedFloatingPillPreview(
                canvasSize: expandedCanvasSize,
                sharpBackdrop: floatingBackdropPair.sharp,
                blurredBackdrop: floatingBackdropPair.blurred,
                smokeIntensity: smokeIntensity,
                selectedTab: .tools,
                isPinned: true
            ),
            size: expandedCanvasSize,
            to: outputDir.appendingPathComponent("03_expanded_floating_pill_tools.png")
        )

        // Scene 4: Real GlassSurfaceView Reduce Transparency + Increase Contrast opaque fallback
        try renderPNG(
            ExpandedNotchedPreview(
                canvasSize: expandedCanvasSize,
                sharpBackdrop: notchedBackdropPair.sharp,
                blurredBackdrop: notchedBackdropPair.blurred,
                smokeIntensity: smokeIntensity,
                selectedTab: .pocket,
                isPinned: false,
                reduceTransparency: true,
                increaseContrast: true
            ),
            size: expandedCanvasSize,
            to: outputDir.appendingPathComponent("04_accessibility_reduce_transparency.png")
        )

        // Scene 0: Real 14-inch MacBook Pro full-screen scale (1512x982 pt) showing true footprint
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
        let fullState = PocketShellState(geometry: fullMacBookGeo)
        fullState.isExpanded = true
        fullState.selectedTab = .pocket
        let fullStorage = LocalStorageManager(
            baseDirectory: fixturesRoot.appendingPathComponent("storage-full", isDirectory: true)
        )
        let fullCoordinator = makeSampleCoordinator(
            shellState: fullState,
            storage: fullStorage,
            proposalPDF: proposalPDF,
            screenshotPNG: screenshotPNG,
            memoTXT: memoTXT,
            mockupPNG: mockupPNG
        )
        let fullSlots = makeStage2Slots(
            coordinator: fullCoordinator,
            shellState: fullState,
            increaseContrast: false
        )
        try renderPNG(
            ExpandedNotchedPreview(
                canvasSize: fullMacBookSize,
                sharpBackdrop: fullMacBookBackdrop.sharp,
                blurredBackdrop: fullMacBookBackdrop.blurred,
                smokeIntensity: smokeIntensity,
                selectedTab: .pocket,
                isPinned: false,
                reduceTransparency: false,
                increaseContrast: false,
                slots: fullSlots,
                customBadgeText: "14インチ MacBook Pro 実画面比率（1512×982 pt）上のコンパクト展開（本体 536×162 pt・ノッチ左右ウィング統合）"
            ),
            size: fullMacBookSize,
            scale: 1.0,
            to: outputDir.appendingPathComponent("00_macbook_full_screen_scale.png")
        )

        // Stage 2 Productivity scenes (05–10) using real SwiftUI module views with ephemeral local storage
        let notchedGeo = makeNotchedGeometry(canvasSize: expandedCanvasSize)
        let stage2Scenes: [(filename: String, tab: PocketTab, tool: ProductivityToolTab, badge: String)] = [
            (
                "05_stage2_pocket_shelf.png",
                .pocket,
                .clipboard,
                "コンパクト版: ポケット（本体 536×162 pt・ノッチ左右ウィング統合・一時置き場 3 件）"
            ),
            (
                "06_stage2_tools_clipboard.png",
                .tools,
                .clipboard,
                "コンパクト版: ツール → 履歴（動的リサイズ 548×218 pt・検索＆フィルタ）"
            ),
            (
                "07_stage2_tools_snippets.png",
                .tools,
                .snippets,
                "コンパクト版: ツール → 定型文（動的リサイズ 548×218 pt・短縮キーワード＆展開）"
            ),
            (
                "08_stage2_tools_ocr.png",
                .tools,
                .ocr,
                "コンパクト版: ツール → OCR（動的リサイズ 548×218 pt・シアン強調ボタン）"
            ),
            (
                "09_stage2_tools_image_converter.png",
                .tools,
                .imageConverter,
                "コンパクト版: ツール → 画像形式変換（ガラス調 1600 px 入力欄・シアン強調ボタン）"
            ),
            (
                "10_stage2_tools_pdf_merger.png",
                .tools,
                .pdfMerger,
                "コンパクト版: ツール → PDF 結合（3 ファイル・合計 4 ページ・シアン強調ボタン）"
            )
        ]

        for (idx, scene) in stage2Scenes.enumerated() {
            let sceneState = PocketShellState(geometry: notchedGeo)
            sceneState.isExpanded = true
            sceneState.selectedTab = scene.tab
            sceneState.isPinned = false

            let sceneStorage = LocalStorageManager(
                baseDirectory: fixturesRoot.appendingPathComponent("storage-\(idx)", isDirectory: true)
            )
            let coordinator = makeSampleCoordinator(
                shellState: sceneState,
                storage: sceneStorage,
                proposalPDF: proposalPDF,
                screenshotPNG: screenshotPNG,
                memoTXT: memoTXT,
                mockupPNG: mockupPNG
            )
            coordinator.activeToolTab = scene.tool

            let slots = makeStage2Slots(
                coordinator: coordinator,
                shellState: sceneState,
                increaseContrast: false
            )

            try renderPNG(
                ExpandedNotchedPreview(
                    canvasSize: expandedCanvasSize,
                    sharpBackdrop: notchedBackdropPair.sharp,
                    blurredBackdrop: notchedBackdropPair.blurred,
                    smokeIntensity: smokeIntensity,
                    selectedTab: scene.tab,
                    isPinned: false,
                    reduceTransparency: false,
                    increaseContrast: false,
                    slots: slots,
                    customBadgeText: scene.badge
                ),
                size: expandedCanvasSize,
                to: outputDir.appendingPathComponent(scene.filename)
            )
        }

        print("All 11 preview PNGs rendered successfully.")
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

    private static func makeSampleCoordinator(
        shellState: PocketShellState,
        storage: LocalStorageManager,
        proposalPDF: URL,
        screenshotPNG: URL,
        memoTXT: URL,
        mockupPNG: URL
    ) -> ProductivityCoordinator {
        let coordinator = ProductivityCoordinator(
            shellState: shellState,
            haptics: HapticsService(isEnabled: false),
            storage: storage
        )

        // Shelf (reference-only; add reverse order so proposalPDF appears first)
        coordinator.shelf.addFiles([memoTXT, screenshotPNG, proposalPDF])

        // Clipboard (keep isRecordingEnabled == false so headless CI never touches NSPasteboard.general)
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

        // Snippets
        coordinator.snippets.add(
            title: "挨拶メール",
            body: "お世話になっております。{{date_jp}} の進捗をご共有いたします。",
            shortcutKeyword: "hi",
            category: "仕事"
        )
        coordinator.snippets.add(
            title: "議事録テンプレ",
            body: "# {{date}} 定例ミーティング\n- 議題:\n- 決定事項:",
            shortcutKeyword: "mtg",
            category: "記録"
        )
        coordinator.snippets.add(
            title: "リリースビルド",
            body: "swift build -c release && ./scripts/build_app.sh",
            shortcutKeyword: "rel",
            category: "開発"
        )
        coordinator.snippets.add(
            title: "引用スタンプ",
            body: "[{{datetime}}] {{clipboard}}",
            shortcutKeyword: "clip",
            category: "記録"
        )

        // OCR
        coordinator.ocr.sourceDescription = "screenshot_UI.png"
        coordinator.ocr.extractedText = """
        Macのポケット — Stage 2 プレビュー
        Vision オンデバイス OCR（日本語 / English）
        外部送信ゼロで端末内のみでテキストを抽出します。
        """

        // Image Converter
        coordinator.imageConverter.addFiles([screenshotPNG, mockupPNG])
        coordinator.imageConverter.format = .jpeg
        coordinator.imageConverter.quality = 0.85
        coordinator.imageConverter.isResizeEnabled = true
        coordinator.imageConverter.maxDimensionText = "1600"

        // PDF Merger
        coordinator.pdfMerger.items = [
            PDFMergeInputItem(url: proposalPDF, displayName: "表紙_企画書.pdf", pageCount: 1, isImage: false),
            PDFMergeInputItem(url: proposalPDF, displayName: "仕様書_本文.pdf", pageCount: 2, isImage: false),
            PDFMergeInputItem(url: screenshotPNG, displayName: "screenshot_UI.png", pageCount: 1, isImage: true)
        ]

        return coordinator
    }

    private static func makeStage2Slots(
        coordinator: ProductivityCoordinator,
        shellState: PocketShellState,
        increaseContrast: Bool
    ) -> PocketModuleSlots {
        PocketModuleSlots(
            pocketShelfCard: {
                AnyView(
                    ShelfCardView(
                        store: coordinator.shelf,
                        shellState: shellState,
                        increaseContrast: increaseContrast,
                        onSendToOCR: { _ in },
                        onSendToImageConverter: { _ in },
                        onSendToPDFMerger: { _ in },
                        onDropFeedback: {}
                    )
                )
            },
            toolsTab: {
                AnyView(
                    ToolsTabView(
                        coordinator: coordinator,
                        shellState: shellState,
                        increaseContrast: increaseContrast
                    )
                )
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

// MARK: - Scene 1 & 4: Expanded Notched Display

private struct ExpandedNotchedPreview: View {
    let canvasSize: CGSize
    let sharpBackdrop: NSImage
    let blurredBackdrop: NSImage
    let smokeIntensity: Double
    let selectedTab: PocketTab
    let isPinned: Bool
    let reduceTransparency: Bool
    let increaseContrast: Bool
    var slots: PocketModuleSlots = PocketModuleSlots()
    var customBadgeText: String? = nil

    var body: some View {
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
        let geometry = NotchGeometryProvider.computeGeometry(from: snapshot)
        let panelSize = geometry.expandedPanelFrame(for: selectedTab).size
        let state = PocketShellState(geometry: geometry)
        state.isExpanded = true
        state.selectedTab = selectedTab
        state.isPinned = isPinned

        let silhouette = OverlaySilhouetteShape(
            isNotched: true,
            isExpanded: true,
            notchWidth: notchWidth,
            notchHeight: notchHeight,
            shoulderRadius: DesignTokens.expandedNotchShoulderRadius,
            bottomCornerRadius: DesignTokens.expandedOuterRadius
        )

        return ZStack(alignment: .top) {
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
                .frame(width: panelSize.width, height: panelSize.height)
            } else {
                SimulatedGlassPanelBackdrop(
                    canvasSize: canvasSize,
                    panelSize: panelSize,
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
                slots: slots,
                onSelectTab: { _ in },
                onTogglePin: {},
                onOpenSettings: {}
            )
            .frame(width: panelSize.width, height: panelSize.height)

            SimulatedHardwareNotchCutout(width: notchWidth, height: notchHeight)

            previewBadge(
                customBadgeText ?? (
                    reduceTransparency
                        ? "実装ビュー描画（Reduce Transparency + Increase Contrast 実コードパス）"
                        : "実装ビュー描画（スモーク 56% / 背景ボカシは CoreImage 近似・実屈折は実機確認）"
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 10)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .clipped()
    }
}

// MARK: - Scene 2: Resting States Comparison

private struct RestingComparisonPreview: View {
    let screenSize: CGSize
    let notchedBackdrop: (sharp: NSImage, blurred: NSImage)
    let floatingBackdrop: (sharp: NSImage, blurred: NSImage)
    let smokeIntensity: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Macのポケット — 閉状態（Resting States）実装ビュー比較")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
                Spacer()
                Text("SwiftUI 実装コンポーネント描画（@2x / 背景ボカシは CoreImage 近似）")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.65))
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
        let panelSize = geo.collapsedPanelFrame().size
        let silhouette = OverlaySilhouetteShape(
            isNotched: true,
            isExpanded: false,
            notchWidth: notchWidth,
            notchHeight: notchHeight,
            shoulderRadius: DesignTokens.collapsedNotchShoulderRadius,
            bottomCornerRadius: DesignTokens.collapsedNotchBottomRadius
        )

        return VStack(alignment: .leading, spacing: 8) {
            Text("ノッチあり（MacBook 内蔵ディスプレイ）")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))

            ZStack(alignment: .top) {
                Image(nsImage: notchedBackdrop.sharp)
                    .resizable()
                    .frame(width: screenSize.width, height: screenSize.height)

                SimulatedGlassPanelBackdrop(
                    canvasSize: screenSize,
                    panelSize: panelSize,
                    panelTopOffset: 0,
                    blurredBackdrop: notchedBackdrop.blurred,
                    silhouette: silhouette,
                    smokeIntensity: smokeIntensity,
                    increaseContrast: false
                )

                PocketCollapsedView(geometry: geo, onTap: {})
                    .frame(width: panelSize.width, height: panelSize.height)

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
        let panelSize = geo.collapsedPanelFrame().size
        let topOffset = menuBarHeight + DesignTokens.floatingPillTopOffset
        let silhouette = OverlaySilhouetteShape(
            isNotched: false,
            isExpanded: false,
            notchWidth: 0,
            notchHeight: 0,
            shoulderRadius: 0,
            bottomCornerRadius: DesignTokens.floatingPillCornerRadius
        )

        return VStack(alignment: .leading, spacing: 8) {
            Text("ノッチなし（外部ディスプレイ・メニューバー下 8pt 浮遊ピル）")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))

            ZStack(alignment: .top) {
                Image(nsImage: floatingBackdrop.sharp)
                    .resizable()
                    .frame(width: screenSize.width, height: screenSize.height)

                SimulatedGlassPanelBackdrop(
                    canvasSize: screenSize,
                    panelSize: panelSize,
                    panelTopOffset: topOffset,
                    blurredBackdrop: floatingBackdrop.blurred,
                    silhouette: silhouette,
                    smokeIntensity: smokeIntensity,
                    increaseContrast: false
                )

                PocketCollapsedView(geometry: geo, onTap: {})
                    .frame(width: panelSize.width, height: panelSize.height)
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

// MARK: - Scene 3: Expanded Floating Pill (.tools Empty + Pinned)

private struct ExpandedFloatingPillPreview: View {
    let canvasSize: CGSize
    let sharpBackdrop: NSImage
    let blurredBackdrop: NSImage
    let smokeIntensity: Double
    let selectedTab: PocketTab
    let isPinned: Bool

    var body: some View {
        let menuBarHeight: CGFloat = 24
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
        let geometry = NotchGeometryProvider.computeGeometry(from: snapshot)
        let panelSize = geometry.expandedPanelFrame(for: selectedTab).size
        let topOffset = menuBarHeight + DesignTokens.floatingPillTopOffset
        let state = PocketShellState(geometry: geometry)
        state.isExpanded = true
        state.selectedTab = selectedTab
        state.isPinned = isPinned

        let silhouette = OverlaySilhouetteShape(
            isNotched: false,
            isExpanded: true,
            notchWidth: 0,
            notchHeight: 0,
            shoulderRadius: 0,
            bottomCornerRadius: DesignTokens.expandedOuterRadius
        )

        return ZStack(alignment: .top) {
            Image(nsImage: sharpBackdrop)
                .resizable()
                .frame(width: canvasSize.width, height: canvasSize.height)

            SimulatedGlassPanelBackdrop(
                canvasSize: canvasSize,
                panelSize: panelSize,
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
                onSelectTab: { _ in },
                onTogglePin: {},
                onOpenSettings: {}
            )
            .frame(width: panelSize.width, height: panelSize.height)
            .padding(.top, topOffset)

            previewBadge("外部ディスプレイ浮遊展開・ツールタブ（Empty 状態）・ピン留め ON（背景ボカシは CoreImage 近似）")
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

            // Simulated macOS menu bar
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
            // Left: Dark code editor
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

            // Right: Bright white browser window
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
