import SwiftUI

struct TanpuraView: View {
    @EnvironmentObject private var tanpura: TanpuraEngine
    @EnvironmentObject private var host: AudioEngineHost
    @EnvironmentObject private var music: MusicState
    @EnvironmentObject private var prahar: PraharClock

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.m) {
                hero.reveal(0)
                PraharRagaCard(prahar: prahar.current).reveal(1)
                modeCard.reveal(2)
                if tanpura.mode == .acoustic {
                    acousticCard.reveal(3)
                } else {
                    droneCard.reveal(3)
                    voicesCard.reveal(4)
                    toneCard.reveal(5)
                }
                volumeCard.reveal(6)
            }
            .padding(Spacing.screen)
        }
        .screenBackground()
    }

    private var hero: some View {
        VStack(spacing: Spacing.s) {
            BreathingPlayButton(isPlaying: tanpura.isPlaying) { tanpura.toggle() }
            Text(playSubtitle)
                .font(AppFont.caption).foregroundColor(Theme.textSecondary)
                .animation(.easeInOut, value: tanpura.isPlaying)
        }
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.s)
    }

    private var playSubtitle: String {
        guard tanpura.isPlaying else { return "Tap to begin" }
        return tanpura.mode == .acoustic
            ? "\(music.saNoteName) · acoustic tanpura"
            : "\(music.saNoteName) · \(tanpura.config.patternLabel)"
    }

    private var modeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Sound").font(AppFont.section).foregroundColor(Theme.textPrimary)
                Picker("Mode", selection: $tanpura.mode) {
                    ForEach(TanpuraMode.allCases) { m in Text(m.label).tag(m) }
                }
                .pickerStyle(.segmented)
                Text(tanpura.mode == .acoustic
                     ? "A real recorded tanpura, pitched to your Sa."
                     : "In-app synthesis — change drone note, jiva and strings.")
                    .font(AppFont.caption).foregroundColor(Theme.textSecondary)
                if tanpura.autoDrone {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars").font(.caption2)
                        Text("\(music.selectedRaga.name): \(music.selectedRaga.profile.blurb)")
                    }
                    .font(AppFont.caption2).foregroundColor(Theme.accent)
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: Acoustic

    private var acousticCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Drone").font(AppFont.section).foregroundColor(Theme.textPrimary)
                Picker("Drone", selection: $tanpura.acousticDrone) {
                    Text("Pa").tag(SampledTanpura.Tuning.saPa)
                    Text("Ma").tag(SampledTanpura.Tuning.saMa)
                }
                .pickerStyle(.segmented)
                slider(title: "Tempo", value: $tanpura.tempo)
                Text("Recordings · George Howlett, ragajunglism.org")
                    .font(AppFont.caption2).foregroundColor(Theme.textSecondary)
            }
        }
    }

    // MARK: Synth

    private var droneCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    Text("Drone string").font(AppFont.section).foregroundColor(Theme.textPrimary)
                    Spacer()
                    Toggle("Auto", isOn: $tanpura.autoDrone).labelsHidden().tint(Theme.accent)
                    Text("Auto").font(AppFont.caption).foregroundColor(Theme.textSecondary)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 5), spacing: Spacing.s) {
                    ForEach(DroneNote.allCases) { note in
                        Button {
                            tanpura.autoDrone = false
                            tanpura.config.droneNote = note
                        } label: {
                            Text(note.label)
                                .font(.system(.headline, design: .rounded))
                                .calmChip(selected: tanpura.config.droneNote == note)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                Text(tanpura.config.droneNote.subtitle)
                    .font(AppFont.caption2).foregroundColor(Theme.textSecondary)
            }
        }
    }

    private var voicesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Strings").font(AppFont.section).foregroundColor(Theme.textPrimary)
                Picker("Strings", selection: $tanpura.config.stringCount) {
                    Text("4").tag(4); Text("5").tag(5)
                }
                .pickerStyle(.segmented)
                if tanpura.config.stringCount >= 5 {
                    Picker("Second", selection: $tanpura.config.secondaryDrone) {
                        Text("Ni").tag(DroneNote.shuddhNi)
                        Text("ni").tag(DroneNote.komalNi)
                        Text("Dha").tag(DroneNote.dha)
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    private var toneCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Tone").font(AppFont.section).foregroundColor(Theme.textPrimary)
                Picker("Timbre", selection: Binding(get: { tanpura.timbre }, set: { tanpura.applyTimbre($0) })) {
                    ForEach(TanpuraTimbre.allCases) { t in Text(t.label).tag(t) }
                }
                .pickerStyle(.segmented)
                slider(title: "Jiva (brightness)", value: $tanpura.brightness)
                slider(title: "Tempo", value: $tanpura.tempo)
            }
        }
    }

    private var volumeCard: some View {
        Card {
            HStack(spacing: Spacing.m) {
                Image(systemName: "speaker.fill").foregroundColor(Theme.textSecondary).font(.footnote)
                Slider(value: $host.masterVolume, in: 0...1).tint(Theme.accent)
                Image(systemName: "speaker.wave.3.fill").foregroundColor(Theme.textSecondary).font(.footnote)
            }
        }
    }

    private func slider(title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(AppFont.caption).foregroundColor(Theme.textSecondary)
            Slider(value: value, in: 0...1).tint(Theme.accent)
        }
    }
}
