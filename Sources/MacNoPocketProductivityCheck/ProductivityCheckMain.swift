import AppKit
import CoreGraphics
import CoreML
import Foundation
import ImageIO
import MacNoPocketCore
import MacNoPocketProductivity
import Metal
import PDFKit
import UniformTypeIdentifiers
import Vision

private struct PreparedFixtures: Sendable {
    let failures: [String]
    let textPNGURL: URL
    let originalPNGData: Data
    let pdf1URL: URL
    let pdf2URL: URL
    let origPDF1Bytes: Data
    let origPDF2Bytes: Data
    let mergedURL: URL
}

@main
enum ProductivityCheckMain {
    nonisolated private static func log(_ message: String) {
        print(message)
        fflush(stdout)
    }

    static func main() async {
        let exitCode = await runChecks()
        exit(exitCode)
    }

    private static func runChecks() async -> Int32 {
        log("=== MacNoPocketProductivityCheck ===")

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacNoPocketProductivityCheck-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let storageDir = tempRoot.appendingPathComponent("app_support", isDirectory: true)
        let fixturesDir = tempRoot.appendingPathComponent("fixtures", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: fixturesDir, withIntermediateDirectories: true)
        } catch {
            log("FAIL: Could not create temp fixtures dir: \(error)")
            return 1
        }

