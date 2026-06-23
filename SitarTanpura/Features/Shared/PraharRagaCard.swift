import SwiftUI

/// The bridge between the time-of-day skin and the music: the ragas whose traditional
/// *samay* is the current prahar. Tap one to load it across the whole app (tanpura drone,
/// tuner targets, notation palette all follow). This is what makes the prahar more than a
/// colour — it tells you what to practise *right now*.
struct PraharRagaCard: View {
    @EnvironmentObject private var music: MusicState
    let prahar: Prahar

    private var names: [String] {
        // Prefer ragas we actually ship (tappable); pad with the prahar's signature names.
        let shipped = RagaCatalog.ragas(for: prahar).map(\.name)
        let extras = prahar.ragas.filter { !shipped.contains($0) }
        return Array((shipped + extras).prefix(5))
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ragas for this prahar").font(AppFont.eyebrow)
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                    Text("\(prahar.devanagari) · \(prahar.english)")
                        .font(AppFont.caption2).foregroundColor(Theme.accent)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(names, id: \.self) { name in
                            ragaChip(name)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Text("Tap a raga to tune the whole app to it.")
                    .font(AppFont.caption2).foregroundColor(Theme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func ragaChip(_ name: String) -> some View {
        let raga = RagaCatalog.raga(named: name)
        let selected = music.selectedRaga.name == name
        let tappable = raga != nil
        Button {
            guard let raga else { return }
            Haptics.select()
            withAnimation(.easeInOut(duration: 0.25)) { music.selectedRaga = raga }
        } label: {
            Text(name)
                .font(AppFont.body.weight(.medium))
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(selected ? Theme.accent : Theme.surfaceMuted)
                .foregroundColor(selected ? Theme.onAccent
                                 : (tappable ? Theme.textPrimary : Theme.textSecondary))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(
                    selected ? Color.clear : (tappable ? Theme.accent.opacity(0.4) : Theme.hairline),
                    lineWidth: 1))
                .opacity(tappable ? 1 : 0.6)
                .shadow(color: selected ? Theme.accent.opacity(0.4) : .clear, radius: 10, y: 4)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!tappable)
    }
}
