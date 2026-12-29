// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import AppKit
import CoreGraphics
import CoreText
import Foundation
import Observation
import PDFKit
import RetypesetCore
import SwiftUI

@MainActor
@Observable
public final class RetypesetState {
    public var spec: EditionSpec = EditionSpec(preset: .tradeBook, typography: .archivalSerif)
    public var sourcePDFData: Data? = nil
    public var sourceFilename: String = ""
    public var sourceDocument: PDFDocument? = nil

    public var resultDocument: RetypesetDocument? = nil
    public var outputPDFData: Data? = nil
    public var outputPDFDocument: PDFDocument? = nil

    public var isProcessing: Bool = false
    public var progressText: String = ""
    public var statusMessage: String = "Drop any scanned, two-column, or cramped PDF to retypeset cleanly."
    public var showBeforeAfterSplit: Bool = true

    private let pipeline = RetypesetPipeline()
    private var activeTask: Task<Void, Never>?

    public init() {}

    public func openPDF(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            loadPDFData(data, filename: url.lastPathComponent)
        } catch {
            statusMessage = "Could not read '\(url.lastPathComponent)': \(error.localizedDescription)"
        }
    }

    public func loadPDFData(_ data: Data, filename: String) {
        guard let doc = PDFDocument(data: data), doc.pageCount > 0 else {
            statusMessage = "'\(filename)' is not a readable PDF."
            return
        }
        sourcePDFData = data
        sourceFilename = filename
        sourceDocument = doc
        spec.customTitle = ""
        spec.customAuthor = ""
        runRetypeset()
    }

    /// Generates a realistic yellowed, rasterized 2-page scan PDF on the fly so users and App Reviewers can test instantly.
    public func loadBuiltInSampleScan() {
        let w = 1200, h = 1600
        let cs = CGColorSpaceCreateDeviceRGB()
        let pagesText = [
            "ARCHIVAL MONOGRAPH SERIES · 1978\n\nCHAPTER 1\n\nThe Art of Readable Science\n\nFor decades, foundational monographs, legal opinions, and archival journals have been locked inside crooked, yellowed, low-contrast scans that strain the eye on modern screens and e-ink tablets.\n\nRetypeset restores scan contrast using CoreImage, runs on-device Apple Vision OCR with automatic two-column detection, repairs broken line-end hy-\nphenation, strips repeated running headers, and re-typesets clean vector PDFs and EPUB 3.0 editions.\n\n1",
            "ARCHIVAL MONOGRAPH SERIES · 1978\n\nEvery source document is opened strictly read-only. Nothing is uploaded to any cloud server by default, and exports refuse to overwrite existing files.\n\nSwitch presets on the right between Trade Book (6×9 in), reMarkable / Boox 10.3\", Kindle 6\", A4 Archival, US Letter Legal, or Large Print to reflow the entire edition instantaneously.\n\n2"
        ]
        let out = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let pctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return }

        for txt in pagesText {
            guard let bctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            bctx.setFillColor(CGColor(red: 0.94, green: 0.91, blue: 0.82, alpha: 1))
            bctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // Simulate faint dark book-spine gutter shadow on the left edge
            bctx.setFillColor(CGColor(red: 0.72, green: 0.68, blue: 0.58, alpha: 0.45))
            bctx.fill(CGRect(x: 0, y: 0, width: 65, height: h))

            let font = CTFontCreateWithName("Courier" as CFString, 30, nil)
            let attr = NSAttributedString(string: txt, attributes: [
                kCTFontAttributeName as NSAttributedString.Key: font,
                kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 0.22, alpha: 1)
            ])
            let fs = CTFramesetterCreateWithAttributedString(attr)
            CTFrameDraw(CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 115, y: 120, width: 970, height: 1360), transform: nil), nil), bctx)
            if let img = bctx.makeImage() {
                pctx.beginPDFPage(nil)
                pctx.draw(img, in: mediaBox)
                pctx.endPDFPage()
            }
        }
        pctx.closePDF()
        loadPDFData(out as Data, filename: "1978-Archival-Scan-Sample.pdf")
    }

    public func runRetypeset() {
        guard let data = sourcePDFData else { return }
        activeTask?.cancel()
        isProcessing = true
        progressText = "Starting restoration…"
        let currentSpec = spec
        let name = sourceFilename
        let pipe = pipeline

        activeTask = Task {
            do {
                let (doc, pdfBytes) = try await Task.detached(priority: .userInitiated) {
                    let result = try pipe.process(pdfData: data, sourceFilename: name, spec: currentSpec) { prog in
                        Task { @MainActor in
                            self.progressText = "\(prog.phase) (\(prog.currentPage)/\(prog.totalPages))"
                        }
                    }
                    let rendered = BookPDFTypesetter.renderPDFData(document: result, spec: currentSpec)
                    return (result, rendered)
                }.value

                guard !Task.isCancelled else { return }
                self.resultDocument = doc
                self.outputPDFData = pdfBytes
                self.outputPDFDocument = PDFDocument(data: pdfBytes)
                self.isProcessing = false
                self.progressText = ""
                let outPages = self.outputPDFDocument?.pageCount ?? 0
                self.statusMessage = String(format: "Retypeset %d source pp. → %d clean pp. in %.2fs (%d Vision OCR pp., %d hyphens repaired).",
                                            doc.sourcePageCount, outPages, doc.elapsedSeconds, doc.ocrPageCount, doc.dehyphenationCount)
            } catch {
                self.isProcessing = false
                self.progressText = ""
                self.statusMessage = "Retypeset failed: \(error.localizedDescription)"
            }
        }
    }

    /// Instant re-typeset when user switches preset/typography without re-running OCR!
    public func reRenderCurrentDocument() {
        guard let doc = resultDocument else {
            runRetypeset()
            return
        }
        let pdfBytes = BookPDFTypesetter.renderPDFData(document: doc, spec: spec)
        outputPDFData = pdfBytes
        outputPDFDocument = PDFDocument(data: pdfBytes)
        statusMessage = "Updated layout to \(spec.preset.rawValue) (\(outputPDFDocument?.pageCount ?? 0) pages)."
    }

    public func exportCleanPDF() {
        guard let pdfData = outputPDFData else { return }
        let stem = (sourceFilename as NSString).deletingPathExtension
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(stem.isEmpty ? "retypeset" : stem)-clean.pdf"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try RetypesetPipeline.writeCreateOnly(data: pdfData, to: url)
                statusMessage = "Saved clean PDF to \(url.lastPathComponent)."
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }

    public func exportEPUB() {
        guard let doc = resultDocument else { return }
        let epubData = EPUBBuilder.buildEPUBData(document: doc, spec: spec)
        let stem = (sourceFilename as NSString).deletingPathExtension
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(stem.isEmpty ? "retypeset" : stem).epub"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try RetypesetPipeline.writeCreateOnly(data: epubData, to: url)
                statusMessage = "Saved EPUB 3.0 edition to \(url.lastPathComponent)."
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }

    public func exportMarkdown() {
        guard let doc = resultDocument else { return }
        let md = doc.toMarkdown()
        let stem = (sourceFilename as NSString).deletingPathExtension
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(stem.isEmpty ? "retypeset" : stem).md"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try RetypesetPipeline.writeCreateOnly(data: Data(md.utf8), to: url)
                statusMessage = "Saved clean Markdown to \(url.lastPathComponent)."
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}
