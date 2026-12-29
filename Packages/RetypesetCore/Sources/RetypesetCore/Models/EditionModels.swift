// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import CoreGraphics
import Foundation

// MARK: - Edition Presets (Print Book, E-Ink Tablets, Legal & Archival)

public enum EditionPresetKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case tradeBook = "Trade Book (6×9 in)"
    case remarkable = "reMarkable / Boox (10.3\")"
    case kindle = "Kindle / Pocket E-Ink (6\")"
    case a4Archival = "A4 Archival Edition"
    case usLetterLegal = "US Letter / Legal Brief"
    case largePrint = "Large Print (Accessible)"

    public var id: String { rawValue }
}

public enum TypographyStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case archivalSerif = "Archival Serif (Georgia / Baskerville)"
    case modernSans = "Clean Sans (Helvetica Neue)"
    case humanist = "Humanist Book (Palatino)"

    public var id: String { rawValue }

    public var bodyFontName: String {
        switch self {
        case .archivalSerif: return "Georgia"
        case .modernSans: return "HelveticaNeue"
        case .humanist: return "Palatino-Roman"
        }
    }

    public var boldFontName: String {
        switch self {
        case .archivalSerif: return "Georgia-Bold"
        case .modernSans: return "HelveticaNeue-Medium"
        case .humanist: return "Palatino-Bold"
        }
    }

    public var italicFontName: String {
        switch self {
        case .archivalSerif: return "Georgia-Italic"
        case .modernSans: return "HelveticaNeue-Italic"
        case .humanist: return "Palatino-Italic"
        }
    }
}

public struct EditionSpec: Codable, Hashable, Sendable {
    public var preset: EditionPresetKind
    public var typography: TypographyStyle
    public var pageWidthPt: Double
    public var pageHeightPt: Double
    public var marginTopPt: Double
    public var marginBottomPt: Double
    public var marginInnerPt: Double
    public var marginOuterPt: Double
    public var bodyFontSizePt: Double
    public var lineHeightMultiple: Double
    public var paragraphSpacingPt: Double
    public var stripRunningHeaders: Bool
    public var dehyphenateLineBreaks: Bool
    public var detectTwoColumns: Bool
    public var enhanceScanContrast: Bool
    public var showPageNumbers: Bool
    public var showRunningTitle: Bool
    public var ocrLanguages: [String]
    public var customTitle: String
    public var customAuthor: String

    public init(
        preset: EditionPresetKind = .tradeBook,
        typography: TypographyStyle = .archivalSerif,
        stripRunningHeaders: Bool = true,
        dehyphenateLineBreaks: Bool = true,
        detectTwoColumns: Bool = true,
        enhanceScanContrast: Bool = true,
        showPageNumbers: Bool = true,
        showRunningTitle: Bool = true,
        ocrLanguages: [String] = ["en-US", "ru-RU", "fr-FR", "de-DE", "es-ES"],
        customTitle: String = "",
        customAuthor: String = ""
    ) {
        self.preset = preset
        self.typography = typography
        self.stripRunningHeaders = stripRunningHeaders
        self.dehyphenateLineBreaks = dehyphenateLineBreaks
        self.detectTwoColumns = detectTwoColumns
        self.enhanceScanContrast = enhanceScanContrast
        self.showPageNumbers = showPageNumbers
        self.showRunningTitle = showRunningTitle
        self.ocrLanguages = ocrLanguages
        self.customTitle = customTitle
        self.customAuthor = customAuthor

        switch preset {
        case .tradeBook:
            // 6 × 9 inches (432 × 648 pt)
            self.pageWidthPt = 432
            self.pageHeightPt = 648
            self.marginTopPt = 58
            self.marginBottomPt = 60
            self.marginInnerPt = 56
            self.marginOuterPt = 48
            self.bodyFontSizePt = 10.75
            self.lineHeightMultiple = 1.42
            self.paragraphSpacingPt = 6.5
        case .remarkable:
            // 10.3" e-ink 4:3 aspect (446 × 595 pt) — razor-sharp full-bleed margins
            self.pageWidthPt = 446
            self.pageHeightPt = 595
            self.marginTopPt = 40
            self.marginBottomPt = 42
            self.marginInnerPt = 36
            self.marginOuterPt = 36
            self.bodyFontSizePt = 11.5
            self.lineHeightMultiple = 1.45
            self.paragraphSpacingPt = 7.5
        case .kindle:
            // 6" e-ink (260 × 356 pt) — compact pocket reader
            self.pageWidthPt = 260
            self.pageHeightPt = 356
            self.marginTopPt = 24
            self.marginBottomPt = 26
            self.marginInnerPt = 20
            self.marginOuterPt = 20
            self.bodyFontSizePt = 10.5
            self.lineHeightMultiple = 1.38
            self.paragraphSpacingPt = 5.5
        case .a4Archival:
            self.pageWidthPt = 595.28
            self.pageHeightPt = 841.89
            self.marginTopPt = 72
            self.marginBottomPt = 72
            self.marginInnerPt = 72
            self.marginOuterPt = 72
            self.bodyFontSizePt = 11.0
            self.lineHeightMultiple = 1.44
            self.paragraphSpacingPt = 7.0
        case .usLetterLegal:
            self.pageWidthPt = 612
            self.pageHeightPt = 792
            self.marginTopPt = 72
            self.marginBottomPt = 72
            self.marginInnerPt = 72
            self.marginOuterPt = 72
            self.bodyFontSizePt = 11.5
            self.lineHeightMultiple = 1.48
            self.paragraphSpacingPt = 8.0
        case .largePrint:
            self.pageWidthPt = 504
            self.pageHeightPt = 720
            self.marginTopPt = 54
            self.marginBottomPt = 54
            self.marginInnerPt = 48
            self.marginOuterPt = 48
            self.bodyFontSizePt = 15.0
            self.lineHeightMultiple = 1.55
            self.paragraphSpacingPt = 10.0
        }
    }

