// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import CoreGraphics
import CoreImage
import Foundation
import PDFKit
import Vision

// MARK: - Native CoreImage Scan Restoration & Apple Vision Column-Aware OCR (Zero Python / Zero AGPL)

public struct OCRLineBox: Sendable {
    public let text: String
    public let confidence: Double
    /// Normalized Vision bounding box (origin bottom-left, 0...1).
    public let box: CGRect
}

public struct PageVisionResult: Sendable {
    public let lines: [OCRLineBox]
    public let detectedTwoColumn: Bool
    public let averageConfidence: Double?
}

public enum ScanRestorationEngine {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Renders a PDFPage at controlled DPI (bounded to <= 8M pixels for memory safety) and optionally
    /// removes yellowed backgrounds, dark spine shadows, and low-contrast haze via CoreImage.
    public static func renderPageImage(
        page: PDFPage,
        targetDPI: CGFloat = 220,
        enhanceContrast: Bool = true
    ) -> CGImage? {
        let mediaBox = page.bounds(for: .mediaBox)
        guard mediaBox.width > 1, mediaBox.height > 1 else { return nil }

        let baseScale = targetDPI / 72.0
        let rawPixels = (mediaBox.width * baseScale) * (mediaBox.height * baseScale)
        let maxPixels: CGFloat = 8_000_000
        let scale = rawPixels > maxPixels ? baseScale * sqrt(maxPixels / rawPixels) : baseScale

        let width = max(1, Int((mediaBox.width * scale).rounded()))
        let height = max(1, Int((mediaBox.height * scale).rounded()))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -mediaBox.origin.x, y: -mediaBox.origin.y)
        page.draw(with: .mediaBox, to: ctx)
        ctx.restoreGState()

        guard let rawImage = ctx.makeImage() else { return nil }
        guard enhanceContrast else { return rawImage }
        return enhanceScannedImage(rawImage) ?? rawImage
    }

    /// CoreImage restoration: desaturates yellowed paper, boosts local tonal contrast, and sharpens letterforms.
    public static func enhanceScannedImage(_ cgImage: CGImage) -> CGImage? {
        var ci = CIImage(cgImage: cgImage)

        // 1. Grayscale + contrast normalization
        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(ci, forKey: kCIInputImageKey)
            controls.setValue(0.0, forKey: kCIInputSaturationKey)
            controls.setValue(1.32, forKey: kCIInputContrastKey)
            controls.setValue(0.06, forKey: kCIInputBrightnessKey)
            if let out = controls.outputImage { ci = out }
        }

        // 2. Crisp letter edges via luminance sharpening
        if let sharp = CIFilter(name: "CISharpenLuminance") {
            sharp.setValue(ci, forKey: kCIInputImageKey)
            sharp.setValue(0.45, forKey: kCIInputSharpnessKey)
            if let out = sharp.outputImage { ci = out }
        }

        return ciContext.createCGImage(ci, from: ci.extent)
    }

    /// Runs Apple Vision (`VNRecognizeTextRequest`, Neural Engine accelerated) with automatic
    /// 2-column academic/legal layout detection so Left Column reads completely before Right Column.
    public static func recognizeText(
        in cgImage: CGImage,
        languages: [String] = ["en-US", "ru-RU", "fr-FR", "de-DE", "es-ES"],
        detectTwoColumns: Bool = true
    ) throws -> PageVisionResult {
        var rawBoxes: [OCRLineBox] = []
        var recognitionError: Error?

        let request = VNRecognizeTextRequest { req, err in
            if let err {
                recognitionError = err
                return
            }
            guard let observations = req.results as? [VNRecognizedTextObservation] else { return }
            for obs in observations {
                guard let candidate = obs.topCandidates(1).first else { continue }
                let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                rawBoxes.append(OCRLineBox(text: trimmed, confidence: Double(candidate.confidence), box: obs.boundingBox))
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        if !languages.isEmpty {
            request.recognitionLanguages = languages
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])
        if let recognitionError { throw recognitionError }

        let (ordered, isTwoCol) = orderLinesRespectingColumns(rawBoxes, detectTwoColumns: detectTwoColumns)
        let avgConf: Double? = ordered.isEmpty
            ? nil
            : ordered.reduce(0.0) { $0 + $1.confidence } / Double(ordered.count)

        return PageVisionResult(lines: ordered, detectedTwoColumn: isTwoCol, averageConfidence: avgConf)
    }

    /// Detects true 2-column layouts (common in IEEE/Nature journals & legal reporters):
    /// If at least 4 narrow lines sit strictly left of center (`maxX < 0.51`) AND at least 4 sit strictly right (`minX > 0.48`)
    /// with very few lines crossing the vertical gutter (`0.47...0.53`), sort full-width top banners first,
    /// then left column top-to-bottom, then right column top-to-bottom, then full-width footers.
    public static func orderLinesRespectingColumns(_ boxes: [OCRLineBox], detectTwoColumns: Bool) -> ([OCRLineBox], Bool) {
        guard !boxes.isEmpty else { return ([], false) }
        let topToBottom: (OCRLineBox, OCRLineBox) -> Bool = { lhs, rhs in
            if abs(lhs.box.midY - rhs.box.midY) > 0.012 {
                return lhs.box.midY > rhs.box.midY // Vision Y=1 is top of page
            }
            return lhs.box.minX < rhs.box.minX
        }
        guard detectTwoColumns, boxes.count >= 8 else {
            return (boxes.sorted(by: topToBottom), false)
        }

        let leftOnly = boxes.filter { $0.box.maxX <= 0.515 && $0.box.width < 0.48 }
        let rightOnly = boxes.filter { $0.box.minX >= 0.475 && $0.box.width < 0.48 }
        let spanning = boxes.filter { $0.box.minX < 0.475 && $0.box.maxX > 0.515 }

        let isTwoColumn = leftOnly.count >= 4 && rightOnly.count >= 4 && Double(leftOnly.count + rightOnly.count) >= Double(boxes.count) * 0.65
        guard isTwoColumn else {
            return (boxes.sorted(by: topToBottom), false)
        }

        let colTopY = max(leftOnly.map(\.box.maxY).max() ?? 0.85, rightOnly.map(\.box.maxY).max() ?? 0.85)
        let colBottomY = min(leftOnly.map(\.box.minY).min() ?? 0.12, rightOnly.map(\.box.minY).min() ?? 0.12)

        let topBanners = spanning.filter { $0.box.midY >= colTopY - 0.01 }.sorted(by: topToBottom)
        let bottomBanners = spanning.filter { $0.box.midY < colTopY - 0.01 && $0.box.midY <= colBottomY + 0.02 }.sorted(by: topToBottom)
        let midSpanning = spanning.filter { item in
            !topBanners.contains(where: { $0.box == item.box }) && !bottomBanners.contains(where: { $0.box == item.box })
        }

        let ordered = topBanners
            + (leftOnly + midSpanning).sorted(by: topToBottom)
            + rightOnly.sorted(by: topToBottom)
            + bottomBanners
        return (ordered, true)
    }
}
