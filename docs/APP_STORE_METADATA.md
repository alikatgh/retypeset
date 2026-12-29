# Retypeset — Mac App Store Submission Metadata

## App Identity
- **App Name:** Retypeset
- **Subtitle (30 chars max):** Restore Scanned PDFs & EPUBs
- **Bundle Identifier:** `com.aulenor.retypeset`
- **Apple Developer Team:** `9M2B2P4KSA` (Aulenor LLC)
- **Primary Category:** Productivity
- **Secondary Category:** Reference
- **Pricing:** $59.99 USD one-time purchase (Tier 60; no subscription, no ads, no telemetry)
- **Architecture:** Universal (`arm64` Apple Silicon + `x86_64` Intel), macOS 14.0+
- **App Sandbox:** Enabled (`com.apple.security.app-sandbox`, `com.apple.security.files.user-selected.read-write`)
- **Bundle Size:** ~2.1 MB (zero Python, zero Tesseract, zero embedded runtime bloat)

## URLs
- **Marketing & Web App URL:** https://retypeset.aulenor.com
- **Support & Changelog URL:** https://retypeset.aulenor.com/changelog.html
- **Privacy Policy URL:** https://retypeset.aulenor.com/privacy.html
- **Public Source Code (Source-Only, No Prebuilt Binaries):** https://github.com/alikatgh/retypeset

## App Store Promotional Text (170 chars max)
Drop any yellowed, two-column, or scanned PDF. Retypeset restores crisp vector book PDFs and clean EPUB 3.0 editions locally on your Mac using Apple Vision OCR.

## App Store Description
Retypeset turns broken, yellowed, two-column, and hard-to-read PDFs into crisp, freshly typeset books and reflowable EPUB 3.0 files — completely offline on your Mac.

Built 100% natively in Swift using Apple's PDFKit, CoreImage, Vision Neural Engine OCR, and CoreText, Retypeset starts in an instant and weighs just ~2 MB.

### Designed for Readers, Researchers, Lawyers & Archivists
- **100% Local Processing:** Your manuscripts, legal filings, historical scans, and private books never leave your Mac.
- **Apple Vision Neural Engine OCR:** Automatically detects image-only or yellowed scans, de-yellows and sharpens pages with CoreImage, and recovers crisp searchable text across English, Russian, French, German, and Spanish.
- **Two-Column Reading Order:** Geometrically detects two-column academic papers and legal briefs so left columns finish cleanly before right columns begin.
- **Semantic Book Reflow:** Strips repeated running headers, footers, and stray page numbers, repairs broken line-end hyphens, detects chapter headings, and merges split sentences across page breaks.
- **Six Curated Edition Presets:**
  - Trade Book (6×9")
  - reMarkable / Boox (10.3")
  - Kindle / Pocket (6")
  - A4 Archival
  - US Letter Legal
  - Large Print
- **Instant Before / After Preview:** Adjust page geometry, typeface (Palatino, Georgia, Charter), and layout without re-running OCR.
- **Atomic Safe Export:** Exports freshly typeset vector-text PDF, pure-Swift EPUB 3.0, or clean Markdown without ever overwriting your original source PDF.

## Keywords (100 chars max)
pdf,epub,ocr,scan,ebook,kindle,remarkable,boox,typeset,reflow,book,restoration,archive,reader

## App Privacy (Nutrition Label)
- **Data Not Collected:** Retypeset collects zero analytics, zero telemetry, zero crash uploads, and zero user content. All OCR and typesetting run 100% on-device.

## App Review Notes (For Apple Review Team)
1. **Zero-Friction Sample Demo:** Click **"Try 1978 Sample Scan"** in the main window to generate a realistic yellowed, rasterized archival scan PDF locally and immediately run Apple Vision OCR + live Before/After PDF preview + PDF/EPUB 3.0/Markdown export without needing to locate a local test file.
2. **File Access:** Uses standard macOS App Sandbox user-selected file read/write (`NSOpenPanel` / `NSSavePanel` and drag-and-drop). Exports use atomic create-only writes so source files are never modified.
3. **Copyright & Licensing:** Retypeset is 100% clean-room authored by Aulenor LLC using native Apple system frameworks only, with zero third-party AGPL/GPL dependencies.

## Release Notes (1.0.0)
- Initial macOS release of Retypeset.
- Native Apple Vision OCR, CoreImage scan restoration, geometric two-column ordering, semantic reflow, six book/e-reader edition presets, live Before/After preview, and atomic PDF / EPUB 3.0 / Markdown export.
