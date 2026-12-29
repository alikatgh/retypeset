// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import Foundation
import PDFKit

// MARK: - End-to-End Clean-Room Retypeset Pipeline (Strictly Read-Only Source, Atomic Create-Only Export)

public enum RetypesetError: Error, LocalizedError, Sendable {
    case unreadablePDF(String)
    case emptyDocument
    case destinationAlreadyExists(String)
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadablePDF(let name): return "Could not open PDF '\(name)'."
        case .emptyDocument: return "Document has zero pages."
        case .destinationAlreadyExists(let name): return "Refusing to overwrite existing file '\(name)'."
        case .ioFailed(let msg): return msg
        }
    }
}

public struct RetypesetProgress: Sendable {
    public let currentPage: Int
    public let totalPages: Int
    public let phase: String
}

public final class RetypesetPipeline: @unchecked Sendable {
    public init() {}

    /// Processes a PDF cleanly without ever mutating the original source bytes.
    public func process(
        pdfData: Data,
        sourceFilename: String,
        spec: EditionSpec,
        pageRange: ClosedRange<Int>? = nil,
        onProgress: (@Sendable (RetypesetProgress) -> Void)? = nil
    ) throws -> RetypesetDocument {
        let start = Date()
        guard let doc = PDFDocument(data: pdfData) else {
            throw RetypesetError.unreadablePDF(sourceFilename)
        }
        let total = doc.pageCount
        guard total > 0 else { throw RetypesetError.emptyDocument }

        let attrs = doc.documentAttributes ?? [:]
        let metaTitle = (attrs[PDFDocumentAttribute.titleAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let metaAuthor = (attrs[PDFDocumentAttribute.authorAttribute] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fallbackTitle = (sourceFilename as NSString).deletingPathExtension

        let low = max(0, (pageRange?.lowerBound ?? 1) - 1)
        let high = min(total - 1, (pageRange?.upperBound ?? total) - 1)

        var pagesLines: [[String]] = []
        var audits: [PageExtractionAudit] = []

        for idx in low...high {
            onProgress?(RetypesetProgress(currentPage: idx - low + 1, totalPages: high - low + 1, phase: "Analyzing page \(idx + 1) of \(total)"))
            guard let page = doc.page(at: idx) else {
                pagesLines.append([])
                audits.append(PageExtractionAudit(pageIndex: idx, sourceKind: .blank, characterCount: 0, averageOCRConfidence: nil, detectedTwoColumn: false, warning: "Unreadable page"))
                continue
            }

            let embedded = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let alphaCount = embedded.filter(\.isLetter).count

            if alphaCount >= 60 {
                // Digital text page: fast extraction; if 2-column requested and text looks scrambled or sparse, OCR fallback can assist
                let lines = embedded
                    .replacingOccurrences(of: "\r\n", with: "\n")
                    .replacingOccurrences(of: "\r", with: "\n")
                    .components(separatedBy: "\n")
                pagesLines.append(lines)
                audits.append(PageExtractionAudit(
                    pageIndex: idx,
                    sourceKind: .digitalText,
                    characterCount: embedded.count,
                    averageOCRConfidence: nil,
                    detectedTwoColumn: false,
                    warning: nil
                ))
            } else {
                // Scanned or thin-OCR page -> CoreImage restoration + Apple Vision Neural Engine OCR!
                onProgress?(RetypesetProgress(currentPage: idx - low + 1, totalPages: high - low + 1, phase: "Vision OCR restoring scan p. \(idx + 1)"))
                if let img = ScanRestorationEngine.renderPageImage(page: page, targetDPI: 220, enhanceContrast: spec.enhanceScanContrast),
                   let ocr = try? ScanRestorationEngine.recognizeText(in: img, languages: spec.ocrLanguages, detectTwoColumns: spec.detectTwoColumns) {
                    let lines = ocr.lines.map(\.text)
                    let chars = lines.reduce(0) { $0 + $1.count }
                    let kind: PageSourceKind = chars == 0 ? .blank : (alphaCount > 0 ? .hybrid : .scannedImage)
                    pagesLines.append(lines)
                    audits.append(PageExtractionAudit(
                        pageIndex: idx,
                        sourceKind: kind,
                        characterCount: chars,
                        averageOCRConfidence: ocr.averageConfidence,
                        detectedTwoColumn: ocr.detectedTwoColumn,
                        warning: chars == 0 ? "No readable text found on page \(idx + 1)" : nil
                    ))
                } else {
                    pagesLines.append([])
                    audits.append(PageExtractionAudit(
                        pageIndex: idx,
                        sourceKind: .blank,
                        characterCount: 0,
                        averageOCRConfidence: nil,
                        detectedTwoColumn: false,
                        warning: "Could not rasterize page \(idx + 1)"
                    ))
                }
            }
        }

        let reflowed = SemanticReflowEngine.reflow(
            pagesLines: pagesLines,
            stripRunningHeaders: spec.stripRunningHeaders,
            dehyphenate: spec.dehyphenateLineBreaks
        )

        return RetypesetDocument(
            title: spec.customTitle.isEmpty ? (metaTitle.isEmpty ? fallbackTitle : metaTitle) : spec.customTitle,
            author: spec.customAuthor.isEmpty ? metaAuthor : spec.customAuthor,
            sourceFilename: sourceFilename,
            sourcePageCount: total,
            blocks: reflowed.blocks,
            pageAudits: audits,
            strippedHeaderFooterCount: reflowed.strippedHeaderFooterCount,
            dehyphenationCount: reflowed.dehyphenationCount,
            elapsedSeconds: Date().timeIntervalSince(start)
        )
    }

    /// Strictly atomic create-only (`O_CREAT | O_EXCL`) write that refuses to overwrite any existing file.
    public static func writeCreateOnly(data: Data, to destinationURL: URL) throws {
        let fd = open(destinationURL.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        if fd < 0 {
            if errno == EEXIST {
                throw RetypesetError.destinationAlreadyExists(destinationURL.lastPathComponent)
            }
            throw RetypesetError.ioFailed(String(cString: strerror(errno)))
        }
        defer { close(fd) }
        try data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return }
            var remaining = data.count
            var offset = 0
            while remaining > 0 {
                let written = write(fd, base.advanced(by: offset), remaining)
                if written < 0 {
                    throw RetypesetError.ioFailed(String(cString: strerror(errno)))
                }
                remaining -= written
                offset += written
            }
        }
    }
}
