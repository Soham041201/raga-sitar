import SwiftUI

struct SwarmandalView: View {
    @EnvironmentObject private var swarmandal: SwarmandalController
    @EnvironmentObject private var music: MusicState
    @State private var lastIndex: Int? = nil
    @State private var plucks: [Int: Date] = [:]   // stringID → last pluck time (for the ripple)

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.m) {
                infoCard
                strumSurface
                strumButtons
                sizeCard
            }
            .padding(Spacing.screen)
        }
        .screenBackground()
    }

    private var infoCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Swarmandal · \(music.selectedRaga.name)")
                    .font(AppFont.headline).foregroundColor(Theme.textPrimary)
                Text("Glide across the strings — only \(music.selectedRaga.name)'s swaras are here, so every sweep stays in the raga.")
                    .font(AppFont.caption).foregroundColor(Theme.textSecondary)
            }
        }
    }

    private var strumSurface: some View {
        GeometryReader { geo in
            let count = max(swarmandal.strings.count, 1)
            let spacing = geo.size.width / CGFloat(count)
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let now = timeline.date
                    for s in swarmandal.strings {
                        let x = (CGFloat(s.id) + 0.5) * spacing
                        var width: CGFloat = s.isSa ? 2.4 : 1.1
                        var glow: Double = 0
                        if let t = plucks[s.id] {
                            let age = now.timeIntervalSince(t)
                            if age >= 0, age < 0.5 { glow = 1 - age / 0.5; width += 4 * glow }
                        }
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: 14))
                        path.addLine(to: CGPoint(x: x, y: size.height - 28))
                        let base = s.isSa ? Theme.accentSoft : Theme.stringColor
                        context.stroke(path, with: .color(base), lineWidth: width)
                        if glow > 0.01 {
                            context.stroke(path, with: .color(Theme.accent.opacity(glow)), lineWidth: width)
                        }
                        if s.isSa {
                            context.draw(Text(s.label).font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.accent),
                                at: CGPoint(x: x, y: size.height - 12))
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(            // beat the enclosing ScrollView for the strum
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let idx = min(max(Int(value.location.x / spacing), 0), count - 1)
                        handleCross(to: idx, count: count)
                    }
                    .onEnded { _ in lastIndex = nil }
            )
        }
        .frame(height: 340)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 18, y: 8)
    }

    private func handleCross(to idx: Int, count: Int) {
        let clamped = min(max(idx, 0), count - 1)
        guard clamped < swarmandal.strings.count else { return }
        if let last = lastIndex {
            if clamped == last { return }
            let step = clamped > last ? 1 : -1
            var i = last + step
            while i != clamped + step {
                if i >= 0 && i < swarmandal.strings.count { fire(i) }
                i += step
            }
        } else {
            fire(clamped)
        }
        lastIndex = clamped
    }

    private func fire(_ id: Int) {
        swarmandal.pluck(stringID: id)
        plucks[id] = Date()
    }

    private var strumButtons: some View {
        HStack(spacing: Spacing.s) {
            strumButton("Strum up", "arrow.up") {
                swarmandal.strum(from: 0, to: swarmandal.strings.count - 1)
            }
            strumButton("Strum down", "arrow.down") {
                swarmandal.strum(from: swarmandal.strings.count - 1, to: 0)
            }
        }
    }

    private func strumButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(AppFont.body.weight(.medium))
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Theme.surfaceMuted)
                .foregroundColor(Theme.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var sizeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Strings").font(AppFont.headline).foregroundColor(Theme.textPrimary)
                Picker("Count", selection: $swarmandal.stringCount) {
                    Text("21").tag(21); Text("36").tag(36)
                }
                .pickerStyle(.segmented)
                Text("\(swarmandal.strings.count) strings · mandra to taar")
                    .font(AppFont.caption).foregroundColor(Theme.textSecondary)
            }
        }
    }
}
