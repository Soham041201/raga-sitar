import SwiftUI

/// Full-window read-only display of the notation streamed from the iPhone. Mirrors the grid /
/// marker-row / vibhag-divider rendering from the iOS `NotationView`, but sized big for a screen
/// and with no editing controls. Shows a calm "waiting" state until the phone connects and sends.
struct NotationDisplayView: View {
    @EnvironmentObject private var receiver: ReceiverModel

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if let payload = receiver.payload, receiver.isConnected {
                content(payload)
                    .transition(.opacity)
            } else {
                WaitingView(connected: receiver.isConnected)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: showingContent)
    }

    /// Drives the cross-fade between the waiting state and the notation; Bool is Equatable so it
    /// can key `.animation(_:value:)` without requiring `NotationPayload: Equatable`.
    private var showingContent: Bool {
        receiver.payload != nil && receiver.isConnected
    }

    // MARK: Connected content

    private func content(_ payload: NotationPayload) -> some View {
        VStack(spacing: 18) {
            header(payload)
            grid(payload)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(28)
    }

    private func header(_ payload: NotationPayload) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            titleField

            Spacer(minLength: 12)

            metaPill(icon: "music.note.list", text: payload.ragaName.isEmpty ? "Raga" : payload.ragaName)
            metaPill(icon: "music.note", text: "Sa = \(payload.saNoteName)")
            metaPill(icon: "metronome", text: payload.taal.name)
            beatCount(payload)
            exportButton(payload)
            connectedDot
        }
    }

    /// Editable name for the piece. Plain text-field styling keeps it looking like a heading; it
    /// commits to `receiver.title`, which feeds the PDF heading and default filename.
    private var titleField: some View {
        TextField("Untitled bandish", text: $receiver.title)
            .textFieldStyle(.plain)
            .font(.system(size: 40, weight: .semibold, design: .rounded))
            .foregroundColor(Theme.textPrimary)
            .lineLimit(1)
            .frame(maxWidth: 460, alignment: .leading)
            .help("Name this bandish — used as the PDF title and filename")
    }

    /// Exports the current notation to a PDF via a save panel. Disabled when there are no beats.
    private func exportButton(_ payload: NotationPayload) -> some View {
        Button {
            PDFExporter.export(payload: payload, title: receiver.title)
        } label: {
            Label("Export PDF", systemImage: "square.and.arrow.up")
                .font(.system(size: 15, weight: .medium, design: .rounded))
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
        .disabled(payload.matras.isEmpty)
        .help(payload.matras.isEmpty ? "Nothing to export yet" : "Save the full notation as a PDF")
    }

    private func metaPill(icon: String, text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.accentDeep)
            Text(text)
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .foregroundColor(Theme.textPrimary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Theme.surface)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private func beatCount(_ payload: NotationPayload) -> some View {
        let n = payload.matras.count
        return Text("\(n) beat\(n == 1 ? "" : "s")")
            .font(.system(size: 16, design: .rounded))
            .foregroundColor(Theme.textSecondary)
    }

    private var connectedDot: some View {
        HStack(spacing: 7) {
            Circle().fill(Theme.inTune).frame(width: 10, height: 10)
            Text("iPhone")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(Theme.textSecondary)
        }
    }

    // MARK: Notation grid (ported from NotationView, sized for a big display)

    private func grid(_ payload: NotationPayload) -> some View {
        GeometryReader { geo in
            let taal = payload.taal
            let cols = max(taal.matras, 1)
            let theRows = rows(payload.matras, cols: cols)

            // Pick a glyph size that fits the window: each cell is ~1.35× wide and ~2× tall
            // (see SwaraGlyph.frame). Constrain by both available width and height.
            let usableW = geo.size.width - 8
            let usableH = geo.size.height - 8
            let byWidth = (usableW / CGFloat(cols)) / 1.6
            let rowCount = max(theRows.count, 1)
            let byHeight = (usableH / CGFloat(rowCount)) / 2.6
            let glyph = max(20, min(64, min(byWidth, byHeight)))

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if payload.matras.isEmpty {
                    Text("No notation yet — write a bandish on the iPhone.")
                        .font(.system(size: 22, design: .rounded))
                        .foregroundColor(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: glyph * 0.45) {
                        ForEach(Array(theRows.enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 0) {
                                ForEach(0..<cols, id: \.self) { c in
                                    cell(row[c], pos: c + 1, taal: taal,
                                         script: payload.notationScript, glyph: glyph)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .padding(20)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.05), radius: 18, y: 8)
        }
    }

    /// Chunk the flat matra list into rows of `cols`, padding the last row with nils. (Same logic
    /// as `NotationView.rows`.)
    private func rows(_ matras: [Matra], cols: Int) -> [[Matra?]] {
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

    /// One grid cell: the X / 0 / tali marker row on top, the matra glyph below, with a vibhag
    /// divider drawn before the first beat of each group. (Ported from `NotationView.cell`, minus
    /// the playback highlight, which the viewer doesn't track.)
    private func cell(_ matra: Matra?, pos: Int, taal: Taal,
                      script: NotationScript, glyph: CGFloat) -> some View {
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

/// Calm placeholder shown until the iPhone connects and the first payload arrives.
private struct WaitingView: View {
    let connected: Bool
    @State private var breathe = false

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: connected ? "music.note.list" : "iphone.gen3.radiowaves.left.and.right")
                .font(.system(size: 64, weight: .light))
                .foregroundColor(Theme.accent)
                .scaleEffect(breathe ? 1.06 : 0.96)
                .opacity(breathe ? 1.0 : 0.7)

            Text(connected ? "Connected — waiting for notation…" : "Waiting for iPhone…")
                .font(.system(size: 28, weight: .medium, design: .rounded))
                .foregroundColor(Theme.textPrimary)

            Text(connected
                 ? "Write or open a bandish on the phone and it will appear here."
                 : "Open SitarTanpura on your iPhone, on the same Wi-Fi, and start the notation sync.")
                .font(.system(size: 17, design: .rounded))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .padding(40)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
    }
}