        // Steps 1-5: Run all @MainActor store & AppKit fixture setup inside MainActor.run
        let prepared = await MainActor.run {
            var localFailures: [String] = []

            func expectLocal(_ condition: @autoclosure () -> Bool, _ message: String) {
                if !condition() {
                    localFailures.append(message)
                    log("FAIL: \(message)")
                } else {
                    log("PASS: \(message)")
                }
            }

            // 1. LocalStorageManager 0700 directory permission check
            log("STEP 1: LocalStorageManager")
            let storage = LocalStorageManager(baseDirectory: storageDir)
            do {
                try storage.ensureDirectory(at: storageDir)
                let attrs = try FileManager.default.attributesOfItem(atPath: storageDir.path)
                let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
                expectLocal(perms == 0o700, "LocalStorageManager creates directory with 0700 permissions (got \(String(perms, radix: 8)))")
            } catch {
                expectLocal(false, "LocalStorageManager ensureDirectory threw: \(error)")
            }

            // 2. ShelfStore non-destructive reference guarantee
            log("STEP 2: ShelfStore")
            let sampleA = fixturesDir.appendingPathComponent("sample_a.txt")
            let sampleB = fixturesDir.appendingPathComponent("sample_b.txt")
            try? Data("alpha".utf8).write(to: sampleA)
            try? Data("beta".utf8).write(to: sampleB)

            let shelf = ShelfStore(storage: storage)
            let added = shelf.addFiles([sampleA, sampleB, sampleA]) // duplicate ignored
            expectLocal(added == 2, "ShelfStore added 2 unique files and skipped duplicate (got \(added))")
            expectLocal(shelf.items.count == 2, "ShelfStore holds 2 items")
            if let firstID = shelf.items.first?.id {
                shelf.remove(id: firstID)
            }
            shelf.clearAll()
            expectLocal(shelf.items.isEmpty, "ShelfStore clearAll empties list")
            expectLocal(
                FileManager.default.fileExists(atPath: sampleA.path) &&
                    FileManager.default.fileExists(atPath: sampleB.path),
                "ShelfStore remove/clearAll NEVER deletes original files on disk"
            )

            // 2b. ShelfStore viewMode default & UserDefaults persistence
            let shelfPrefSuite = "MacNoPocketProductivityCheck.Shelf.\(UUID().uuidString)"
            let shelfDefaults = UserDefaults(suiteName: shelfPrefSuite) ?? .standard
            let shelfDefaultMode = ShelfStore(storage: storage, defaults: shelfDefaults)
            expectLocal(shelfDefaultMode.viewMode == .list, "ShelfStore viewMode defaults to .list")
            shelfDefaultMode.viewMode = .grid
            let shelfReloaded = ShelfStore(storage: storage, defaults: shelfDefaults)
            expectLocal(shelfReloaded.viewMode == .grid, "ShelfStore viewMode persists .grid across reload")
            shelfDefaults.removePersistentDomain(forName: shelfPrefSuite)

            // 3. ClipboardStore opt-in default, privacy filters, and pruning
            log("STEP 3: ClipboardStore")
            let clipboard = ClipboardStore(storage: storage)
            expectLocal(!clipboard.settings.isRecordingEnabled, "ClipboardStore defaults to opt-in OFF on launch")
            expectLocal(
                ClipboardStore.shouldIgnoreCapture(
                    bundleID: "com.1password.1password",
                    pasteboardTypes: ["public.utf8-plain-text"],
                    excludedBundleIDs: ClipboardSettings.defaultExcludedBundleIDs
                ),
                "ClipboardStore ignores excluded password manager bundle ID"
            )
            expectLocal(
                ClipboardStore.shouldIgnoreCapture(
                    bundleID: "com.apple.Terminal",
                    pasteboardTypes: ["org.nspasteboard.ConcealedType"],
                    excludedBundleIDs: ClipboardSettings.defaultExcludedBundleIDs
                ),
                "ClipboardStore ignores concealed pasteboard type"
            )
            expectLocal(
                !ClipboardStore.shouldIgnoreCapture(
                    bundleID: "com.apple.TextEdit",
                    pasteboardTypes: ["public.utf8-plain-text"],
                    excludedBundleIDs: ClipboardSettings.defaultExcludedBundleIDs
                ),
                "ClipboardStore permits normal app text capture"
            )

            let now = Date()
            let oldDate = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
            let sampleEntries = [
                ClipboardEntry(kind: .text, textContent: "pinned-old", createdAt: oldDate, isPinned: true),
                ClipboardEntry(kind: .text, textContent: "expired-unpinned", createdAt: oldDate, isPinned: false),
                ClipboardEntry(kind: .text, textContent: "recent-1", createdAt: now.addingTimeInterval(-10), isPinned: false),
                ClipboardEntry(kind: .text, textContent: "recent-2", createdAt: now.addingTimeInterval(-2), isPinned: false),
                ClipboardEntry(kind: .text, textContent: "recent-3", createdAt: now.addingTimeInterval(-1), isPinned: false)
            ]
            let pruned = ClipboardStore.pruneEntries(sampleEntries, maxCount: 2, retentionDays: 14, referenceDate: now)
            expectLocal(pruned.contains(where: { $0.textContent == "pinned-old" }), "ClipboardStore prune preserves pinned old entry")
            expectLocal(!pruned.contains(where: { $0.textContent == "expired-unpinned" }), "ClipboardStore prune removes expired unpinned entry")
            expectLocal(pruned.count == 3, "ClipboardStore prune keeps 1 pinned + 2 newest unpinned (got \(pruned.count))")

            // 4. SnippetStore CRUD, reorder, persistence reload, and placeholder expansion
            log("STEP 4: SnippetStore")
            let snippets = SnippetStore(storage: storage)
            let s1 = snippets.add(title: "挨拶", body: "お世話になっております。", shortcutKeyword: "hi", category: "仕事")
            let s2 = snippets.add(title: "日付", body: "{{date}} / {{date_jp}} / {{time}} / {{clipboard}}", shortcutKeyword: "dt", category: "記録")
            snippets.moveUp(id: s2.id)
            expectLocal(snippets.items.first?.id == s2.id, "SnippetStore moveUp reorders items")

            let reloadedSnippets = SnippetStore(storage: storage)
            expectLocal(reloadedSnippets.items.count == 2 && reloadedSnippets.items[0].id == s2.id, "SnippetStore persists order and items to JSON")
            expectLocal(reloadedSnippets.filteredSnippets(query: "hi", category: nil).first?.id == s1.id, "SnippetStore searches by shortcut keyword")

            var comps = DateComponents()
            comps.year = 2026
            comps.month = 12
            comps.day = 28
            comps.hour = 9
            comps.minute = 41
            let utc = TimeZone(secondsFromGMT: 0) ?? .current
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = utc
            let fixedDate = cal.date(from: comps) ?? now
            let expanded = SnippetPlaceholderExpander.expand(
                "{{date}} {{date_jp}} {{time}} {{datetime}} [{{clipboard}}]",
                now: fixedDate,
                clipboardText: "CLIP",
                timeZone: utc
            )
            expectLocal(
                expanded == "2026-12-28 2026年12月28日 09:41 2026-12-28 09:41 [CLIP]",
                "SnippetPlaceholderExpander expands all placeholders accurately (got: \(expanded))"
            )

            // 5. Render synthetic high-contrast PNG & single-page PDF fixtures
            log("STEP 5: Render synthetic PNG & PDF fixtures")
            let textPNGURL = fixturesDir.appendingPathComponent("ocr_sample.png")
            let sourcePNGCreated = writeTextSamplePNG(text: "Hello MacNoPocket 2026", to: textPNGURL, size: CGSize(width: 680, height: 180))
            expectLocal(sourcePNGCreated, "Created synthetic 680x180 PNG fixture for OCR and conversion tests")
            let originalPNGData = (try? Data(contentsOf: textPNGURL)) ?? Data()

            let pdf1URL = fixturesDir.appendingPathComponent("part1.pdf")
            let pdf2URL = fixturesDir.appendingPathComponent("part2.pdf")
            let mergedURL = fixturesDir.appendingPathComponent("merged_output.pdf")
            expectLocal(writeSinglePagePDF(label: "Page 1", to: pdf1URL), "Created synthetic PDF fixture 1")
            expectLocal(writeSinglePagePDF(label: "Page 2", to: pdf2URL), "Created synthetic PDF fixture 2")
            let origPDF1Bytes = (try? Data(contentsOf: pdf1URL)) ?? Data()
            let origPDF2Bytes = (try? Data(contentsOf: pdf2URL)) ?? Data()

            // 5b. ClipboardStore ImageIO thumbnail & header-only pixel dimensions check
            try? storage.ensureDirectory(at: storage.clipboardImagesDirectory)
            let clipImgName = "check_clip_sample.png"
            let clipImgDest = storage.clipboardImagesDirectory.appendingPathComponent(clipImgName)
            try? FileManager.default.copyItem(at: textPNGURL, to: clipImgDest)
            let clipImgEntry = ClipboardEntry(kind: .image, imageFilename: clipImgName, createdAt: now)
            clipboard.insertManualEntry(clipImgEntry)
            let thumbLoaded = clipboard.thumbnail(for: clipImgEntry)
            let dimsText = clipboard.imageDimensionsText(for: clipImgEntry)
            expectLocal(thumbLoaded != nil, "ClipboardStore loads real ImageIO thumbnail for image entry")
            expectLocal(dimsText == "680×180", "ClipboardStore reads pixel dimensions header without full decode (got \(dimsText ?? "nil"))")

            return PreparedFixtures(
                failures: localFailures,
                textPNGURL: textPNGURL,
                originalPNGData: originalPNGData,
                pdf1URL: pdf1URL,
                pdf2URL: pdf2URL,
                origPDF1Bytes: origPDF1Bytes,
                origPDF2Bytes: origPDF2Bytes,
                mergedURL: mergedURL
            )
        }

