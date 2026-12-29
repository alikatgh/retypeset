// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import CoreGraphics
import CoreText
import Foundation

// MARK: - Pure CoreGraphics / CoreText Archival Book PDF Typesetter (Zero ReportLab / Zero AGPL)

public enum BookPDFTypesetter {
    /// Typesets a `RetypesetDocument` into a crisp, vector-text, searchable archival PDF matching `EditionSpec`.
    public static func renderPDFData(document: RetypesetDocument, spec: EditionSpec) -> Data {
        let data = NSMutableData()
        var mediaBox = spec.pageRect
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return Data()
        }

        let title = spec.customTitle.isEmpty ? document.title : spec.customTitle
        let author = spec.customAuthor.isEmpty ? document.author : spec.customAuthor

        // 1. Archival Title Page
        var pageNumber = 1
        ctx.beginPDFPage(nil)
        drawTitlePage(in: ctx, spec: spec, title: title, author: author, sourcePages: document.sourcePageCount)
        ctx.endPDFPage()
        pageNumber += 1

        // 2. Build full CoreText attributed flow across semantic blocks
        let fullText = buildAttributedManuscript(blocks: document.blocks, spec: spec)
        let framesetter = CTFramesetterCreateWithAttributedString(fullText)

        var currentIndex = 0
        let totalLength = fullText.length

        while currentIndex < totalLength {
            ctx.beginPDFPage(nil)
            // Subtle crisp archival background (white for maximum e-ink / print clarity)
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(mediaBox)

            let isRecto = (pageNumber % 2 == 1)
            let leftMargin = isRecto ? spec.marginInnerPt : spec.marginOuterPt
            let rightMargin = isRecto ? spec.marginOuterPt : spec.marginInnerPt
            let contentRect = CGRect(
                x: leftMargin,
                y: spec.marginBottomPt,
                width: max(80, spec.pageWidthPt - leftMargin - rightMargin),
                height: max(100, spec.pageHeightPt - spec.marginTopPt - spec.marginBottomPt)
            )

            // Running header
            if spec.showRunningTitle && !title.isEmpty {
                drawSmallLabel(
                    String(title.prefix(58)),
                    in: ctx,
                    rect: CGRect(x: leftMargin, y: spec.pageHeightPt - spec.marginTopPt + 16, width: contentRect.width, height: 14),
                    fontName: spec.typography.italicFontName,
                    fontSize: max(7.5, spec.bodyFontSizePt * 0.72),
                    alignment: isRecto ? .right : .left,
                    gray: 0.45
                )
            }

            // Body frame via CoreText
            let path = CGPath(rect: contentRect, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: currentIndex, length: 0), path, nil)
            CTFrameDraw(frame, ctx)

            // Running page folio
            if spec.showPageNumbers {
                drawSmallLabel(
                    "\(pageNumber)",
                    in: ctx,
                    rect: CGRect(x: leftMargin, y: max(14, spec.marginBottomPt - 26), width: contentRect.width, height: 14),
                    fontName: spec.typography.bodyFontName,
                    fontSize: max(8.0, spec.bodyFontSizePt * 0.78),
                    alignment: .center,
                    gray: 0.35
                )
            }

