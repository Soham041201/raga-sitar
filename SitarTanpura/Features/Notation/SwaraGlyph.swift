import SwiftUI

/// Renders a swara in **Bhatkhande notation**, English (S R G M P D N) or Devanagari
/// (सा रे ग म प ध नि), with drawn marks — komal = underline, tivra = line above, octave =
/// dot(s) below (mandra) or above (taar). Marks are drawn `Shape`s, not stacked combining
/// diacritics, which render unreliably when two stack on the same side.
struct SwaraGlyph: View {
    let offset: Int
    var size: CGFloat = 22
    var color: Color = Theme.textPrimary
    var script: NotationScript = .english

    private static let roman = ["S", "R", "R", "G", "G", "M", "M", "P", "D", "D", "N", "N"]
    private static let deva  = ["सा", "रे", "रे", "ग", "ग", "म", "म", "प", "ध", "ध", "नि", "नि"]

    private var pc: Int { ((offset % 12) + 12) % 12 }
    private var octave: Int { Int(floor(Double(offset) / 12.0)) }
    private var isKomal: Bool { pc == 1 || pc == 3 || pc == 8 || pc == 10 }
    private var isTivra: Bool { pc == 6 }
    private var dotCount: Int { min(abs(octave), 2) }
    private var deva: Bool { script == .devanagari }
    private var text: String { deva ? Self.deva[pc] : Self.roman[pc] }

    var body: some View {
        let line = max(1.3, size * 0.07)
        let dot = size * 0.15
        let aboveBase = (deva ? 0.70 : 0.58) * size
        let belowBase = (deva ? 0.58 : 0.50) * size
        ZStack {
            Text(text)
                .font(.system(size: deva ? size * 0.86 : size, weight: .semibold, design: .rounded))
                .foregroundColor(color)
                .fixedSize()

            if isTivra {
                Rectangle().fill(color)
                    .frame(width: line, height: size * 0.30)
                    .offset(y: -aboveBase)
            }
            if isKomal {
                Capsule().fill(color)
                    .frame(width: size * 0.46, height: line)
                    .offset(y: belowBase - size * 0.06)
            }
            if dotCount > 0 {
                HStack(spacing: dot * 0.8) {
                    ForEach(0..<dotCount, id: \.self) { _ in
                        Circle().fill(color).frame(width: dot, height: dot)
                    }
                }
                .offset(y: octave > 0
                        ? -(aboveBase + (isTivra ? size * 0.34 : 0))
                        :  (belowBase + (isKomal ? size * 0.22 : 0)))
            }
        }
        .frame(width: size * 1.35, height: size * 2.0)
    }
}

/// A whole matra (beat): one note plain, several notes side-by-side with a tie beneath, or a
/// dash for hold/rest.
struct MatraGlyph: View {
    let token: Token
    var size: CGFloat = 22
    var color: Color = Theme.textPrimary
    var script: NotationScript = .english

    var body: some View {
        switch token {
        case .hold, .rest:
            Text("\u{2013}")
                .font(.system(size: size, weight: .medium, design: .rounded))
                .foregroundColor(color.opacity(0.6))
                .frame(width: size * 1.35, height: size * 2.0)
        case .swaras(let notes):
            if notes.count <= 1 {
                SwaraGlyph(offset: notes.first?.offset ?? 0, size: size, color: color, script: script)
            } else {
                VStack(spacing: 1) {
                    HStack(spacing: 0) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, n in
                            SwaraGlyph(offset: n.offset, size: size * 0.78, color: color, script: script)
                        }
                    }
                    Capsule().fill(color.opacity(0.5))
                        .frame(height: max(1.2, size * 0.06))
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, size * 0.1)
                }
            }
        }
    }
}

/// A big, tappable input tile for one in-raga swara (shows the glyph at the current register).
struct SwaraTile: View {
    let offset: Int
    var script: NotationScript = .english
    var height: CGFloat = 60
    let action: () -> Void

    private var isSa: Bool { (((offset % 12) + 12) % 12) == 0 }

    var body: some View {
        Button(action: action) {
            SwaraGlyph(offset: offset, size: height * 0.5,
                       color: isSa ? Theme.accentDeep : Theme.textPrimary, script: script)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(isSa ? Theme.accent.opacity(0.14) : Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(isSa ? Theme.accentSoft : Theme.separator, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
        }
        .buttonStyle(PressableButtonStyle())
    }
}
