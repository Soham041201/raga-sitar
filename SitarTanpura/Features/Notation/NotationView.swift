import SwiftUI
import UIKit

struct NotationView: View {
    @EnvironmentObject private var notation: NotationController
    @EnvironmentObject private var music: MusicState
    @State private var showClearConfirm = false

    var body: some View {
        VStack(spacing: 8) {
            topToolbar
            gridCard.frame(maxHeight: .infinity)   // notation: most of the height, always visible
            horizontalStream                        // mandra (left) → taar (right)
        }
        .padding(12)
        .screenBackground()
        .onAppear { AppOrientation.lock(.landscape) }
        .onDisappear { notation.stop() }
    }

    // MARK: Top toolbar (one row — landscape has the width)

    private var topToolbar: some View {
        HStack(spacing: 10) {
            Text(music.selectedRaga.name)
                .font(AppFont.headline).foregroundColor(Theme.textPrimary).lineLimit(1).fixedSize()
            Picker("", selection: $notation.script) {
                Text("A").tag(NotationScript.english)
                Text("अ").tag(NotationScript.devanagari)
            }
            .pickerStyle(.segmented).frame(width: 80).fixedSize()
            Picker("Taal", selection: $notation.taal) {
                ForEach(TaalCatalog.all) { taal in Text(taal.name).tag(taal) }
            }
            .pickerStyle(.menu).tint(Theme.accentDeep).fixedSize()

            Spacer(minLength: 4)

            Button { notation.toggleMacSync() } label: {
                Image(systemName: "display")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(notation.macConnected ? Theme.accent
                                     : (notation.macSyncOn ? Theme.accentSoft : Theme.textSecondary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(notation.macConnected ? "Mac connected — tap to stop"
                                : (notation.macSyncOn ? "Searching for Mac — tap to stop" : "Connect a Mac display"))

            editButton("Hold", "arrow.right.to.line.compact") { notation.appendHold() }
            editButton("Rest", "pause") { notation.appendRest() }
            editButton("Delete", "delete.left") { notation.backspace() }
            Toggle(isOn: $notation.groupNext) { Image(systemName: "arrow.triangle.merge") }
                .toggleStyle(.button).tint(Theme.accent)
            HStack(spacing: 4) {
                Image(systemName: "tortoise").font(.caption2).foregroundColor(Theme.textSecondary)
                Slider(value: $notation.tempo, in: 0...1).tint(Theme.accent).frame(width: 84)
                Image(systemName: "hare").font(.caption2).foregroundColor(Theme.textSecondary)
            }
            Button(role: .destructive) { showClearConfirm = true } label: { Image(systemName: "trash") }
                .disabled(notation.matras.isEmpty)
                .confirmationDialog("Clear the whole notation?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                    Button("Clear all", role: .destructive) { notation.clearAll() }
                    Button("Cancel", role: .cancel) {}
                }
            BreathingPlayButton(isPlaying: notation.isPlaying, size: 42) { notation.toggle() }
        }
    }

    // MARK: Notation grid

    private var gridCard: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(notation.taal.name).font(AppFont.caption.weight(.semibold))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                    Text("\(notation.matras.count) beat\(notation.matras.count == 1 ? "" : "s")")
                        .font(AppFont.caption).foregroundColor(Theme.textSecondary)
                }
                if notation.matras.isEmpty {
                    Spacer(minLength: 0)
                    Text("Tap the swaras below to write your bandish.")
                        .font(AppFont.caption).foregroundColor(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                } else {
                    ScrollView(.vertical, showsIndicators: false) { grid }
                }
            }
        }
    }

    private var grid: some View {
        let cols = max(notation.taal.matras, 1)
        let glyph: CGFloat = cols > 12 ? 17 : (cols > 8 ? 19 : 22)
        return VStack(spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in
                        cell(row[c], pos: c + 1, globalIndex: r * cols + c, glyph: glyph)
                    }
                }
            }
        }
    }

    private var rows: [[Matra?]] {
        let cols = max(notation.taal.matras, 1)
        var result: [[Matra?]] = []
        var i = 0
        while i < notation.matras.count {
            var row: [Matra?] = []
            for c in 0..<cols {
                let idx = i + c
                row.append(idx < notation.matras.count ? notation.matras[idx] : nil)
            }
            result.append(row)
            i += cols
        }
        return result
    }

    private func cell(_ matra: Matra?, pos: Int, globalIndex: Int, glyph: CGFloat) -> some View {
        let active = matra != nil && globalIndex == notation.playStep
        let marker = notation.taal.marker(for: pos)
        return VStack(spacing: 2) {
            Text(marker ?? " ")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(marker == "0" ? Theme.sharp : Theme.accentDeep)
            if let m = matra {
                MatraGlyph(token: m.token, size: glyph, script: notation.script)
            } else {
                Color.clear.frame(height: glyph * 2.0)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(active ? Theme.accent.opacity(0.18) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .leading) {
            if pos != 1 && notation.taal.isVibhagStart(pos) {
                Rectangle().fill(Theme.accentSoft).frame(width: 1.5).padding(.vertical, 2)
            }
        }
        .animation(.easeOut(duration: 0.15), value: notation.playStep)
    }

    // MARK: Horizontal swara stream

    /// The full in-raga range as a horizontal row: mandra (low) on the LEFT → taar (high) on the
    /// right. Scroll sideways between octaves; tap a tile to hear + write a note.
    private var horizontalStream: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(notation.palette) { note in
                        SwaraTile(offset: note.offset, script: notation.script, height: 60) {
                            notation.tap(offset: note.offset)
                        }
                        .frame(width: 54)
                        .id(note.offset)
                    }
                }
                .padding(.horizontal, 4).padding(.vertical, 4)
            }
            .frame(height: 70)
            .onAppear { proxy.scrollTo(0, anchor: .center) }   // start centred on madhya Sa
        }
    }

    private func editButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 40)
                .background(Theme.surfaceMuted)
                .foregroundColor(Theme.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
    }
}