        var failures = prepared.failures

        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() {
                failures.append(message)
                log("FAIL: \(message)")
            } else {
                log("PASS: \(message)")
            }
        }

        // 6. ImageConverterService (JPEG, TIFF, optional HEIC, resize, non-overwrite _2 suffix)
        log("STEP 6: ImageConverterService")
        do {
            let jpegResults = try await ImageConverterService.convert(
                files: [prepared.textPNGURL],
                options: ImageConversionOptions(format: .jpeg, quality: 0.85, maxDimensionPixels: 160)
            )
            expect(jpegResults.count == 1, "ImageConverterService produced 1 JPEG")
            if let r = jpegResults.first {
                expect(max(r.outputWidth, r.outputHeight) <= 160, "ImageConverterService resized longest edge <= 160px (got \(r.outputWidth)x\(r.outputHeight))")
                expect(r.outputURL.pathExtension.lowercased() == "jpg", "JPEG extension is .jpg")
                expect(r.outputURL.lastPathComponent == "ocr_sample_converted.jpg", "First JPEG output name avoids overwriting source")
            }

            let secondJPEG = try await ImageConverterService.convert(
                files: [prepared.textPNGURL],
                options: ImageConversionOptions(format: .jpeg, quality: 0.85)
            )
            expect(
                secondJPEG.first?.outputURL.lastPathComponent == "ocr_sample_converted_2.jpg",
                "Second conversion appends _2 suffix instead of overwriting (got \(secondJPEG.first?.outputURL.lastPathComponent ?? "nil"))"
            )

            let tiffResults = try await ImageConverterService.convert(
                files: [prepared.textPNGURL],
                options: ImageConversionOptions(format: .tiff)
            )
            expect(tiffResults.count == 1 && (tiffResults.first?.outputSizeBytes ?? 0) > 0, "ImageConverterService produced TIFF")

            if ImageExportFormat.heic.isSupportedBySystemImageIO {
                let heicResults = try await ImageConverterService.convert(
                    files: [prepared.textPNGURL],
                    options: ImageConversionOptions(format: .heic, quality: 0.8)
                )
                expect(heicResults.count == 1 && (heicResults.first?.outputSizeBytes ?? 0) > 0, "ImageConverterService produced HEIC")
            } else {
                log("INFO: HEIC encoding unavailable on this runner; skipped HEIC write assertion.")
            }

            log("INFO: WebP ImageIO write supported = \(ImageExportFormat.webp.isSupportedBySystemImageIO)")
            let afterPNGData = (try? Data(contentsOf: prepared.textPNGURL)) ?? Data()
            expect(afterPNGData == prepared.originalPNGData, "ImageConverterService left source PNG bytes completely untouched")
        } catch {
            expect(false, "ImageConverterService failed: \(error)")
        }

        // 7. PDFMergerService (2 single-page PDFs + 1 PNG -> 3-page PDF, originals untouched)
        log("STEP 7: PDFMergerService")
        let inspected1 = PDFMergerService.inspect(url: prepared.pdf1URL)
        let inspected2 = PDFMergerService.inspect(url: prepared.pdf2URL)
        let inspectedImg = PDFMergerService.inspect(url: prepared.textPNGURL)
        expect(inspected1?.pageCount == 1 && inspected2?.pageCount == 1 && inspectedImg?.pageCount == 1, "PDFMergerService inspects PDFs and image page counts accurately")

        if let i1 = inspected1, let i2 = inspected2, let iImg = inspectedImg {
            do {
                let mergeResult = try await PDFMergerService.merge(items: [i1, i2, iImg], outputURL: prepared.mergedURL)
                expect(mergeResult.totalPageCount == 3, "PDFMergerService merged 3 pages (got \(mergeResult.totalPageCount))")
                let reloaded = PDFDocument(url: prepared.mergedURL)
                expect(reloaded?.pageCount == 3, "Reloaded merged PDF contains exactly 3 pages")
                expect(
                    ((try? Data(contentsOf: prepared.pdf1URL)) == prepared.origPDF1Bytes) &&
                        ((try? Data(contentsOf: prepared.pdf2URL)) == prepared.origPDF2Bytes),
                    "PDFMergerService left source PDFs completely untouched"
                )
            } catch {
                expect(false, "PDFMergerService merge failed: \(error)")
            }
        }

        // 8. Real Vision on-device OCR check (runs after ImageIO/PDFKit Task.detached checks)
        log("STEP 8: Vision OCR")
        log("INFO: MTLCreateSystemDefaultDevice = \(MTLCreateSystemDefaultDevice()?.name ?? "nil")")
        log("INFO: MLComputeDevice.allComputeDevices = \(MLComputeDevice.allComputeDevices.map { String(describing: $0) })")
        do {
            let recognized = try await OCRService.recognizeText(fromImageURL: prepared.textPNGURL)
            let lowered = recognized.lowercased()
            log("INFO: Vision OCR output = \"\(recognized)\"")
            expect(
                lowered.contains("macnopocket") || lowered.contains("2026") || lowered.contains("hello"),
                "Vision OCR recognized expected text from synthetic PNG"
            )
        } catch {
            expect(false, "Vision OCR failed: \(error)")
        }

        if failures.isEmpty {
            log("All MacNoPocketProductivityCheck assertions passed.")
            return 0
        } else {
            log("MacNoPocketProductivityCheck failed with \(failures.count) error(s).")
            return 1
        }
    }

    @MainActor
    private static func writeTextSamplePNG(text: String, to url: URL, size: CGSize) -> Bool {
        let width = Int(size.width)
        let height = Int(size.height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return false
        }

        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))

        let graphicsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 42),
            .foregroundColor: NSColor.black
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let textSize = attributed.size()
        let drawPoint = CGPoint(
            x: (size.width - textSize.width) / 2,
            y: (size.height - textSize.height) / 2
        )
        attributed.draw(at: drawPoint)
        NSGraphicsContext.restoreGraphicsState()

        guard let cgImage = ctx.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        return CGImageDestinationFinalize(destination)
    }

    @MainActor
    private static func writeSinglePagePDF(label: String, to url: URL) -> Bool {
        var mediaBox = CGRect(x: 0, y: 0, width: 320, height: 240)
        guard let pdfContext = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
            return false
        }
        pdfContext.beginPDFPage(nil)
        pdfContext.setFillColor(NSColor.white.cgColor)
        pdfContext.fill(mediaBox)

        let nsCtx = NSGraphicsContext(cgContext: pdfContext, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 24, weight: .semibold),
            .foregroundColor: NSColor.black
        ]
        NSAttributedString(string: label, attributes: attrs).draw(at: CGPoint(x: 40, y: 110))
        NSGraphicsContext.restoreGraphicsState()

        pdfContext.endPDFPage()
        pdfContext.closePDF()
        return FileManager.default.fileExists(atPath: url.path)
    }
}
