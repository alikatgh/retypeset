# Retypeset

**Drop an ugly scanned PDF. Get a crisp, book-grade PDF & EPUB 3.0.**

Retypeset is a 100% clean-room native macOS Swift app (by Aulenor LLC) — zero Python, zero Tesseract, zero AGPL PDF libraries — built with Apple `PDFKit`, `CoreImage`, `Vision` Neural Engine OCR, `CoreText` archival typesetting, and pure-Swift `EPUB 3.0` packaging.

## Get Retypeset

- **Mac App Store ($59 one-time):** Signed, sandboxed, Universal (Apple Silicon + Intel), `< 5 MB`, unlimited offline conversions.
- **Browser Studio ([retypeset.aulenor.com/app.html](https://retypeset.aulenor.com/app.html)):** Instant zero-install reflow & EPUB 3.0 generator right in your browser (plus optional $9 / 5-book cloud VLM OCR packs).
- **GitHub Source ($0, AGPL-3.0-or-later):** Auditable Swift source code — compile locally with Xcode. No prebuilt DMGs on GitHub Releases.

## Core Capabilities

- **CoreImage Scan Restoration:** Removes yellowed archival paper casts and boosts local contrast before OCR.
- **Native Apple Vision OCR + Two-Column Un-Scrambling:** Multi-language Neural Engine recognition (`en`, `ru`, `fr`, `de`, `es`) with geometric two-column detection so left columns read completely before right columns.
- **Semantic Reflow:** Strips repeated running headers/footers and standalone page numbers, repairs broken line-end hyphenation, and merges sentences split across page breaks.
- **6 Precision Edition Presets:** Trade Book (6×9 in), reMarkable / Boox 10.3", Kindle / Pocket 6", A4 Archival, US Letter Legal, and Large Print.
- **Vector PDF + EPUB 3.0 + Markdown:** Live Before/After split preview, per-page Quality Audit, strictly read-only source handling, and atomic create-only (`O_EXCL`) exports.

## Build from Source

```sh
brew install xcodegen
swift scripts/generate-app-icon.swift
xcodegen generate --spec project.yml
open Retypeset.xcodeproj
```

## License

Dual-licensed by **Aulenor LLC**:
- Open-source self-builds from GitHub: **AGPL-3.0-or-later**
- Official Apple Mac App Store binary ($59): **Aulenor LLC Commercial / Apple Standard EULA**
