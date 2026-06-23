import Foundation
import Combine

/// The single source of truth shared by the tanpura, swarmandal and tuner.
///
/// One Sa (tonic) and one raga drive everything: the tanpura's suggested drone note,
/// the swarmandal's string layout, and the sitar tuner's sympathetic-string targets.
@MainActor
final class MusicState: ObservableObject {

    /// Frequency (Hz) of madhya Sa — the performer's tonic.
    @Published private(set) var saFrequency: Double

    /// Chromatic pitch class of Sa (0 = C ... 11 = B) for naming/display.
    @Published private(set) var saChromatic: Int

    /// Scientific-pitch octave of Sa for naming/display.
    @Published private(set) var saOctave: Int

    /// Fine offset in cents applied on top of the named note (-50...+50).
    @Published private(set) var saFineCents: Double

    @Published var selectedRaga: Raga
    @Published var tuningMode: TuningMode

    init() {
        // Default: sitar Sa = C#3 (Ravi Shankar convention).
        let chromatic = 1, octave = 3
        self.saChromatic = chromatic
        self.saOctave = octave
        self.saFineCents = 0
        self.saFrequency = Tuning.equalTemperedFrequency(chromatic: chromatic, octave: octave)
        self.selectedRaga = RagaCatalog.defaultRaga
        self.tuningMode = .justIntonation
    }

    /// Display name of Sa, e.g. "C#3" or "C#3 +6¢".
    var saNoteName: String {
        let base = "\(WesternNote.name(saChromatic))\(saOctave)"
        if abs(saFineCents) >= 0.5 {
            let sign = saFineCents > 0 ? "+" : "\u{2212}"
            return "\(base) \(sign)\(Int(abs(saFineCents).rounded()))\u{00A2}"
        }
        return base
    }

    /// Set Sa from a named note (keeps any fine-cent offset).
    func setSa(chromatic: Int, octave: Int) {
        saChromatic = ((chromatic % 12) + 12) % 12
        saOctave = min(max(octave, 1), 5)
        recomputeFrequency()
    }

    /// Nudge the fine tuning in cents.
    func nudgeFineCents(_ delta: Double) {
        saFineCents = min(max(saFineCents + delta, -50), 50)
        recomputeFrequency()
    }

    func setFineCents(_ cents: Double) {
        saFineCents = min(max(cents, -50), 50)
        recomputeFrequency()
    }

    /// Set Sa directly by frequency, snapping the displayed note to the nearest chromatic
    /// pitch and storing the remainder as fine cents.
    func setSaFrequency(_ hz: Double) {
        let clamped = min(max(hz, 65.0), 880.0)
        let midi = 69.0 + 12.0 * log2(clamped / 440.0)
        let nearestMidi = Int(midi.rounded())
        saChromatic = ((nearestMidi % 12) + 12) % 12
        saOctave = nearestMidi / 12 - 1
        let nearestHz = Tuning.equalTemperedFrequency(chromatic: saChromatic, octave: saOctave)
        saFineCents = min(max(1200.0 * log2(clamped / nearestHz), -50), 50)
        saFrequency = clamped
    }

    private func recomputeFrequency() {
        let base = Tuning.equalTemperedFrequency(chromatic: saChromatic, octave: saOctave)
        saFrequency = base * pow(2.0, saFineCents / 1200.0)
    }

    /// Absolute frequency for a semitone offset from madhya Sa under the current mode.
    func frequency(forOffset offset: Int) -> Double {
        Tuning.frequency(saHz: saFrequency, offset: offset, mode: tuningMode)
    }
}
