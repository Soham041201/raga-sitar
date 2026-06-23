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

    private var cancellables = Set<AnyCancellable>()
    private enum K {
        static let chromatic = "music.sa.chromatic", octave = "music.sa.octave"
        static let fine = "music.sa.fineCents", raga = "music.raga", mode = "music.tuningMode"
    }

    init() {
        // Restore the player's last session, falling back to sitar Sa = C#3 (Ravi Shankar).
        let d = UserDefaults.standard
        let chromatic = ((( d.object(forKey: K.chromatic) as? Int ?? 1) % 12) + 12) % 12
        let octave = min(max(d.object(forKey: K.octave) as? Int ?? 3, 1), 5)
        let fine = min(max(d.object(forKey: K.fine) as? Double ?? 0, -50), 50)
        let base = Tuning.equalTemperedFrequency(chromatic: chromatic, octave: octave)
        self.saChromatic = chromatic
        self.saOctave = octave
        self.saFineCents = fine
        self.saFrequency = base * pow(2.0, fine / 1200.0)
        self.selectedRaga = RagaCatalog.raga(named: d.string(forKey: K.raga) ?? "") ?? RagaCatalog.defaultRaga
        self.tuningMode = TuningMode(rawValue: d.string(forKey: K.mode) ?? "") ?? .justIntonation

        // Persist on any change (drop each publisher's initial current-value emission).
        $saFrequency.dropFirst().sink { [weak self] _ in self?.persist() }.store(in: &cancellables)
        $selectedRaga.dropFirst().sink { [weak self] _ in self?.persist() }.store(in: &cancellables)
        $tuningMode.dropFirst().sink { [weak self] _ in self?.persist() }.store(in: &cancellables)
    }

    private func persist() {
        let d = UserDefaults.standard
        d.set(saChromatic, forKey: K.chromatic)
        d.set(saOctave, forKey: K.octave)
        d.set(saFineCents, forKey: K.fine)
        d.set(selectedRaga.name, forKey: K.raga)
        d.set(tuningMode.rawValue, forKey: K.mode)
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
