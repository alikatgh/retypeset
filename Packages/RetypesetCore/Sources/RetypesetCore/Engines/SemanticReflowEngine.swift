// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import Foundation

// MARK: - Semantic Reflow Engine (Running Header/Footer Stripping, De-Hyphenation & Chapter Structure)

public struct ReflowOutput: Sendable {
    public let blocks: [SemanticBlock]
    public let strippedHeaderFooterCount: Int
    public let dehyphenationCount: Int
}

public enum SemanticReflowEngine {
    /// Cleans raw per-page lines into crisp semantic blocks:
    /// 1. Strips repeated running headers/footers and standalone page numbers across multi-page documents.
    /// 2. Repairs broken hyphenated line-wraps (`inter-\nnational` -> `international`).
    /// 3. Detects chapter/section headings, numbered/bulleted lists, and true paragraph breaks (merging soft line wraps).
    public static func reflow(
        pagesLines: [[String]],
        stripRunningHeaders: Bool = true,
        dehyphenate: Bool = true
    ) -> ReflowOutput {
        guard !pagesLines.isEmpty else {
            return ReflowOutput(blocks: [], strippedHeaderFooterCount: 0, dehyphenationCount: 0)
        }

        // Step 1: Identify repeated running headers/footers across >= 3 pages (normalized digits stripped)
        var topCounts: [String: Int] = [:]
        var bottomCounts: [String: Int] = [:]
        if stripRunningHeaders && pagesLines.count >= 3 {
            for lines in pagesLines {
                let nonEmpty = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if let first = nonEmpty.first {
                    let norm = normalizeHeaderCandidate(first)
                    if !norm.isEmpty && norm.count <= 80 { topCounts[norm, default: 0] += 1 }
                }
                if let last = nonEmpty.last, nonEmpty.count > 1 {
                    let norm = normalizeHeaderCandidate(last)
                    if !norm.isEmpty && norm.count <= 80 { bottomCounts[norm, default: 0] += 1 }
                }
            }
        }
        let repeatThreshold = max(2, Int(ceil(Double(pagesLines.count) * 0.4)))
        let repeatedTop = Set(topCounts.filter { $0.value >= repeatThreshold }.keys)
        let repeatedBottom = Set(bottomCounts.filter { $0.value >= repeatThreshold }.keys)

        var strippedCount = 0
        var dehyphenCount = 0
        var blocks: [SemanticBlock] = []

        for (pageIdx, rawLines) in pagesLines.enumerated() {
            var cleaned: [String] = []
            let trimmedLines = rawLines.map { $0.trimmingCharacters(in: .whitespaces) }

            for (linePos, line) in trimmedLines.enumerated() {
                if line.isEmpty {
                    cleaned.append("")
                    continue
                }
                if stripRunningHeaders {
                    // Standalone page numbers at very top or bottom (e.g. "42", "- 42 -", "iv")
                    if (linePos <= 1 || linePos >= trimmedLines.count - 2) && isStandalonePageNumber(line) {
                        strippedCount += 1
                        continue
                    }
                    let norm = normalizeHeaderCandidate(line)
                    if linePos <= 1 && repeatedTop.contains(norm) {
                        strippedCount += 1
                        continue
                    }
                    if linePos >= trimmedLines.count - 2 && repeatedBottom.contains(norm) {
                        strippedCount += 1
                        continue
                    }
                }
                cleaned.append(line)
            }

            // Step 2: Merge soft line wraps into paragraphs, repair hyphenation, detect headings & list items
            var buffer = ""
            func flushParagraph() {
                let text = collapseSpaces(buffer)
                buffer = ""
                guard !text.isEmpty else { return }
                let kind = classifyBlock(text)
                blocks.append(SemanticBlock(kind: kind, text: text, sourcePageIndex: pageIdx))
            }

            for line in cleaned {
                if line.isEmpty {
                    flushParagraph()
                    continue
                }
                if isListItem(line) {
                    flushParagraph()
                    let stripped = stripListBullet(line)
                    blocks.append(SemanticBlock(kind: .listItem, text: stripped, sourcePageIndex: pageIdx))
                    continue
                }
                if isLikelyHeading(line) && buffer.isEmpty {
                    let kind: SemanticBlockKind = isChapterHeading(line) ? .heading1 : .heading2
                    blocks.append(SemanticBlock(kind: kind, text: collapseSpaces(line), sourcePageIndex: pageIdx))
                    continue
                }
                if buffer.isEmpty {
                    buffer = line
                } else if dehyphenate && buffer.hasSuffix("-") && !buffer.hasSuffix("--") && (line.first?.isLowercase == true) {
                    buffer.removeLast()
                    buffer += line
                    dehyphenCount += 1
                } else if shouldBreakParagraph(previousLine: buffer, nextLine: line) {
                    flushParagraph()
                    buffer = line
                } else {
                    buffer += " " + line
                }
            }
            flushParagraph()
        }

        // Cross-page sentence continuation merge (if page N ends mid-sentence and page N+1 starts lowercase)
        var merged: [SemanticBlock] = []
        for block in blocks {
            if let last = merged.last,
               last.kind == .paragraph,
               block.kind == .paragraph,
               block.sourcePageIndex == last.sourcePageIndex + 1,
               endsMidSentence(last.text),
               let firstChar = block.text.first,
               firstChar.isLowercase {
                var updated = last
                if dehyphenate && updated.text.hasSuffix("-") && !updated.text.hasSuffix("--") {
                    updated.text.removeLast()
                    updated.text += block.text
                    dehyphenCount += 1
                } else {
                    updated.text += " " + block.text
                }
                merged[merged.count - 1] = updated
            } else {
                merged.append(block)
            }
        }

        return ReflowOutput(
            blocks: merged,
            strippedHeaderFooterCount: strippedCount,
            dehyphenationCount: dehyphenCount
        )
    }

