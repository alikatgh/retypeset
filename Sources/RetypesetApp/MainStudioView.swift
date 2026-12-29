// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import AppKit
import PDFKit
import RetypesetCore
import SwiftUI
import UniformTypeIdentifiers

struct MainStudioView: View {
    @Bindable var state: RetypesetState
    @State private var isDropTargeted: Bool = false

    private let accent = Color(red: 0.06, green: 0.46, blue: 0.43)

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()

            HSplitView {
                previewArea
                    .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)

                editionInspector
                    .frame(minWidth: 290, idealWidth: 320, maxWidth: 370)
            }

            Divider()
            HStack(spacing: 8) {
                Circle()
                    .fill(state.isProcessing ? Color.orange : accent)
                    .frame(width: 7, height: 7)
                Text(state.isProcessing ? state.progressText : state.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("100% On-Device · Read-Only Source")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .onDrop(of: [.pdf, .fileURL], isTargeted: $isDropTargeted) { providers in
            guard let item = providers.first else { return false }
            item.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                if let urlData = data as? Data, let url = URL(dataRepresentation: urlData, relativeTo: nil) {
                    Task { @MainActor in state.openPDF(from: url) }
                }
            }
            return true
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.pdf]
                panel.allowsMultipleSelection = false
                if panel.runModal() == .OK, let url = panel.url {
                    state.openPDF(from: url)
                }
            } label: {
                Label("Open PDF…", systemImage: "doc.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("Try Sample Scan") {
                state.loadBuiltInSampleScan()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if !state.sourceFilename.isEmpty {
                Text(state.sourceFilename)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Picker("View", selection: $state.showBeforeAfterSplit) {
                Text("Before / After").tag(true)
                Text("Clean Edition").tag(false)
            }
            .pickerStyle(.segmented)
            .frame(width: 210)
            .controlSize(.small)

            Button {
                state.exportCleanPDF()
            } label: {
                Label("Export PDF", systemImage: "arrow.down.doc")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(state.outputPDFData == nil)

            Button {
                state.exportEPUB()
            } label: {
                Label("Export EPUB", systemImage: "book.closed")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(state.resultDocument == nil)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var previewArea: some View {
        if state.sourceDocument == nil {
            VStack(spacing: 14) {
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(isDropTargeted ? accent : .secondary)
                Text("Drop an ugly, scanned, or two-column PDF here")
                    .font(.title3.weight(.semibold))
                Text("Retypeset cleans scan contrast, runs native Apple Vision OCR, repairs broken hyphens, strips running headers, and typesets a crisp book PDF & EPUB 3.0 — 100% locally on your Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                HStack(spacing: 10) {
                    Button("Open PDF…") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.pdf]
                        if panel.runModal() == .OK, let url = panel.url {
                            state.openPDF(from: url)
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Try 1978 Sample Scan") {
                        state.loadBuiltInSampleScan()
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isDropTargeted ? accent.opacity(0.08) : Color(nsColor: .controlBackgroundColor).opacity(0.45))
        } else if state.showBeforeAfterSplit {
            HSplitView {
                VStack(spacing: 0) {
                    paneHeader("ORIGINAL SOURCE", subtitle: "\(state.sourceDocument?.pageCount ?? 0) pages")
                    NativePDFPreview(document: state.sourceDocument)
                }
                VStack(spacing: 0) {
                    paneHeader("RETYPESET EDITION", subtitle: state.isProcessing ? "Processing…" : "\(state.outputPDFDocument?.pageCount ?? 0) pages · \(state.spec.preset.rawValue)")
                    if state.isProcessing {
                        ProgressView(state.progressText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        NativePDFPreview(document: state.outputPDFDocument)
                    }
                }
            }
        } else {
            VStack(spacing: 0) {
                paneHeader("RETYPESET EDITION", subtitle: "\(state.outputPDFDocument?.pageCount ?? 0) pages · \(state.spec.preset.rawValue)")
                if state.isProcessing {
                    ProgressView(state.progressText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    NativePDFPreview(document: state.outputPDFDocument)
                }
            }
        }
    }

    private func paneHeader(_ title: String, subtitle: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var editionInspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupBox("Edition Format") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Target Device / Trim", selection: Binding(
                            get: { state.spec.preset },
                            set: { newPreset in
                                state.spec = EditionSpec(
                                    preset: newPreset,
                                    typography: state.spec.typography,
                                    stripRunningHeaders: state.spec.stripRunningHeaders,
                                    dehyphenateLineBreaks: state.spec.dehyphenateLineBreaks,
                                    detectTwoColumns: state.spec.detectTwoColumns,
                                    enhanceScanContrast: state.spec.enhanceScanContrast,
                                    showPageNumbers: state.spec.showPageNumbers,
                                    showRunningTitle: state.spec.showRunningTitle,
                                    ocrLanguages: state.spec.ocrLanguages,
                                    customTitle: state.spec.customTitle,
                                    customAuthor: state.spec.customAuthor
                                )
                                state.reRenderCurrentDocument()
                            }
                        )) {
                            ForEach(EditionPresetKind.allCases) { p in Text(p.rawValue).tag(p) }
                        }

                        Picker("Typography", selection: Binding(
                            get: { state.spec.typography },
                            set: {
                                state.spec.typography = $0
                                state.reRenderCurrentDocument()
                            }
                        )) {
                            ForEach(TypographyStyle.allCases) { t in Text(t.rawValue).tag(t) }
                        }

                        TextField("Title override (optional)", text: Binding(
                            get: { state.spec.customTitle },
                            set: { state.spec.customTitle = $0; state.reRenderCurrentDocument() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Author override (optional)", text: Binding(
                            get: { state.spec.customAuthor },
                            set: { state.spec.customAuthor = $0; state.reRenderCurrentDocument() }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                    .padding(6)
                }

                GroupBox("Restoration & Cleanup") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Enhance scan contrast & de-yellow", isOn: $state.spec.enhanceScanContrast)
                        Toggle("Un-scramble two-column layouts", isOn: $state.spec.detectTwoColumns)
                        Toggle("Strip repeated running headers", isOn: $state.spec.stripRunningHeaders)
                        Toggle("Repair broken line-end hyphens", isOn: $state.spec.dehyphenateLineBreaks)
                        Toggle("Show running title & page folios", isOn: Binding(
                            get: { state.spec.showPageNumbers },
                            set: {
                                state.spec.showPageNumbers = $0
                                state.spec.showRunningTitle = $0
                                state.reRenderCurrentDocument()
                            }
                        ))

                        Button("Re-Run OCR & Reflow") {
                            state.runRetypeset()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(state.sourcePDFData == nil || state.isProcessing)
                    }
                    .font(.caption)
                    .padding(6)
                }

                if let doc = state.resultDocument {
                    GroupBox("Quality Audit") {
                        VStack(alignment: .leading, spacing: 5) {
                            auditRow("Source Pages", "\(doc.sourcePageCount)")
                            auditRow("Vision OCR Pages", "\(doc.ocrPageCount)")
                            if let conf = doc.averageOCRConfidence {
                                auditRow("Avg OCR Confidence", String(format: "%.1f%%", conf * 100))
                            }
                            auditRow("Semantic Blocks", "\(doc.blocks.count)")
                            auditRow("Headers/Footers Stripped", "\(doc.strippedHeaderFooterCount)")
                            auditRow("Hyphens Repaired", "\(doc.dehyphenationCount)")
                            auditRow("Processing Time", String(format: "%.2f s", doc.elapsedSeconds))
                        }
                        .padding(6)
                    }
                }

                GroupBox("Export") {
                    VStack(spacing: 8) {
                        Button {
                            state.exportCleanPDF()
                        } label: {
                            Label("Save Clean Book PDF…", systemImage: "arrow.down.doc.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(state.outputPDFData == nil)

                        Button {
                            state.exportEPUB()
                        } label: {
                            Label("Save EPUB 3.0 (Kindle / Books / Boox)…", systemImage: "book.closed.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(state.resultDocument == nil)

                        Button {
                            state.exportMarkdown()
                        } label: {
                            Label("Save Clean Markdown…", systemImage: "doc.plaintext")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(state.resultDocument == nil)
                    }
                    .padding(6)
                }
            }
            .padding(14)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func auditRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.caption.weight(.semibold).monospacedDigit())
        }
    }
}

struct NativePDFPreview: NSViewRepresentable {
    let document: PDFDocument?

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = NSColor.controlBackgroundColor
        view.document = document
        return view
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        if nsView.document !== document {
            nsView.document = document
            nsView.autoScales = true
        }
    }
}