    public var pageRect: CGRect {
        CGRect(x: 0, y: 0, width: pageWidthPt, height: pageHeightPt)
    }
}

// MARK: - Structured Document Model

public enum PageSourceKind: String, Codable, Sendable {
    case digitalText = "Digital Text"
    case scannedImage = "Scanned Image (Vision OCR)"
    case hybrid = "Hybrid (Text + OCR Recovery)"
    case blank = "Blank"
}

public enum SemanticBlockKind: String, Codable, Sendable {
    case title
    case heading1
    case heading2
    case paragraph
    case blockquote
    case listItem
    case pageBreak
}

public struct SemanticBlock: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var kind: SemanticBlockKind
    public var text: String
    public var sourcePageIndex: Int

    public init(id: UUID = UUID(), kind: SemanticBlockKind, text: String, sourcePageIndex: Int) {
        self.id = id
        self.kind = kind
        self.text = text
        self.sourcePageIndex = sourcePageIndex
    }
}

public struct PageExtractionAudit: Codable, Identifiable, Hashable, Sendable {
    public var id: Int { pageIndex }
    public var pageIndex: Int
    public var sourceKind: PageSourceKind
    public var characterCount: Int
    public var averageOCRConfidence: Double?
    public var detectedTwoColumn: Bool
    public var warning: String?
}

public struct RetypesetDocument: Sendable {
    public var title: String
    public var author: String
    public var sourceFilename: String
    public var sourcePageCount: Int
    public var blocks: [SemanticBlock]
    public var pageAudits: [PageExtractionAudit]
    public var strippedHeaderFooterCount: Int
    public var dehyphenationCount: Int
    public var elapsedSeconds: Double

    public var totalCharacters: Int {
        blocks.reduce(0) { $0 + $1.text.count }
    }

    public var ocrPageCount: Int {
        pageAudits.filter { $0.sourceKind == .scannedImage || $0.sourceKind == .hybrid }.count
    }

    public var averageOCRConfidence: Double? {
        let vals = pageAudits.compactMap(\.averageOCRConfidence)
        guard !vals.isEmpty else { return nil }
        return vals.reduce(0, +) / Double(vals.count)
    }

    public func toMarkdown() -> String {
        var lines: [String] = []
        if !title.isEmpty { lines.append("# \(title)") }
        if !author.isEmpty { lines.append("*\(author)*") }
        lines.append("")
        for block in blocks {
            switch block.kind {
            case .title: lines.append("# \(block.text)\n")
            case .heading1: lines.append("## \(block.text)\n")
            case .heading2: lines.append("### \(block.text)\n")
            case .paragraph: lines.append("\(block.text)\n")
            case .blockquote: lines.append("> \(block.text)\n")
            case .listItem: lines.append("- \(block.text)")
            case .pageBreak: lines.append("\n---\n")
            }
        }
        return lines.joined(separator: "\n")
    }
}