            ctx.endPDFPage()
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length == 0 { break }
            currentIndex += visible.length
            pageNumber += 1
        }

        ctx.closePDF()
        return data as Data
    }

    private static func drawTitlePage(
        in ctx: CGContext,
        spec: EditionSpec,
        title: String,
        author: String,
        sourcePages: Int
    ) {
        let w = spec.pageWidthPt
        let h = spec.pageHeightPt
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(spec.pageRect)

        // Minimalist book rule
        ctx.setStrokeColor(CGColor(red: 0.06, green: 0.46, blue: 0.43, alpha: 1))
        ctx.setLineWidth(1.5)
        ctx.move(to: CGPoint(x: spec.marginInnerPt, y: h * 0.68))
        ctx.addLine(to: CGPoint(x: spec.marginInnerPt + 54, y: h * 0.68))
        ctx.strokePath()

        let titleFont = CTFontCreateWithName(spec.typography.boldFontName as CFString, spec.bodyFontSizePt * 2.05, nil)
        let titlePara = makeParagraphStyle(alignment: .left, lineMultiple: 1.2, spaceAfter: 12)
        let titleAttr = NSAttributedString(
            string: title.isEmpty ? "Untitled Edition" : title,
            attributes: [
                kCTFontAttributeName as NSAttributedString.Key: titleFont,
                kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 0.08, alpha: 1),
                kCTParagraphStyleAttributeName as NSAttributedString.Key: titlePara
            ]
        )
        let titleRect = CGRect(x: spec.marginInnerPt, y: h * 0.34, width: w - spec.marginInnerPt - spec.marginOuterPt, height: h * 0.31)
        let titleFS = CTFramesetterCreateWithAttributedString(titleAttr)
        CTFrameDraw(CTFramesetterCreateFrame(titleFS, CFRange(location: 0, length: 0), CGPath(rect: titleRect, transform: nil), nil), ctx)

        if !author.isEmpty {
            drawSmallLabel(
                author,
                in: ctx,
                rect: CGRect(x: spec.marginInnerPt, y: h * 0.28, width: w - spec.marginInnerPt - spec.marginOuterPt, height: 24),
                fontName: spec.typography.italicFontName,
                fontSize: spec.bodyFontSizePt * 1.15,
                alignment: .left,
                gray: 0.28
            )
        }

        drawSmallLabel(
            "Retypeset Clean Edition · \(spec.preset.rawValue) · \(sourcePages) source pages",
            in: ctx,
            rect: CGRect(x: spec.marginInnerPt, y: spec.marginBottomPt, width: w - spec.marginInnerPt - spec.marginOuterPt, height: 16),
            fontName: spec.typography.bodyFontName,
            fontSize: max(7.5, spec.bodyFontSizePt * 0.72),
            alignment: .left,
            gray: 0.48
        )
    }

    private static func buildAttributedManuscript(blocks: [SemanticBlock], spec: EditionSpec) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let bodyFont = CTFontCreateWithName(spec.typography.bodyFontName as CFString, spec.bodyFontSizePt, nil)
        let h1Font = CTFontCreateWithName(spec.typography.boldFontName as CFString, spec.bodyFontSizePt * 1.48, nil)
        let h2Font = CTFontCreateWithName(spec.typography.boldFontName as CFString, spec.bodyFontSizePt * 1.2, nil)
        let quoteFont = CTFontCreateWithName(spec.typography.italicFontName as CFString, spec.bodyFontSizePt * 0.96, nil)
        let ink = CGColor(gray: 0.1, alpha: 1)
        let muted = CGColor(gray: 0.25, alpha: 1)

        for block in blocks {
            switch block.kind {
            case .title, .heading1:
                let para = makeParagraphStyle(alignment: .left, lineMultiple: 1.25, spaceBefore: 16, spaceAfter: 8)
                result.append(NSAttributedString(string: block.text + "\n", attributes: [
                    kCTFontAttributeName as NSAttributedString.Key: h1Font,
                    kCTForegroundColorAttributeName as NSAttributedString.Key: ink,
                    kCTParagraphStyleAttributeName as NSAttributedString.Key: para
                ]))
            case .heading2:
                let para = makeParagraphStyle(alignment: .left, lineMultiple: 1.28, spaceBefore: 12, spaceAfter: 6)
                result.append(NSAttributedString(string: block.text + "\n", attributes: [
                    kCTFontAttributeName as NSAttributedString.Key: h2Font,
                    kCTForegroundColorAttributeName as NSAttributedString.Key: ink,
                    kCTParagraphStyleAttributeName as NSAttributedString.Key: para
                ]))
            case .paragraph:
                let para = makeParagraphStyle(alignment: .justified, lineMultiple: spec.lineHeightMultiple, spaceBefore: 0, spaceAfter: spec.paragraphSpacingPt)
                result.append(NSAttributedString(string: block.text + "\n", attributes: [
                    kCTFontAttributeName as NSAttributedString.Key: bodyFont,
                    kCTForegroundColorAttributeName as NSAttributedString.Key: ink,
                    kCTParagraphStyleAttributeName as NSAttributedString.Key: para
                ]))
            case .blockquote:
                let para = makeParagraphStyle(alignment: .left, lineMultiple: spec.lineHeightMultiple, spaceBefore: 4, spaceAfter: spec.paragraphSpacingPt, headIndent: 18)
                result.append(NSAttributedString(string: block.text + "\n", attributes: [
                    kCTFontAttributeName as NSAttributedString.Key: quoteFont,
                    kCTForegroundColorAttributeName as NSAttributedString.Key: muted,
                    kCTParagraphStyleAttributeName as NSAttributedString.Key: para
                ]))
            case .listItem:
                let para = makeParagraphStyle(alignment: .left, lineMultiple: spec.lineHeightMultiple, spaceBefore: 1, spaceAfter: 4, headIndent: 14)
                result.append(NSAttributedString(string: "• " + block.text + "\n", attributes: [
                    kCTFontAttributeName as NSAttributedString.Key: bodyFont,
                    kCTForegroundColorAttributeName as NSAttributedString.Key: ink,
                    kCTParagraphStyleAttributeName as NSAttributedString.Key: para
                ]))
            case .pageBreak:
                result.append(NSAttributedString(string: "\n"))
            }
        }
        return result
    }

    private static func drawSmallLabel(
        _ text: String,
        in ctx: CGContext,
        rect: CGRect,
        fontName: String,
        fontSize: Double,
        alignment: CTTextAlignment,
        gray: CGFloat
    ) {
        let font = CTFontCreateWithName(fontName as CFString, fontSize, nil)
        let para = makeParagraphStyle(alignment: alignment, lineMultiple: 1.1, spaceAfter: 0)
        let attr = NSAttributedString(string: text, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: gray, alpha: 1),
            kCTParagraphStyleAttributeName as NSAttributedString.Key: para
        ])
        let fs = CTFramesetterCreateWithAttributedString(attr)
        CTFrameDraw(CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil), ctx)
    }

    private static func makeParagraphStyle(
        alignment: CTTextAlignment,
        lineMultiple: Double,
        spaceBefore: Double = 0,
        spaceAfter: Double = 0,
        headIndent: Double = 0
    ) -> CTParagraphStyle {
        var align = alignment
        var lineMult = CGFloat(lineMultiple)
        var before = CGFloat(spaceBefore)
        var after = CGFloat(spaceAfter)
        var indent = CGFloat(headIndent)
        var firstIndent = CGFloat(headIndent)
        return withUnsafePointer(to: &align) { pAlign in
            withUnsafePointer(to: &lineMult) { pLine in
                withUnsafePointer(to: &before) { pBefore in
                    withUnsafePointer(to: &after) { pAfter in
                        withUnsafePointer(to: &indent) { pIndent in
                            withUnsafePointer(to: &firstIndent) { pFirst in
                                let settings: [CTParagraphStyleSetting] = [
                                    CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pAlign),
                                    CTParagraphStyleSetting(spec: .lineHeightMultiple, valueSize: MemoryLayout<CGFloat>.size, value: pLine),
                                    CTParagraphStyleSetting(spec: .paragraphSpacingBefore, valueSize: MemoryLayout<CGFloat>.size, value: pBefore),
                                    CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: pAfter),
                                    CTParagraphStyleSetting(spec: .headIndent, valueSize: MemoryLayout<CGFloat>.size, value: pIndent),
                                    CTParagraphStyleSetting(spec: .firstLineHeadIndent, valueSize: MemoryLayout<CGFloat>.size, value: pFirst)
                                ]
                                return CTParagraphStyleCreate(settings, settings.count)
                            }
                        }
                    }
                }
            }
        }
    }
}
