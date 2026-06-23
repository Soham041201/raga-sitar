import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// A print-oriented, fixed-size SwiftUI rendering of the whole composition, used only as the
/// source for the PDF export (it is never shown on screen). Unlike `NotationDisplayView`'s grid —
/// which uses a `GeometryReader` to shrink the glyphs so a single screen fits — this view lays out
/// **every** avartan/row at a fixed glyph size and lets its own height grow, so the resulting PDF
/// contains the complete notation. White background, dark ink, suitable for paper.
struct NotationExportView: View {
    let payload: NotationPayload
    let title: String

    /// Fixed glyph size for print. Big enough to read, small enough that a 16-beat row fits the
    /// page width computed in `PDFExporter`.
    var glyph: CGFloat = 30
    /// Page content width (points) the grid must lay out within.
    var contentWidth: CGFloat = 760

    private var taal: Taal { payload.taal }
    private var cols: Int { max(taal.matras, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            // Title heading.
            Text(title.isEmpty ? "Untitled bandish" : title)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            // Raga / Sa / taal metadata line.
            HStack(spacing: 18) {
                metaItem(label: "Raga", value: payload.ragaName.isEmpty ? "—" : payload.ragaName)
                divider
                metaItem(label: "Sa", value: payload.saNoteName.isEmpty ? "—" : payload.saNoteName)
                divider
                metaItem(label: "Taal", value: taal.name)
            }

            Rectangle()
                .fill(Theme.separator)
                .frame(height: 1)

            // The full Bhatkhande grid — every row.
            if payload.matras.isEmpty {
                Text("No notation.")
                    .font(.system(size: 18, design: .rounded))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.vertical, 24)
            } else {
                BhatkhandeGrid(matras: payload.matras, taal: taal,
                               script: payload.notationScript, glyph: glyph)
            }

            Spacer(minLength: 0)
        }
        .padding(40)
        .frame(width: contentWidth, alignment: .leading)
        .background(Color.white)
    }

    private func metaItem(label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(Theme.textSecondary)
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.textPrimary)
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.separator).frame(width: 1, height: 18)
    }
}

/// The Bhatkhande grid drawn at a **fixed** glyph size with no internal scaling, so it can be
/// embedded either on screen or in the export view and will always lay out every avartan. Mirrors
/// `NotationDisplayView`'s marker row / vibhag divider / `MatraGlyph` rendering.
struct BhatkhandeGrid: View {
    let matras: [Matra]
    let taal: Taal
    var script: NotationScript = .english
    var glyph: CGFloat = 30

    private var cols: Int { max(taal.matras, 1) }

    var body: some View {
        VStack(spacing: glyph * 0.45) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in
                        cell(row[c], pos: c + 1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Chunk the flat matra list into rows of `cols`, padding the last row with nils.
    private var rows: [[Matra?]] {
        var result: [[Matra?]] = []
        var i = 0
        while i < matras.count {
            var row: [Matra?] = []
            for c in 0..<cols {
                let idx = i + c
                row.append(idx < matras.count ? matras[idx] : nil)
            }
            result.append(row)
            i += cols
        }
        return result
    }

    private func cell(_ matra: Matra?, pos: Int) -> some View {
        let marker = taal.marker(for: pos)
        return VStack(spacing: glyph * 0.12) {
            Text(marker ?? " ")
                .font(.system(size: glyph * 0.5, weight: .bold, design: .rounded))
                .foregroundColor(marker == "0" ? Theme.sharp : Theme.accentDeep)
            if let m = matra {
                MatraGlyph(token: m.token, size: glyph, script: script)
            } else {
                Color.clear.frame(height: glyph * 2.0)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, glyph * 0.18)
        .overlay(alignment: .leading) {
            if pos != 1 && taal.isVibhagStart(pos) {
                Rectangle().fill(Theme.accentSoft)
                    .frame(width: 2)
                    .padding(.vertical, glyph * 0.1)
            }
        }
    }
}

/// Renders the current notation to a single-page-tall PDF and saves it via `NSSavePanel`.
/// The PDF page is sized to the *entire* rendered content height, so all avartans appear (it is one
/// tall page rather than paginated — simplest reliable way to guarantee nothing is clipped).
@MainActor
enum PDFExporter {
    /// Page width in points (US Letter at 72 dpi is 612; we use a slightly wider canvas so 16-beat
    /// rows have room, which is fine for screen/print PDFs).
    static let pageWidth: CGFloat = 760

    /// Build the PDF data for a payload + title, or nil if rendering fails.
    static func makePDF(payload: NotationPayload, title: String) -> Data? {
        let view = NotationExportView(payload: payload, title: title,
                                      glyph: 30, contentWidth: pageWidth)
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: pageWidth, height: nil)

        let data = NSMutableData()
        var didRender = false

        renderer.render { size, ctx in
            guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return }
            var box = CGRect(x: 0, y: 0, width: size.width, height: size.height)
            guard let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            pdf.beginPDFPage(nil)
            ctx(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
            didRender = true
        }

        return didRender && data.length > 0 ? (data as Data) : nil
    }

    /// Suggest a filesystem-safe filename (without extension) from the title.
    static func suggestedFilename(from title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "Untitled bandish" : trimmed
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return base.components(separatedBy: invalid).joined(separator: "-")
    }

    /// Render and present a save panel. No-op (returns false) if there's nothing to render.
    @discardableResult
    static func export(payload: NotationPayload?, title: String) -> Bool {
        // Nothing received yet → nothing to export.
        guard let payload, let pdfData = makePDF(payload: payload, title: title) else {
            return false
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = suggestedFilename(from: title) + ".pdf"
        panel.canCreateDirectories = true
        panel.title = "Export Notation PDF"

        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            try pdfData.write(to: url)
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }
}
