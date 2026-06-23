import Foundation

/// How target pitches are derived.
///
/// Hindustani intonation is just-intonation–derived (Sa–Pa is a pure 3:2 fifth, etc.),
/// so JUST INTONATION is the default for the tuner and the synthesised drone. A 12-TET
/// mode is offered for players cross-tuning against a harmonium or keyboard.
enum TuningMode: String, CaseIterable, Identifiable {
    case justIntonation
    case equalTemperament

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .justIntonation: return "Just"
        case .equalTemperament: return "12-TET"
        }
    }

    var description: String {
        switch self {
        case .justIntonation: return "Just Intonation (pure ratios, traditional)"
        case .equalTemperament: return "Equal Temperament (matches a keyboard)"
        }
    }
}

/// Pitch math. All "offset" arguments are semitone offsets from *madhya* Sa
/// (Sa of the middle octave). Offsets may be negative (lower octaves) or > 11 (higher).
enum Tuning {

    /// Cents above Sa for each pitch class (0...11) in 5-limit just intonation.
    /// Verified ratios:
    ///  Sa 1:1, komal-re 16:15, Re 9:8, komal-ga 6:5, Ga 5:4, ma 4:3, tivra-Ma 45:32,
    ///  Pa 3:2, komal-dha 8:5, Dha 5:3, komal-ni 9:5, Ni 15:8.
    static let justCents: [Double] = [
        0.0,        // Sa        1:1
        111.731,    // komal re  16:15
        203.910,    // Re        9:8
        315.641,    // komal ga  6:5
        386.314,    // Ga        5:4
        498.045,    // ma        4:3
        590.224,    // tivra Ma  45:32
        701.955,    // Pa        3:2
        813.686,    // komal dha 8:5
        884.359,    // Dha       5:3
        1017.596,   // komal ni  9:5
        1088.269    // Ni        15:8
    ]

    /// Cents above Sa for a pitch class under the given tuning mode.
    static func cents(pitchClass pc: Int, mode: TuningMode) -> Double {
        let p = ((pc % 12) + 12) % 12
        switch mode {
        case .justIntonation: return justCents[p]
        case .equalTemperament: return Double(p) * 100.0
        }
    }

    /// Absolute frequency (Hz) of a semitone offset from a given madhya-Sa frequency.
    static func frequency(saHz: Double, offset: Int, mode: TuningMode) -> Double {
        let octave = Int(floor(Double(offset) / 12.0))
        let pc = offset - octave * 12
        let centsWithinOctave = cents(pitchClass: pc, mode: mode)
        let totalCents = Double(octave) * 1200.0 + centsWithinOctave
        return saHz * pow(2.0, totalCents / 1200.0)
    }

    /// Frequency for an explicit (pitchClass, octaveOffset) pair.
    static func frequency(saHz: Double, pitchClass pc: Int, octave: Int, mode: TuningMode) -> Double {
        frequency(saHz: saHz, offset: pc + 12 * octave, mode: mode)
    }

    /// Signed cents deviation of `freq` from `target` (positive = sharp).
    static func centsDeviation(freq: Double, target: Double) -> Double {
        guard freq > 0, target > 0 else { return 0 }
        return 1200.0 * log2(freq / target)
    }

    /// MIDI-style frequency for a chromatic note name + octave (A4 = 440 Hz).
    /// `chromatic` is 0 = C ... 11 = B; `octave` is the scientific-pitch octave.
    static func equalTemperedFrequency(chromatic: Int, octave: Int, a4: Double = 440.0) -> Double {
        let midi = (octave + 1) * 12 + chromatic
        return a4 * pow(2.0, Double(midi - 69) / 12.0)
    }

    /// Decompose an absolute frequency into the nearest swara relative to Sa.
    /// Returns the pitch class (0...11), the signed cents deviation from that swara's
    /// just/ET target, and the octave offset from madhya Sa.
    static func nearestSwara(freq: Double, saHz: Double, mode: TuningMode)
        -> (pitchClass: Int, octave: Int, cents: Double)
    {
        guard freq > 0, saHz > 0 else { return (0, 0, 0) }
        let semitonesFromSa = 12.0 * log2(freq / saHz)
        let nearestOffset = Int((semitonesFromSa).rounded())
        let octave = Int(floor(Double(nearestOffset) / 12.0))
        let pc = nearestOffset - octave * 12
        let target = frequency(saHz: saHz, offset: nearestOffset, mode: mode)
        let cents = centsDeviation(freq: freq, target: target)
        return (pc, octave, cents)
    }
}
