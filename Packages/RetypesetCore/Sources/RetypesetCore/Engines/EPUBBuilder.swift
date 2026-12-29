// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import Foundation

// MARK: - Pure-Swift EPUB 3.0 Generator (Sandboxed, Zero External Dependencies, Uncompressed ZIP Store)

public enum EPUBBuilder {
    /// Generates a standards-compliant EPUB 3.0 binary (`mimetype` first, stored uncompressed per OCF spec)
    /// readable directly in Apple Books, Kindle Send-to-Kindle, Kobo, Boox, and Calibre.
    public static func buildEPUBData(document: RetypesetDocument, spec: EditionSpec) -> Data {
        let bookID = "urn:uuid:\(UUID().uuidString.lowercased())"
        let title = xmlEscape(spec.customTitle.isEmpty ? document.title : spec.customTitle)
        let author = xmlEscape(spec.customAuthor.isEmpty ? (document.author.isEmpty ? "Unknown Author" : document.author) : spec.customAuthor)
        let modified = ISO8601DateFormatter().string(from: Date())

        let mimetype = Data("application/epub+zip".utf8)

        let containerXML = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """.utf8)

        let css = Data("""
        body { font-family: Georgia, "Iowan Old Style", serif; line-height: 1.55; margin: 5%; color: #141c1b; }
        h1, h2, h3 { font-family: Georgia, serif; line-height: 1.25; page-break-after: avoid; }
        h1 { font-size: 1.6em; margin-top: 1.4em; border-bottom: 1px solid #d4dedb; padding-bottom: 0.25em; }
        h2 { font-size: 1.25em; margin-top: 1.2em; }
        p { margin: 0 0 0.7em 0; text-align: justify; }
        blockquote { margin: 0.8em 1.2em; font-style: italic; color: #3a4a47; }
        """.utf8)

        var bodyHTML = "<h1 class=\"book-title\">\(title)</h1>\n<p><em>\(author)</em></p>\n"
        var tocLinks: [(id: String, title: String)] = []
        var headingIdx = 0

        for block in document.blocks {
            let escaped = xmlEscape(block.text)
            switch block.kind {
            case .title, .heading1:
                headingIdx += 1
                let hid = "sec-\(headingIdx)"
                tocLinks.append((hid, escaped))
                bodyHTML += "<h1 id=\"\(hid)\">\(escaped)</h1>\n"
            case .heading2:
                headingIdx += 1
                let hid = "sec-\(headingIdx)"
                tocLinks.append((hid, escaped))
                bodyHTML += "<h2 id=\"\(hid)\">\(escaped)</h2>\n"
            case .paragraph:
                bodyHTML += "<p>\(escaped)</p>\n"
            case .blockquote:
                bodyHTML += "<blockquote><p>\(escaped)</p></blockquote>\n"
            case .listItem:
                bodyHTML += "<p>• \(escaped)</p>\n"
            case .pageBreak:
                bodyHTML += "<hr/>\n"
            }
        }

        let contentXHTML = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xml:lang="en">
        <head>
          <meta charset="utf-8"/>
          <title>\(title)</title>
          <link rel="stylesheet" type="text/css" href="styles.css"/>
        </head>
        <body>
        \(bodyHTML)
        </body>
        </html>
        """.utf8)

        let tocListItems = tocLinks.isEmpty
            ? "<li><a href=\"content.xhtml\">\(title)</a></li>"
            : tocLinks.map { "<li><a href=\"content.xhtml#\($0.id)\">\($0.title)</a></li>" }.joined(separator: "\n      ")

        let navXHTML = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE html>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
        <head><meta charset="utf-8"/><title>Contents</title></head>
        <body>
          <nav epub:type="toc" id="toc">
            <h1>Contents</h1>
            <ol>
              \(tocListItems)
            </ol>
          </nav>
        </body>
        </html>
        """.utf8)

        let contentOPF = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="pub-id">\(bookID)</dc:identifier>
            <dc:title>\(title)</dc:title>
            <dc:creator>\(author)</dc:creator>
            <dc:language>en</dc:language>
            <meta property="dcterms:modified">\(modified)</meta>
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            <item id="css" href="styles.css" media-type="text/css"/>
            <item id="content" href="content.xhtml" media-type="application/xhtml+xml"/>
          </manifest>
          <spine>
            <itemref idref="content"/>
          </spine>
        </package>
        """.utf8)

        return buildStoredZip(entries: [
            ("mimetype", mimetype),
            ("META-INF/container.xml", containerXML),
            ("OEBPS/content.opf", contentOPF),
            ("OEBPS/nav.xhtml", navXHTML),
            ("OEBPS/styles.css", css),
            ("OEBPS/content.xhtml", contentXHTML)
        ])
    }

    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// Minimal pure-Swift PKZIP writer (compression method 0 = Store) with IEEE 802.3 CRC-32.
    private static func buildStoredZip(entries: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDir = Data()
        var offset: UInt32 = 0

        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)

            // Local file header (30 bytes + name)
            var local = Data()
            appendUInt32(&local, 0x04034b50)
            appendUInt16(&local, 20) // version needed
            appendUInt16(&local, 0)  // flags
            appendUInt16(&local, 0)  // method: store
            appendUInt16(&local, 0)  // mod time
            appendUInt16(&local, 0)  // mod date
            appendUInt32(&local, crc)
            appendUInt32(&local, size)
            appendUInt32(&local, size)
            appendUInt16(&local, UInt16(nameData.count))
            appendUInt16(&local, 0)  // extra len
            local.append(nameData)
            local.append(entry.data)

            // Central directory header (46 bytes + name)
            appendUInt32(&centralDir, 0x02014b50)
            appendUInt16(&centralDir, 20)
            appendUInt16(&centralDir, 20)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt32(&centralDir, crc)
            appendUInt32(&centralDir, size)
            appendUInt32(&centralDir, size)
            appendUInt16(&centralDir, UInt16(nameData.count))
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt16(&centralDir, 0)
            appendUInt32(&centralDir, 0)
            appendUInt32(&centralDir, offset)
            centralDir.append(nameData)

            archive.append(local)
            offset += UInt32(local.count)
        }

        let cdOffset = offset
        let cdSize = UInt32(centralDir.count)
        archive.append(centralDir)

        // End of Central Directory (22 bytes)
        appendUInt32(&archive, 0x06054b50)
        appendUInt16(&archive, 0)
        appendUInt16(&archive, 0)
        appendUInt16(&archive, UInt16(entries.count))
        appendUInt16(&archive, UInt16(entries.count))
        appendUInt32(&archive, cdSize)
        appendUInt32(&archive, cdOffset)
        appendUInt16(&archive, 0)
        return archive
    }

    private static func appendUInt16(_ d: inout Data, _ v: UInt16) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { d.append(contentsOf: $0) }
    }

    private static func appendUInt32(_ d: inout Data, _ v: UInt32) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { d.append(contentsOf: $0) }
    }

    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xedb88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xff)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xffffffff
    }
}