    private static func normalizeHeaderCandidate(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: #"\d+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[\s\-–—|·•]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isStandalonePageNumber(_ s: String) -> Bool {
        let cleaned = s.trimmingCharacters(in: CharacterSet(charactersIn: " -–—[]()•·"))
        if cleaned.isEmpty || cleaned.count > 7 { return false }
        if cleaned.allSatisfy(\.isNumber) { return true }
        let roman = CharacterSet(charactersIn: "ivxlcdmIVXLCDM")
        return cleaned.count <= 5 && cleaned.unicodeScalars.allSatisfy { roman.contains($0) }
    }

    private static func isListItem(_ line: String) -> Bool {
        line.hasPrefix("• ") || line.hasPrefix("- ") || line.hasPrefix("* ")
            || line.range(of: #"^\d{1,2}[\.\)]\s+\S"#, options: .regularExpression) != nil
    }

    private static func stripListBullet(_ line: String) -> String {
        line.replacingOccurrences(of: #"^([•\-\*]|\d{1,2}[\.\)])\s+"#, with: "", options: .regularExpression)
    }

    private static func isChapterHeading(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.hasPrefix("chapter ") || lower.hasPrefix("part ") || lower.hasPrefix("глава ")
            || lower.hasPrefix("section ") || lower == "abstract" || lower == "introduction"
            || lower == "conclusion" || lower == "references" || lower == "appendix"
    }

    private static func isLikelyHeading(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3, trimmed.count <= 78 else { return false }
        if isChapterHeading(trimmed) { return true }
        if trimmed.hasSuffix(".") || trimmed.hasSuffix(",") || trimmed.hasSuffix(";") { return false }
        let letters = trimmed.filter(\.isLetter)
        guard letters.count >= 3 else { return false }
        let upperRatio = Double(letters.filter(\.isUppercase).count) / Double(letters.count)
        if upperRatio > 0.82 && trimmed.count <= 60 { return true }
        // Numbered section heading like "2.1 Experimental Design"
        if trimmed.range(of: #"^\d+(\.\d+)*\s+[A-ZА-Я]"#, options: .regularExpression) != nil && trimmed.count <= 68 {
            return true
        }
        return false
    }

    private static func shouldBreakParagraph(previousLine: String, nextLine: String) -> Bool {
        if isLikelyHeading(nextLine) { return true }
        return false
    }

    private static func endsMidSentence(_ text: String) -> Bool {
        guard let last = text.trimmingCharacters(in: .whitespaces).last else { return false }
        return !".!?:;\"'»)”".contains(last)
    }

    private static func classifyBlock(_ text: String) -> SemanticBlockKind {
        if isLikelyHeading(text) {
            return isChapterHeading(text) ? .heading1 : .heading2
        }
        return .paragraph
    }

    private static func collapseSpaces(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
