import SwiftUI

struct AlankarView: View {
    @EnvironmentObject private var alankar: AlankarEngine
    @EnvironmentObject private var tanpura: TanpuraEngine
    @EnvironmentObject private var music: MusicState

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.m) {
                headerCard.reveal(0)
                sequenceCard.reveal(1)
                controlsCard.reveal(2)
                patternCard.reveal(3)
            }
            .padding(Spacing.screen)
        }
        .screenBackground()
        .onDisappear { alankar.stop() }
    }

    private var headerCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Riyaz · \(music.selectedRaga.name)")
                    .font(AppFont.title).foregroundColor(Theme.textPrimary)
                Text(alankar.selected.detail)
                    .font(AppFont.caption).foregroundColor(Theme.textSecondary)
            }
        }
    }

    private var sequenceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(alankar.selected.name).font(AppFont.section).foregroundColor(Theme.textPrimary)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Spacing.xs) {
                            ForEach(alankar.sequence) { note in
                                let active = note.id == alankar.currentStep
                                Text(note.label)
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .frame(minWidth: 36)
                                    .padding(.vertical, 8).padding(.horizontal, 4)
                                    .background(active ? Theme.accent : Theme.surfaceMuted)
                                    .foregroundColor(active ? Theme.onAccent : Theme.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .scaleEffect(active ? 1.12 : 1)
                                    .animation(.spring(response: 0.25, dampingFraction: 0.6), value: alankar.currentStep)
                                    .id(note.id)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onChange(of: alankar.currentStep) { step in
                        guard step >= 0, step < alankar.sequence.count else { return }
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(step, anchor: .center) }
                    }
                }
            }
        }
    }

    private var controlsCard: some View {
        Card {
            VStack(spacing: Spacing.m) {
                HStack(spacing: Spacing.m) {
                    BreathingPlayButton(isPlaying: alankar.isPlaying, size: 64) { alankar.toggle() }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("Tempo").font(AppFont.caption).foregroundColor(Theme.textSecondary)
                        Slider(value: $alankar.tempo, in: 0...1).tint(Theme.accent)
                    }
                }
                Toggle(isOn: $alankar.loop) {
                    Label("Loop", systemImage: "repeat").font(AppFont.body).foregroundColor(Theme.textPrimary)
                }.tint(Theme.accent)
                Toggle(isOn: Binding(get: { tanpura.isPlaying }, set: { $0 ? tanpura.start() : tanpura.stop() })) {
                    Label("Tanpura drone", systemImage: "waveform").font(AppFont.body).foregroundColor(Theme.textPrimary)
                }.tint(Theme.accent)
                Stepper(value: $alankar.octaves, in: 1...3) {
                    Text("\(alankar.octaves) octave\(alankar.octaves > 1 ? "s" : "")")
                        .font(AppFont.body).foregroundColor(Theme.textPrimary)
                }
            }
        }
    }

    private var patternCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Alankar").font(AppFont.section).foregroundColor(Theme.textPrimary)
                ForEach(Alankar.Difficulty.allCases) { level in
                    let items = AlankarCatalog.all.filter { $0.difficulty == level }
                    if !items.isEmpty {
                        Text(level.label)
                            .font(AppFont.eyebrow)
                            .foregroundColor(Theme.accentSoft)
                        ForEach(items) { item in
                            let selected = item.id == alankar.selected.id
                            Button { withAnimation { alankar.selected = item } } label: {
                                HStack(spacing: Spacing.s) {
                                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                        .foregroundColor(selected ? Theme.accent : Theme.textSecondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.name).font(AppFont.body.weight(.medium)).foregroundColor(Theme.textPrimary)
                                        Text(item.detail).font(AppFont.caption2).foregroundColor(Theme.textSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                    }
                }
            }
        }
    }
}
