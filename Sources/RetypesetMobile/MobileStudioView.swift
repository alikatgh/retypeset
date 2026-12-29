// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import PDFKit
import RetypesetCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum MobileSheet: String, Identifiable {
    case settings
    case audit
    case export

    var id: String { rawValue }
}

// MARK: - Adaptive Root View (iPad NavigationSplitView / iPhone NavigationStack)

struct MobileStudioView: View {
    @Bindable var state: MobileRetypesetState
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var isImporterPresented: Bool = false
    @State private var activeSheet: MobileSheet? = nil

    @State private var activeExporterFormat: MobileExportFormat? = nil
    @State private var exporterDocument: RetypesetExportDocument? = nil
    @State private var isFileExporterPresented: Bool = false

    private let accent = Color(red: 0.06, green: 0.46, blue: 0.43)

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                iPadWorkspace
            } else {
                iPhoneWorkspace
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    state.openPDF(from: url)
                }
            case .failure(let error):
                state.statusMessage = "Import cancelled: \(error.localizedDescription)"
            }
        }
        .fileExporter(
            isPresented: $isFileExporterPresented,
            document: exporterDocument,
            contentType: activeExporterFormat?.contentType ?? .pdf,
            defaultFilename: activeExporterFormat.map { state.defaultFilename(for: $0) } ?? "retypeset-clean.pdf"
        ) { result in
            switch result {
            case .success(let url):
                state.statusMessage = "Saved \(url.lastPathComponent)."
            case .failure(let error):
                state.statusMessage = "Export failed: \(error.localizedDescription)"
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .settings:
                EditionSettingsSheet(state: state) {
                    activeSheet = .audit
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            case .audit:
                if let doc = state.resultDocument {
                    QualityAuditSheet(
                        document: doc,
                        outputPageCount: state.outputPDFDocument?.pageCount ?? 0,
                        presetName: state.spec.preset.rawValue
                    )
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            case .export:
                ExportEditionSheet(
                    state: state,
                    onSaveToFiles: { format in
                        activeSheet = nil
                        triggerFileExport(format: format)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .alert("Retypeset Error", isPresented: Binding(
            get: { state.errorMessage != nil },
            set: { if !$0 { state.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { state.errorMessage = nil }
        } message: {
            Text(state.errorMessage ?? "")
        }
    }

    // MARK: - iPadOS Adaptive Split Workspace

    private var iPadWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            Form {
                EditionControlsSections(
                    state: state,
                    onOpenAudit: { activeSheet = .audit },
                    onSaveToFiles: { format in triggerFileExport(format: format) }
                )
            }
            .navigationTitle("Retypeset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isImporterPresented = true
                    } label: {
                        Label("Open PDF", systemImage: "doc.badge.plus")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        state.loadBuiltInSampleScan()
                    } label: {
                        Label("Sample", systemImage: "sparkles")
                    }
                    .help("Try 1978 Sample Scan")
                }
            }
        } detail: {
            VStack(spacing: 0) {
                detailCanvas(allowSideBySide: true)
                statusFooter
            }
            .navigationTitle(state.sourceFilename.isEmpty ? "Clean PDF Studio" : state.sourceFilename)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if state.hasDocument {
                    ToolbarItem(placement: .principal) {
                        Picker("Preview Mode", selection: $state.previewMode) {
                            ForEach(PreviewMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 280)
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if state.resultDocument != nil {
                        Button {
                            activeSheet = .audit
                        } label: {
                            Label("Quality Audit", systemImage: "checkmark.seal")
                        }
                    }

                    if state.outputPDFData != nil {
                        Button {
                            activeSheet = .export
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    // MARK: - iPhone NavigationStack Workspace

    private var iPhoneWorkspace: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if state.hasDocument {
                    iPhonePreviewHeader
                    Divider()
                }

                detailCanvas(allowSideBySide: false)

                if state.hasDocument {
                    Divider()
                    iPhoneBottomControls
                } else {
                    statusFooter
                }
            }
            .navigationTitle(state.sourceFilename.isEmpty ? "Retypeset" : state.filenameStem)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isImporterPresented = true
                    } label: {
                        Label("Open PDF", systemImage: "doc.badge.plus")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if state.hasDocument {
                        Button {
                            activeSheet = .settings
                        } label: {
                            Label("Edition", systemImage: "slider.horizontal.3")
                        }
                    }

                    if state.outputPDFData != nil {
                        Button {
                            activeSheet = .export
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .onChange(of: horizontalSizeClass) { _, newValue in
            if newValue == .compact && state.previewMode == .split {
                state.previewMode = .clean
            }
        }
    }

    private var iPhonePreviewHeader: some View {
        HStack(spacing: 10) {
            Picker("View", selection: Binding(
                get: { state.previewMode == .original ? PreviewMode.original : PreviewMode.clean },
                set: { state.previewMode = $0 }
            )) {
                Text("Before").tag(PreviewMode.original)
                Text("After").tag(PreviewMode.clean)
            }
            .pickerStyle(.segmented)

            if state.resultDocument != nil {
                Button {
                    activeSheet = .audit
                } label: {
                    Label("Audit", systemImage: "checkmark.seal")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(uiColor: .systemBackground))
    }

    private var iPhoneBottomControls: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Menu {
                    Section("Edition Preset") {
                        ForEach(EditionPresetKind.allCases) { preset in
                            Button {
                                state.updatePreset(preset)
                            } label: {
                                if state.spec.preset == preset {
                                    Label(preset.rawValue, systemImage: "checkmark")
                                } else {
                                    Text(preset.rawValue)
                                }
                            }
                        }
                    }
                    Section("Typeface") {
                        ForEach(TypographyStyle.allCases) { style in
                            Button {
                                state.spec.typography = style
                                state.reRenderCurrentDocument()
                            } label: {
                                if state.spec.typography == style {
                                    Label(style.rawValue, systemImage: "checkmark")
                                } else {
                                    Text(style.rawValue)
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "textformat.size")
                            .font(.caption.weight(.semibold))
                        Text(state.spec.preset.rawValue)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                }
                .tint(.primary)

                Spacer()

                if state.isReRendering {
                    ProgressView()
                        .controlSize(.small)
                } else if let pages = state.outputPDFDocument?.pageCount {
                    Text("\(pages) pp.")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Button {
                    activeSheet = .export
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(state.outputPDFData == nil)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(state.isProcessing ? Color.orange : accent)
                    .frame(width: 6, height: 6)
                Text(state.isProcessing ? state.progressText : state.statusMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(uiColor: .systemBackground))
    }

    // MARK: - Main Preview Canvas

    @ViewBuilder
    private func detailCanvas(allowSideBySide: Bool) -> some View {
        if !state.hasDocument {
            emptyStateView
        } else if allowSideBySide && state.previewMode == .split {
            HStack(spacing: 1) {
                VStack(spacing: 0) {
                    paneBanner(
                        title: "ORIGINAL SOURCE",
                        subtitle: "\(state.sourceDocument?.pageCount ?? 0) pages"
                    )
                    NativeMobilePDFView(document: state.sourceDocument)
                }

                Divider()

                VStack(spacing: 0) {
                    paneBanner(
                        title: "RETYPESET EDITION",
                        subtitle: state.isProcessing
                            ? "Processing…"
                            : "\(state.outputPDFDocument?.pageCount ?? 0) pages · \(state.spec.preset.rawValue)"
                    )
                    cleanEditionPane
                }
            }
            .background(Color(uiColor: .separator))
        } else if state.previewMode == .original {
            VStack(spacing: 0) {
                if allowSideBySide {
                    paneBanner(
                        title: "ORIGINAL SOURCE",
                        subtitle: "\(state.sourceDocument?.pageCount ?? 0) pages"
                    )
                }
                NativeMobilePDFView(document: state.sourceDocument)
            }
        } else {
            VStack(spacing: 0) {
                if allowSideBySide {
                    paneBanner(
                        title: "RETYPESET EDITION",
                        subtitle: state.isProcessing
                            ? "Processing…"
                            : "\(state.outputPDFDocument?.pageCount ?? 0) pages · \(state.spec.preset.rawValue)"
                    )
                }
                cleanEditionPane
            }
        }
    }

    @ViewBuilder
    private var cleanEditionPane: some View {
        if state.isProcessing {
            VStack(spacing: 14) {
                ProgressView(value: state.progressFraction, total: 1.0)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 260)
                Text(state.progressText.isEmpty ? "Restoring pages…" : state.progressText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Text("100% On-Device · Apple Vision Neural Engine")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .secondarySystemBackground))
        } else {
            ZStack {
                NativeMobilePDFView(document: state.outputPDFDocument)
                if state.isReRendering {
                    ProgressView("Typesetting…")
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private var emptyStateView: some View {
        ScrollView {
            VStack(spacing: 20) {
                Spacer(minLength: 36)

                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(accent)

                VStack(spacing: 8) {
                    Text("Retypeset Any Ugly PDF")
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)

                    Text("Clean yellowed scans, run on-device Apple Vision OCR with automatic two-column detection, repair broken hyphens, strip running headers, and export crisp Vector PDFs or EPUB 3.0 editions.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                }

                VStack(spacing: 10) {
                    Button {
                        isImporterPresented = true
                    } label: {
                        Label("Open PDF from Files…", systemImage: "doc.badge.plus")
                            .frame(maxWidth: 280)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button {
                        state.loadBuiltInSampleScan()
                    } label: {
                        Label("Try 1978 Sample Scan", systemImage: "sparkles")
                            .frame(maxWidth: 280)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.top, 4)

                VStack(alignment: .leading, spacing: 10) {
                    featureLine(icon: "lock.shield", title: "100% On-Device & Read-Only", detail: "Nothing leaves your iPhone or iPad. Source PDFs are never altered.")
                    featureLine(icon: "rectangle.split.2x1", title: "6 Print & E-Ink Presets", detail: "Trade Book 6×9\", reMarkable 10.3\", Kindle 6\", A4, Legal, and Large Print.")
                    featureLine(icon: "book.closed", title: "Vector PDF, EPUB 3.0 & Markdown", detail: "Share straight to Apple Books, Kindle, reMarkable, or Files.")
                }
                .frame(maxWidth: 420, alignment: .leading)
                .padding(.top, 12)

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func featureLine(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(accent)
                .frame(width: 24, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func paneBanner(title: String, subtitle: String) -> some View {
        HStack {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private var statusFooter: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(state.isProcessing ? Color.orange : accent)
                .frame(width: 7, height: 7)
            Text(state.isProcessing ? state.progressText : state.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Text("100% On-Device")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(uiColor: .secondarySystemBackground))
    }

    private func triggerFileExport(format: MobileExportFormat) {
        guard let data = state.exportData(for: format) else { return }
        activeExporterFormat = format
        exporterDocument = RetypesetExportDocument(data: data)
        isFileExporterPresented = true
    }
}

// MARK: - Shared Edition Inspector Form Sections (iPad Sidebar & iPhone Settings Sheet)

struct EditionControlsSections: View {
    @Bindable var state: MobileRetypesetState
    let onOpenAudit: () -> Void
    let onSaveToFiles: ((MobileExportFormat) -> Void)?

    var body: some View {
        Section("Edition Format") {
            Picker("Target Trim / Device", selection: Binding(
                get: { state.spec.preset },
                set: { state.updatePreset($0) }
            )) {
                ForEach(EditionPresetKind.allCases) { preset in
                    Text(preset.rawValue).tag(preset)
                }
            }

            Picker("Typeface", selection: Binding(
                get: { state.spec.typography },
                set: {
                    state.spec.typography = $0
                    state.reRenderCurrentDocument()
                }
            )) {
                ForEach(TypographyStyle.allCases) { style in
                    Text(style.rawValue).tag(style)
                }
            }

            TextField("Title override (optional)", text: Binding(
                get: { state.spec.customTitle },
                set: {
                    state.spec.customTitle = $0
                    state.reRenderCurrentDocument()
                }
            ))
            .textInputAutocapitalization(.words)

            TextField("Author override (optional)", text: Binding(
                get: { state.spec.customAuthor },
                set: {
                    state.spec.customAuthor = $0
                    state.reRenderCurrentDocument()
                }
            ))
            .textInputAutocapitalization(.words)
        }

        Section("Restoration & Cleanup") {
            Toggle("Enhance scan contrast & de-yellow", isOn: $state.spec.enhanceScanContrast)
            Toggle("Un-scramble two-column layouts", isOn: $state.spec.detectTwoColumns)
            Toggle("Strip repeated running headers", isOn: $state.spec.stripRunningHeaders)
            Toggle("Repair broken line-end hyphens", isOn: $state.spec.dehyphenateLineBreaks)
            Toggle("Running title & page folios", isOn: Binding(
                get: { state.spec.showPageNumbers },
                set: {
                    state.spec.showPageNumbers = $0
                    state.spec.showRunningTitle = $0
                    state.reRenderCurrentDocument()
                }
            ))

            Button {
                state.runRetypeset()
            } label: {
                Label("Re-Run OCR & Reflow", systemImage: "arrow.clockwise")
            }
            .disabled(state.sourcePDFData == nil || state.isProcessing)
        }

        if let doc = state.resultDocument {
            Section("Quality Audit") {
                LabeledContent("Source Pages", value: "\(doc.sourcePageCount)")
                LabeledContent("Clean Output Pages", value: "\(state.outputPDFDocument?.pageCount ?? 0)")
                LabeledContent("Vision OCR Pages", value: "\(doc.ocrPageCount)")
                if let conf = doc.averageOCRConfidence {
                    LabeledContent("Avg OCR Confidence", value: String(format: "%.1f%%", conf * 100))
                }
                LabeledContent("Hyphens Repaired", value: "\(doc.dehyphenationCount)")
                LabeledContent("Headers Stripped", value: "\(doc.strippedHeaderFooterCount)")

                Button {
                    onOpenAudit()
                } label: {
                    Label("Inspect Per-Page Audit…", systemImage: "list.bullet.clipboard")
                }
            }
        }

        if let onSaveToFiles, state.outputPDFData != nil {
            Section("Export & Share") {
                ForEach(MobileExportFormat.allCases) { format in
                    EditionShareLinkRow(
                        state: state,
                        format: format,
                        title: "Share \(format.rawValue)",
                        icon: format.systemImage
                    )

                    Button {
                        onSaveToFiles(format)
                    } label: {
                        Label("Save \(format.rawValue) to Files…", systemImage: "folder")
                    }
                }
            }
        }
    }
}

struct EditionShareLinkRow: View {
    let state: MobileRetypesetState
    let format: MobileExportFormat
    let title: String
    let icon: String

    @ViewBuilder
    var body: some View {
        switch format {
        case .pdf:
            if let file = state.shareablePDF() {
                ShareLink(item: file, preview: SharePreview(file.filename, image: Image(systemName: format.systemImage))) {
                    Label(title, systemImage: icon)
                }
            }
        case .epub:
            if let file = state.shareableEPUB() {
                ShareLink(item: file, preview: SharePreview(file.filename, image: Image(systemName: format.systemImage))) {
                    Label(title, systemImage: icon)
                }
            }
        case .markdown:
            if let file = state.shareableMarkdown() {
                ShareLink(item: file, preview: SharePreview(file.filename, image: Image(systemName: format.systemImage))) {
                    Label(title, systemImage: icon)
                }
            }
        }
    }
}

// MARK: - iPhone Edition Settings Sheet

struct EditionSettingsSheet: View {
    @Bindable var state: MobileRetypesetState
    let onOpenAudit: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                EditionControlsSections(
                    state: state,
                    onOpenAudit: onOpenAudit,
                    onSaveToFiles: nil
                )
            }
            .navigationTitle("Edition Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Per-Page Quality Audit Sheet

struct QualityAuditSheet: View {
    let document: RetypesetDocument
    let outputPageCount: Int
    let presetName: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Document Summary") {
                    LabeledContent("Source File", value: document.sourceFilename)
                    LabeledContent("Edition Preset", value: presetName)
                    LabeledContent("Source → Clean Pages", value: "\(document.sourcePageCount) → \(outputPageCount)")
                    LabeledContent("Vision OCR Pages", value: "\(document.ocrPageCount)")
                    if let conf = document.averageOCRConfidence {
                        LabeledContent("Avg OCR Confidence", value: String(format: "%.1f%%", conf * 100))
                    }
                    LabeledContent("Semantic Blocks", value: "\(document.blocks.count)")
                    LabeledContent("Headers / Footers Stripped", value: "\(document.strippedHeaderFooterCount)")
                    LabeledContent("Hyphens Repaired", value: "\(document.dehyphenationCount)")
                    LabeledContent("Elapsed Time", value: String(format: "%.2f s", document.elapsedSeconds))
                }

                Section("Per-Page Extraction Audit (\(document.pageAudits.count))") {
                    ForEach(document.pageAudits) { audit in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Page \(audit.pageIndex + 1)")
                                    .font(.headline.monospacedDigit())
                                Spacer()
                                Text(audit.sourceKind.rawValue)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(badgeColor(for: audit.sourceKind).opacity(0.14), in: Capsule())
                                    .foregroundStyle(badgeColor(for: audit.sourceKind))
                            }

                            HStack(spacing: 14) {
                                Label("\(audit.characterCount) chars", systemImage: "character")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                if let conf = audit.averageOCRConfidence {
                                    Label(String(format: "%.1f%% OCR", conf * 100), systemImage: "eye")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                if audit.detectedTwoColumn {
                                    Label("2-Col", systemImage: "rectangle.split.2x1")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if let warning = audit.warning {
                                Label(warning, systemImage: "exclamationmark.triangle")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Quality Audit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func badgeColor(for kind: PageSourceKind) -> Color {
        switch kind {
        case .digitalText: return .blue
        case .scannedImage: return Color(red: 0.06, green: 0.46, blue: 0.43)
        case .hybrid: return .purple
        case .blank: return .secondary
        }
    }
}

// MARK: - Export & Share Sheet

struct ExportEditionSheet: View {
    let state: MobileRetypesetState
    let onSaveToFiles: (MobileExportFormat) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(MobileExportFormat.allCases) { format in
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(format.rawValue, systemImage: format.systemImage)
                                .font(.headline)
                            Text(format.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)

                        EditionShareLinkRow(
                            state: state,
                            format: format,
                            title: "Share \(format.fileExtension.uppercased())…",
                            icon: "square.and.arrow.up"
                        )

                        Button {
                            onSaveToFiles(format)
                        } label: {
                            Label("Save to Files…", systemImage: "folder")
                        }
                        .disabled(state.exportData(for: format) == nil)
                    }
                }
            }
            .navigationTitle("Export Edition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Native UIKit PDFKit Bridge

struct NativeMobilePDFView: UIViewRepresentable {
    let document: PDFDocument?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .secondarySystemBackground
        view.document = document
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
            uiView.autoScales = true
        }
    }
}
