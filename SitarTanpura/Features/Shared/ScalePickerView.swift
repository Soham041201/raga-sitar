import SwiftUI

/// Sheet for choosing the shared Sa (tonic) and raga/thaat, plus the tuning system.
struct ScalePickerView: View {
    @EnvironmentObject private var music: MusicState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    saCard
                    tuningModeCard
                    scaleCard(title: "Ragas", ragas: RagaCatalog.ragas)
                    scaleCard(title: "Thaats", ragas: RagaCatalog.thaats)
                }
                .padding(Spacing.screen)
            }
            .screenBackground()
            .navigationTitle("Sur & Raga")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.foregroundColor(Theme.accent)
                }
            }
        }
    }

    private var saCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack {
                    Text("Sa").font(AppFont.section).foregroundColor(Theme.textPrimary)
                    Spacer()
                    Text(music.saNoteName)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundColor(Theme.accent)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 6), spacing: Spacing.xs) {
                    ForEach(0..<12, id: \.self) { chromatic in
                        Button {
                            music.setSa(chromatic: chromatic, octave: music.saOctave)
                        } label: {
                            Text(WesternNote.name(chromatic))
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .padding(.vertical, 10)
                                .calmChip(selected: chromatic == music.saChromatic)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                HStack {
                    Text("Octave").font(AppFont.caption).foregroundColor(Theme.textSecondary)
                    Spacer()
                    Stepper(value: Binding(get: { music.saOctave },
                                           set: { music.setSa(chromatic: music.saChromatic, octave: $0) }),
                            in: 2...4) {
                        Text("\(music.saOctave)").font(AppFont.body).foregroundColor(Theme.textPrimary)
                    }.fixedSize()
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack {
                        Text("Fine tune").font(AppFont.caption).foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("\(music.saFrequency, specifier: "%.1f") Hz")
                            .font(AppFont.caption.monospacedDigit()).foregroundColor(Theme.textSecondary)
                    }
                    Slider(value: Binding(get: { music.saFineCents }, set: { music.setFineCents($0) }),
                           in: -50...50, step: 1).tint(Theme.accent)
                }
            }
        }
    }

    private var tuningModeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Tuning").font(AppFont.section).foregroundColor(Theme.textPrimary)
                Picker("Tuning", selection: $music.tuningMode) {
                    ForEach(TuningMode.allCases) { mode in Text(mode.shortLabel).tag(mode) }
                }
                .pickerStyle(.segmented)
                Text(music.tuningMode.description).font(AppFont.caption).foregroundColor(Theme.textSecondary)
            }
        }
    }

    private func scaleCard(title: String, ragas: [Raga]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(title).font(AppFont.headline).foregroundColor(Theme.textPrimary)
                ForEach(ragas) { raga in
                    let selected = raga.id == music.selectedRaga.id
                    Button { withAnimation { music.selectedRaga = raga } } label: {
                        HStack(alignment: .top, spacing: Spacing.s) {
                            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                .foregroundColor(selected ? Theme.accent : Theme.textSecondary).padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: Spacing.xs) {
                                    Text(raga.name).font(AppFont.body.weight(.semibold)).foregroundColor(Theme.textPrimary)
                                    Text(raga.jati).font(AppFont.caption2).foregroundColor(Theme.textSecondary)
                                }
                                Text(raga.sargamLine).font(.caption.monospaced()).foregroundColor(Theme.accentDeep)
                                if let note = raga.note {
                                    Text(note).font(AppFont.caption2).foregroundColor(Theme.textSecondary)
                                }
                            }
                            Spacer()
                        }
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(PressableButtonStyle())
                    if raga.id != ragas.last?.id { Divider().background(Theme.separator) }
                }
            }
        }
    }
}
