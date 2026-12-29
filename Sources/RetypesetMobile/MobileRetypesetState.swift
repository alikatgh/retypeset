// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import CoreGraphics
import CoreText
import Foundation
import Observation
import PDFKit
import RetypesetCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Export Format & Native Document Wrappers

public enum MobileExportFormat: String, CaseIterable, Identifiable, Sendable {
    case pdf = "Clean Vector PDF"
    case epub = "EPUB 3.0 Edition"
    case markdown = "Clean Markdown"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .epub: return "epub"
        case .markdown: return "md"
        }
    }

    public var contentType: UTType {
        switch self {
        case .pdf: return .pdf
        case .epub: return .retypesetEPUB
        case .markdown: return .retypesetMarkdown
        }
    }

    public var systemImage: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .epub: return "book.closed"
        case .markdown: return "doc.plaintext"
        }
    }

    public var subtitle: String {
        switch self {
        case .pdf: return "Searchable archival PDF formatted for your chosen trim"
        case .epub: return "Reflowable e-book for Apple Books, Kindle, Kobo & Boox"
        case .markdown: return "Structured plain text with headings, quotes & lists"
        }
    }
}

public extension UTType {
    static var retypesetEPUB: UTType {
        UTType(filenameExtension: "epub") ?? UTType("org.idpf.epub-container") ?? .data
    }

    static var retypesetMarkdown: UTType {
        UTType(filenameExtension: "md") ?? .plainText
    }
}

/// `FileDocument` wrapper for native SwiftUI `.fileExporter` on iOS/iPadOS.
public struct RetypesetExportDocument: FileDocument {
    public static var readableContentTypes: [UTType] {
        [.pdf, .retypesetEPUB, .retypesetMarkdown, .plainText, .data]
    }

    public let data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Shared helper for writing a temporary share file atomically.
private func writeTemporaryShareFile(data: Data, filename: String) throws -> SentTransferredFile {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("RetypesetShare", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let safeName = filename.replacingOccurrences(of: "/", with: "-")
    let url = dir.appendingPathComponent(safeName)
    try data.write(to: url, options: .atomic)
    return SentTransferredFile(url)
}

/// Typed `Transferable` payloads so iOS Share Sheet routes `.pdf`, `.epub`, and `.md` to matching apps (Apple Books, Kindle, reMarkable, Files).
public struct ShareablePDFFile: Transferable, Sendable {
    public let data: Data
    public let filename: String

    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { item in
            try writeTemporaryShareFile(data: item.data, filename: item.filename)
        }
        .suggestedFileName { $0.filename }
    }
}

public struct ShareableEPUBFile: Transferable, Sendable {
    public let data: Data
    public let filename: String

    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .retypesetEPUB) { item in
            try writeTemporaryShareFile(data: item.data, filename: item.filename)
        }
        .suggestedFileName { $0.filename }
    }
}

public struct ShareableMarkdownFile: Transferable, Sendable {
    public let data: Data
    public let filename: String

    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .retypesetMarkdown) { item in
            try writeTemporaryShareFile(data: item.data, filename: item.filename)
        }
        .suggestedFileName { $0.filename }
    }
}

public enum PreviewMode: String, CaseIterable, Identifiable {
    case clean = "After"
    case original = "Before"
    case split = "Side by Side"

    public var id: String { rawValue }
}

// MARK: - Observable State Owner

@MainActor
@Observable
public final class MobileRetypesetState {
    public var spec: EditionSpec = EditionSpec(preset: .tradeBook, typography: .archivalSerif)
    public var sourcePDFData: Data? = nil
    public var sourceFilename: String = ""
    public var sourceDocument: PDFDocument? = nil

    public var resultDocument: RetypesetDocument? = nil
    public var outputPDFData: Data? = nil
    public var outputPDFDocument: PDFDocument? = nil

    public var isProcessing: Bool = false
    public var isReRendering: Bool = false
    public var progressText: String = ""
    public var progressFraction: Double = 0
    public var statusMessage: String = "Open any scanned, two-column, or cramped PDF to retypeset cleanly on-device."
    public var errorMessage: String? = nil

