import SwiftUI

struct TunerView: View {
    @EnvironmentObject private var tuner: TunerEngine
    @EnvironmentObject private var music: MusicState
    @State private var showSteps = false

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.m) {
                if let alert = tuner.driftAlert { driftBanner(alert) }
                needleCard.reveal(0)
                watchCard.reveal(1)
                gharanaCard.reveal(2)
                mainStringsCard.reveal(3)
                tarabCard.reveal(4)
                stepsCard.reveal(5)
            }
            .padding(Spacing.screen)
        }
        .screenBackground()
        .onDisappear { tuner.stopAllListening() }
    }

    private func driftBanner(_ alert: DriftAlert) -> some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.onAccent)
            VStack(alignment: .leading, spacing: 1) {
                Text("Out of tune").font(AppFont.body.weight(.semibold)).foregroundColor(Theme.onAccent)
                Text("\(alert.swaraLabel) is \(abs(Int(alert.cents.rounded())))¢ \(alert.direction)")
                    .font(AppFont.caption).foregroundColor(Theme.onAccent.opacity(0.85))
            }
            Spacer()
            Button { tuner.dismissDriftAlert() } label: {
                Image(systemName: "xmark.circle.fill").foregroundColor(Theme.onAccent.opacity(0.8))
            }
        }
        .padding(Spacing.m)
        .background(Theme.sharp)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var needleCard: some View {
        Card {
            VStack(spacing: Spacing.m) {
                TunerNeedleView(reading: tuner.reading, tolerance: tuner.tolerance)
                Button {
                    tuner.setGuidedListening(!tuner.guidedListening)
                } label: {
                    Label(tuner.guidedListening ? "Stop" : "Listen",
                          systemImage: tuner.guidedListening ? "stop.fill" : "mic.fill")
                        .font(AppFont.headline)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(tuner.guidedListening ? Theme.sharp : Theme.accent)
                        .foregroundColor(Theme.onAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(PressableButtonStyle())
                if tuner.isListening && !tuner.usingHeadphones {
                    Label("Headphones give the most accurate reading.", systemImage: "headphones")
                        .font(AppFont.caption2).foregroundColor(Theme.textSecondary)
                }
            }
        }
    }

    private var watchCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Label("Tune Watch", systemImage: "bell.badge")
                            .font(AppFont.headline).foregroundColor(Theme.textPrimary)
                        Text("Alerts when a string drifts while you play.")
                            .font(AppFont.caption).foregroundColor(Theme.textSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { tuner.watchEnabled }, set: { _ in tuner.toggleWatch() }))
                        .labelsHidden().tint(Theme.accent)
                }
                if tuner.watchEnabled {
                    HStack {
                        Text("Sensitivity").font(AppFont.caption).foregroundColor(Theme.textSecondary)
                        Slider(value: $tuner.driftThreshold, in: 8...30, step: 1).tint(Theme.accent)
                        Text("\(Int(tuner.driftThreshold))¢").font(AppFont.caption.monospacedDigit())
                            .foregroundColor(Theme.textSecondary)
                    }
                }
            }
        }
    }

    private var gharanaCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Tuning style").font(AppFont.section).foregroundColor(Theme.textPrimary)
                Picker("Gharana", selection: $tuner.gharana) {
                    ForEach(Gharana.allCases) { g in Text(g == .maihar ? "Maihar" : "Imdadkhani").tag(g) }
                }
                .pickerStyle(.segmented)
                Text(tuner.gharana.subtitle).font(AppFont.caption).foregroundColor(Theme.textSecondary)
                Stepper(value: $tuner.tarabCount, in: 9...13) {
                    Text("\(tuner.tarabCount) sympathetic (tarab) strings")
                        .font(AppFont.body).foregroundColor(Theme.textPrimary)
                }
            }
        }
    }

    private var mainStringsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Main strings").font(AppFont.section).foregroundColor(Theme.textPrimary)
                ForEach(tuner.mainStrings) { string in
                    stringRow(string)
                    if string.id != tuner.mainStrings.last?.id {
                        Divider().background(Theme.separator)
                    }
                }
            }
        }
    }

    private func stringRow(_ string: SitarString) -> some View {
        let selected = tuner.selectedStringID == string.id
        let live = tuner.isListening && tuner.detectedStringID == string.id
        let highlight = selected || live
        let playing = tuner.isPlayingReference && selected
        return HStack(spacing: Spacing.s) {
            // live "you're playing this" dot
            Circle()
                .fill(live ? Theme.inTune : Color.clear)
                .frame(width: 7, height: 7)
                .opacity(live ? 1 : 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(string.roleLabel).font(AppFont.body.weight(.medium))
                    .foregroundColor(highlight ? Theme.accent : Theme.textPrimary)
                Text("\(string.swaraLabel) · \(tuner.frequency(for: string), specifier: "%.1f") Hz")
                    .font(AppFont.caption.monospacedDigit()).foregroundColor(Theme.textSecondary)
            }
            Spacer()
            Button { tuner.toggleReference(for: string) } label: {
                Image(systemName: playing ? "speaker.wave.2.circle.fill" : "play.circle")
                    .font(.title2).foregroundColor(playing ? Theme.accent : Theme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { tuner.selectString(string) }
        .animation(.easeInOut(duration: 0.2), value: highlight)
    }

    private var tarabCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    Text("Tarab · \(music.selectedRaga.name)").font(AppFont.section).foregroundColor(Theme.textPrimary)
                    Spacer()
                    Text("low → high").font(AppFont.caption2).foregroundColor(Theme.textSecondary)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 4), spacing: Spacing.s) {
                    ForEach(tuner.tarabStrings) { string in
                        Button { tuner.toggleReference(for: string) } label: {
                            VStack(spacing: 1) {
                                Text(string.swaraLabel).font(.system(.subheadline, design: .rounded).weight(.semibold))
                                Text("\(tuner.frequency(for: string), specifier: "%.0f")")
                                    .font(AppFont.caption2.monospacedDigit())
                                    .foregroundColor(tuner.selectedStringID == string.id ? Theme.onAccent.opacity(0.85) : Theme.textSecondary)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(tuner.selectedStringID == string.id ? Theme.accent : Theme.surfaceMuted)
                            .foregroundColor(tuner.selectedStringID == string.id ? Theme.onAccent : Theme.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
            }
        }
    }

    private var stepsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Button { withAnimation { showSteps.toggle() } } label: {
                    HStack {
                        Label("Guided tuning order", systemImage: "list.number")
                            .font(AppFont.headline).foregroundColor(Theme.textPrimary)
                        Spacer()
                        Image(systemName: showSteps ? "chevron.up" : "chevron.down").foregroundColor(Theme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                if showSteps {
                    ForEach(Array(tuner.tuningSteps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: Spacing.s) {
                            Text("\(idx + 1)").font(.caption.weight(.bold)).foregroundColor(Theme.onAccent)
                                .frame(width: 20, height: 20).background(Theme.accent).clipShape(Circle())
                            Text(step).font(AppFont.caption).foregroundColor(Theme.textSecondary)
                        }
                    }
                }
            }
        }
    }
}
