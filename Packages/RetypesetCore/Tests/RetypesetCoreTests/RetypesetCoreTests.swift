// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import CoreGraphics
import CoreText
import Foundation
import PDFKit
import XCTest
@testable import RetypesetCore

final class RetypesetCoreTests: XCTestCase {
    private func makeDigitalPDF(pages: [String]) -> Data {
        let data = NSMutableData()
        var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let consumer = CGDataConsumer(data: data as CFMutableData)!
        let ctx = CGContext(consumer: consumer, mediaBox: &rect, nil)!
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        for text in pages {
            ctx.beginPDFPage(nil)
            let attr = NSAttributedString(string: text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
            let fs = CTFramesetterCreateWithAttributedString(attr)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 54, y: 54, width: 504, height: 684), transform: nil), nil)
            CTFrameDraw(frame, ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    private func makeRasterScannedPDF(text: String) -> Data {
        // Draw text into a raster bitmap (no embedded text layer!) then wrap that bitmap inside a PDF page
        let w = 1200, h = 1600
        let cs = CGColorSpaceCreateDeviceRGB()
        let bctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Simulate slightly yellowed archival paper
        bctx.setFillColor(CGColor(red: 0.96, green: 0.94, blue: 0.87, alpha: 1))
        bctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let font = CTFontCreateWithName("Georgia" as CFString, 38, nil)
        let attr = NSAttributedString(string: text, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 0.14, alpha: 1)
        ])
        let fs = CTFramesetterCreateWithAttributedString(attr)
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 110, y: 120, width: 980, height: 1360), transform: nil), nil)
        CTFrameDraw(frame, bctx)
        let scanImage = bctx.makeImage()!

        let data = NSMutableData()
        var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let consumer = CGDataConsumer(data: data as CFMutableData)!
        let pctx = CGContext(consumer: consumer, mediaBox: &rect, nil)!
        pctx.beginPDFPage(nil)
        pctx.draw(scanImage, in: rect)
        pctx.endPDFPage()
        pctx.closePDF()
        return data as Data
    }

    func testSemanticReflowStripsRepeatedHeadersRepairsHyphensAndMergesPages() {
        let pages: [[String]] = [
            ["Journal of Archival Science", "CHAPTER 1", "This is an inter-", "national study of typography.", "1"],
            ["Journal of Archival Science", "It continues on the second page and ends with a mid-sentence", "clause that flows", "2"],
            ["Journal of Archival Science", "smoothly across page boundaries cleanly.", "3"]
        ]
        let out = SemanticReflowEngine.reflow(pagesLines: pages)
        XCTAssertGreaterThanOrEqual(out.strippedHeaderFooterCount, 6)
        XCTAssertEqual(out.dehyphenationCount, 1)
        let joined = out.blocks.map(\.text).joined(separator: "\n")
        XCTAssertTrue(joined.contains("international study"))
        XCTAssertFalse(joined.contains("Journal of Archival Science"))
        XCTAssertTrue(joined.contains("flows smoothly across"))
    }

    func testDigitalPipelineTypesetsBookPDFAndValidEPUB3() throws {
        let src = makeDigitalPDF(pages: [
            "Running Header\nCHAPTER 1\nThe quick brown fox jumps over the lazy archi-\ntectural blueprint across pages.\n1",
            "Running Header\nSecond chapter observations confirm clean book reflow and crisp typography.\n2",
            "Running Header\nThird page conclusions verify running header removal.\n3"
        ])
        let spec = EditionSpec(preset: .remarkable, customTitle: "Archival Study", customAuthor: "A. Researcher")
        let doc = try RetypesetPipeline().process(pdfData: src, sourceFilename: "study.pdf", spec: spec)
        XCTAssertEqual(doc.sourcePageCount, 3)
        XCTAssertFalse(doc.blocks.isEmpty)

        let pdfOut = BookPDFTypesetter.renderPDFData(document: doc, spec: spec)
        let parsed = try XCTUnwrap(PDFDocument(data: pdfOut))
        XCTAssertGreaterThanOrEqual(parsed.pageCount, 2)
        let allText = (0..<parsed.pageCount).compactMap { parsed.page(at: $0)?.string }.joined(separator: "\n")
        XCTAssertTrue(allText.contains("Archival Study"))
        XCTAssertTrue(allText.contains("architectural blueprint"))

        let epub = EPUBBuilder.buildEPUBData(document: doc, spec: spec)
        // Verify PKZIP header & uncompressed mimetype entry
        XCTAssertEqual(epub.prefix(4), Data([0x50, 0x4b, 0x03, 0x04]))
        let epubASCII = String(data: epub, encoding: .isoLatin1) ?? ""
        XCTAssertTrue(epubASCII.contains("application/epub+zip"))
        XCTAssertTrue(epubASCII.contains("OEBPS/content.opf"))
        XCTAssertTrue(epubASCII.contains("architectural blueprint"))
    }

    func testAppleVisionOCRRestoresRealRasterizedYellowedScanPDF() throws {
        let scannedPDF = makeRasterScannedPDF(text: "CHAPTER 1\n\nRestoring archival scientific books with native Apple Vision produces crisp searchable typography without external bloat.")
        let spec = EditionSpec(preset: .tradeBook, customTitle: "Scanned Restoration Test")
        let doc = try RetypesetPipeline().process(pdfData: scannedPDF, sourceFilename: "scan.pdf", spec: spec)
        XCTAssertEqual(doc.ocrPageCount, 1)
        let full = doc.blocks.map(\.text).joined(separator: " ")
        XCTAssertTrue(full.localizedCaseInsensitiveContains("Restoring archival scientific books"), "Vision OCR output was: \(full)")
        XCTAssertGreaterThan(doc.averageOCRConfidence ?? 0, 0.5)
    }

    func testTwoColumnOrderingReadsLeftColumnCompletelyBeforeRightColumn() {
        let boxes: [OCRLineBox] = [
            OCRLineBox(text: "L1", confidence: 0.99, box: CGRect(x: 0.08, y: 0.80, width: 0.35, height: 0.03)),
            OCRLineBox(text: "R1", confidence: 0.99, box: CGRect(x: 0.55, y: 0.80, width: 0.35, height: 0.03)),
            OCRLineBox(text: "L2", confidence: 0.99, box: CGRect(x: 0.08, y: 0.72, width: 0.35, height: 0.03)),
            OCRLineBox(text: "R2", confidence: 0.99, box: CGRect(x: 0.55, y: 0.72, width: 0.35, height: 0.03)),
            OCRLineBox(text: "L3", confidence: 0.99, box: CGRect(x: 0.08, y: 0.64, width: 0.35, height: 0.03)),
            OCRLineBox(text: "R3", confidence: 0.99, box: CGRect(x: 0.55, y: 0.64, width: 0.35, height: 0.03)),
            OCRLineBox(text: "L4", confidence: 0.99, box: CGRect(x: 0.08, y: 0.56, width: 0.35, height: 0.03)),
            OCRLineBox(text: "R4", confidence: 0.99, box: CGRect(x: 0.55, y: 0.56, width: 0.35, height: 0.03))
        ]
        let (ordered, isTwoCol) = ScanRestorationEngine.orderLinesRespectingColumns(boxes, detectTwoColumns: true)
        XCTAssertTrue(isTwoCol)
        XCTAssertEqual(ordered.map(\.text), ["L1", "L2", "L3", "L4", "R1", "R2", "R3", "R4"])
    }

    func testAtomicWriteCreateOnlyNeverOverwritesExistingFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("retypeset-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let target = dir.appendingPathComponent("book.pdf")
        try RetypesetPipeline.writeCreateOnly(data: Data("original".utf8), to: target)
        XCTAssertThrowsError(try RetypesetPipeline.writeCreateOnly(data: Data("overwrite".utf8), to: target))
        XCTAssertEqual(String(data: try Data(contentsOf: target), encoding: .utf8), "original")
    }
}