    public var previewMode: PreviewMode = .clean

    private let pipeline = RetypesetPipeline()
    private var activeTask: Task<Void, Never>?
    private var reRenderTask: Task<Void, Never>?
    private var activeRequestID: UUID = UUID()
    private var activeRenderID: UUID = UUID()

    public init() {}

    public var hasDocument: Bool {
        sourceDocument != nil
    }

    public var filenameStem: String {
        let stem = (sourceFilename as NSString).deletingPathExtension
        return stem.isEmpty ? "retypeset" : stem
    }

    public func updatePreset(_ newPreset: EditionPresetKind) {
        spec = EditionSpec(
            preset: newPreset,
            typography: spec.typography,
            stripRunningHeaders: spec.stripRunningHeaders,
            dehyphenateLineBreaks: spec.dehyphenateLineBreaks,
            detectTwoColumns: spec.detectTwoColumns,
            enhanceScanContrast: spec.enhanceScanContrast,
            showPageNumbers: spec.showPageNumbers,
            showRunningTitle: spec.showRunningTitle,
            ocrLanguages: spec.ocrLanguages,
            customTitle: spec.customTitle,
            customAuthor: spec.customAuthor
        )
        reRenderCurrentDocument()
    }

    public func openPDF(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            loadPDFData(data, filename: url.lastPathComponent)
        } catch {
            let msg = "Could not read '\(url.lastPathComponent)': \(error.localizedDescription)"
            statusMessage = msg
            errorMessage = msg
        }
    }

    public func loadPDFData(_ data: Data, filename: String) {
        guard let doc = PDFDocument(data: data), doc.pageCount > 0 else {
            let msg = "'\(filename)' is not a readable PDF."
            statusMessage = msg
            errorMessage = msg
            return
        }
        errorMessage = nil
        sourcePDFData = data
        sourceFilename = filename
        sourceDocument = doc
        spec.customTitle = ""
        spec.customAuthor = ""
        runRetypeset()
    }

    /// Generates a realistic yellowed, rasterized 2-page 1978 scan PDF on the fly so users and App Reviewers can test instantly.
    public func loadBuiltInSampleScan() {
        let w = 1200, h = 1600
        let cs = CGColorSpaceCreateDeviceRGB()
        let pagesText = [
            "ARCHIVAL MONOGRAPH SERIES · 1978\n\nCHAPTER 1\n\nThe Art of Readable Science\n\nFor decades, foundational monographs, legal opinions, and archival journals have been locked inside crooked, yellowed, low-contrast scans that strain the eye on modern screens and e-ink tablets.\n\nRetypeset restores scan contrast using CoreImage, runs on-device Apple Vision OCR with automatic two-column detection, repairs broken line-end hy-\nphenation, strips repeated running headers, and re-typesets clean vector PDFs and EPUB 3.0 editions.\n\n1",
            "ARCHIVAL MONOGRAPH SERIES · 1978\n\nEvery source document is opened strictly read-only. Nothing is uploaded to any cloud server by default, and exports preserve your original file untouched.\n\nSwitch presets between Trade Book (6×9 in), reMarkable / Boox 10.3\", Kindle 6\", A4 Archival, US Letter Legal, or Large Print to reflow the entire edition instantaneously.\n\n2"
        ]
        let out = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let pctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return }

        for txt in pagesText {
            guard let bctx = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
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
            let frame = CTFramesetterCreateFrame(
                fs,
                CFRange(location: 0, length: 0),
                CGPath(rect: CGRect(x: 115, y: 120, width: 970, height: 1360), transform: nil),
                nil
            )
            CTFrameDraw(frame, bctx)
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
        reRenderTask?.cancel()

        let requestID = UUID()
        activeRequestID = requestID
        isProcessing = true
        isReRendering = false
        errorMessage = nil
        progressText = "Starting restoration…"
        progressFraction = 0.05

        let currentSpec = spec
        let name = sourceFilename
        let pipe = pipeline

        activeTask = Task {
            do {
                let (doc, pdfBytes) = try await Task.detached(priority: .userInitiated) {
                    let result = try pipe.process(pdfData: data, sourceFilename: name, spec: currentSpec) { prog in
                        Task { @MainActor in
                            guard self.activeRequestID == requestID else { return }
                            self.progressText = "\(prog.phase) (\(prog.currentPage)/\(prog.totalPages))"
                            if prog.totalPages > 0 {
                                self.progressFraction = min(0.92, Double(prog.currentPage) / Double(prog.totalPages) * 0.9)
                            }
                        }
                    }
                    try Task.checkCancellation()
                    let rendered = BookPDFTypesetter.renderPDFData(document: result, spec: currentSpec)
                    return (result, rendered)
                }.value

                guard !Task.isCancelled, self.activeRequestID == requestID else { return }
                self.resultDocument = doc
                self.outputPDFData = pdfBytes
                self.outputPDFDocument = PDFDocument(data: pdfBytes)
                self.isProcessing = false
                self.progressText = ""
                self.progressFraction = 1.0
                let outPages = self.outputPDFDocument?.pageCount ?? 0
                self.statusMessage = String(
                    format: "Retypeset %d source pp. → %d clean pp. in %.2fs (%d Vision OCR pp., %d hyphens repaired).",
                    doc.sourcePageCount, outPages, doc.elapsedSeconds, doc.ocrPageCount, doc.dehyphenationCount
                )
            } catch is CancellationError {
                guard self.activeRequestID == requestID else { return }
                self.isProcessing = false
                self.progressText = ""
            } catch {
                guard self.activeRequestID == requestID else { return }
                self.isProcessing = false
                self.progressText = ""
                let msg = "Retypeset failed: \(error.localizedDescription)"
                self.statusMessage = msg
                self.errorMessage = msg
            }
        }
    }

    /// Instant re-typeset when the user switches preset, typeface, or metadata without re-running Vision OCR.
    public func reRenderCurrentDocument() {
        guard let doc = resultDocument else {
            if sourcePDFData != nil {
                runRetypeset()
            }
            return
        }
        reRenderTask?.cancel()
        let renderID = UUID()
        activeRenderID = renderID
        isReRendering = true
        let currentSpec = spec

        reRenderTask = Task {
            let pdfBytes = await Task.detached(priority: .userInitiated) {
                BookPDFTypesetter.renderPDFData(document: doc, spec: currentSpec)
            }.value

            guard !Task.isCancelled, self.activeRenderID == renderID else { return }
            self.outputPDFData = pdfBytes
            self.outputPDFDocument = PDFDocument(data: pdfBytes)
            self.isReRendering = false
            self.statusMessage = "Updated layout to \(currentSpec.preset.rawValue) (\(self.outputPDFDocument?.pageCount ?? 0) pages)."
        }
    }

    // MARK: - Export Payloads

    public func exportData(for format: MobileExportFormat) -> Data? {
        switch format {
        case .pdf:
            return outputPDFData
        case .epub:
            guard let doc = resultDocument else { return nil }
            return EPUBBuilder.buildEPUBData(document: doc, spec: spec)
        case .markdown:
            guard let doc = resultDocument else { return nil }
            return Data(doc.toMarkdown().utf8)
        }
    }

    public func defaultFilename(for format: MobileExportFormat) -> String {
        switch format {
        case .pdf: return "\(filenameStem)-clean.pdf"
        case .epub: return "\(filenameStem).epub"
        case .markdown: return "\(filenameStem).md"
        }
    }

    public func shareablePDF() -> ShareablePDFFile? {
        guard let data = exportData(for: .pdf) else { return nil }
        return ShareablePDFFile(data: data, filename: defaultFilename(for: .pdf))
    }

    public func shareableEPUB() -> ShareableEPUBFile? {
        guard let data = exportData(for: .epub) else { return nil }
        return ShareableEPUBFile(data: data, filename: defaultFilename(for: .epub))
    }

    public func shareableMarkdown() -> ShareableMarkdownFile? {
        guard let data = exportData(for: .markdown) else { return nil }
        return ShareableMarkdownFile(data: data, filename: defaultFilename(for: .markdown))
    }
}
