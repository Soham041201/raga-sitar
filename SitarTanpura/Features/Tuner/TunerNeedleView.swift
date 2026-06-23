import SwiftUI

/// Analog-style cents needle. Maps -50…+50 cents to a -60°…+60° sweep.
struct TunerNeedleView: View {
    let reading: TunerReading
    let tolerance: Double

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                dial
                needle
            }
            .frame(height: 170)

            readout
        }
    }

    private var tintColor: Color {
        guard reading.hasSignal else { return Theme.textSecondary }
        if reading.inTune { return Theme.inTune }
        return reading.cents > 0 ? Theme.sharp : Theme.flat
    }

    private var dial: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height - 6)
            let radius = min(size.width / 2, size.height) - 16

            // Arc ticks every 10 cents.
            for c in stride(from: -50, through: 50, by: 10) {
                let angle = angleFor(cents: Double(c))
                let inner = radius - (c % 50 == 0 ? 18 : 10)
                let p1 = point(center: center, radius: inner, angleDeg: angle)
                let p2 = point(center: center, radius: radius, angleDeg: angle)
                var path = Path()
                path.move(to: p1); path.addLine(to: p2)
                let isZero = c == 0
                context.stroke(path,
                               with: .color(isZero ? Theme.inTune : Theme.textSecondary.opacity(0.6)),
                               lineWidth: isZero ? 3 : 1.5)
            }

            // Green in-tune zone arc.
            let zoneStart = angleFor(cents: -tolerance)
            let zoneEnd = angleFor(cents: tolerance)
            var arc = Path()
            arc.addArc(center: center, radius: radius - 2,
                       startAngle: .degrees(zoneStart - 90),
                       endAngle: .degrees(zoneEnd - 90),
                       clockwise: false)
            context.stroke(arc, with: .color(Theme.inTune.opacity(0.5)), lineWidth: 4)
        }
    }

    private var needle: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height - 6)
            let radius = min(geo.size.width / 2, geo.size.height) - 28
            let angle = reading.hasSignal ? angleFor(cents: reading.cents) : 0
            Path { p in
                p.move(to: center)
                p.addLine(to: point(center: center, radius: radius, angleDeg: angle))
            }
            .stroke(tintColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: reading.cents)

            Circle()
                .fill(tintColor)
                .frame(width: 14, height: 14)
                .position(center)
        }
    }

    private var readout: some View {
        VStack(spacing: 2) {
            // Which string is being tuned (auto-detected or selected) — removes swara ambiguity.
            Text(reading.hasSignal && !reading.roleLabel.isEmpty ? reading.roleLabel : " ")
                .font(AppFont.eyebrow).foregroundColor(Theme.accent)
                .opacity(reading.roleLabel.isEmpty ? 0 : 1)
            Text(reading.hasSignal ? reading.swaraLabel : "—")
                .font(.system(size: 44, weight: .bold, design: .serif))
                .foregroundColor(tintColor)
                .contentTransition(.numericText())
            HStack(spacing: 10) {
                Text(reading.hasSignal ? reading.noteName : "play a string")
                    .font(.subheadline).foregroundColor(Theme.textSecondary)
                if reading.hasSignal {
                    Text(centsString)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundColor(tintColor)
                }
            }
        }
    }

    private var centsString: String {
        let v = Int(reading.cents.rounded())
        if v == 0 { return "in tune" }
        // Beyond the dial range, nudge the player to keep going.
        if v > 50 { return "▲ +\(v)\u{00A2} — too sharp" }
        if v < -50 { return "▼ \(v)\u{00A2} — too flat" }
        return v > 0 ? "+\(v)\u{00A2}" : "\(v)\u{00A2}"
    }

    // -50 cents -> -60°, +50 cents -> +60°. 0° = straight up.
    private func angleFor(cents: Double) -> Double {
        let clamped = max(-50, min(50, cents))
        return clamped / 50.0 * 60.0
    }

    private func point(center: CGPoint, radius: CGFloat, angleDeg: Double) -> CGPoint {
        let rad = (angleDeg - 90) * .pi / 180
        return CGPoint(x: center.x + radius * cos(rad), y: center.y + radius * sin(rad))
    }
}
