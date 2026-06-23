import Foundation

/// The drone (first-string) note of the tanpura.
///
/// On a real tanpura the drone string sits in the *mandra* (lower) register, a fourth or
/// fifth below the madhya-Sa pair — not above it. So Pa is the mandra Pa at -5 semitones
/// from madhya Sa, Ma is the mandra Ma at -7, etc. This register placement is what gives
/// the tanpura its characteristic low pull against the Sa strings.
enum DroneNote: String, CaseIterable, Identifiable {
    case pa
    case ma
    case shuddhNi
    case komalNi
    case dha

    var id: String { rawValue }

    /// Semitone offset of the drone string from madhya Sa (always in the lower octave).
    var offset: Int {
        switch self {
        case .pa: return -5        // mandra Pa  (a 4th below madhya Sa)
        case .ma: return -7        // mandra Ma  (a 5th below madhya Sa)
        case .shuddhNi: return -1  // mandra shuddh Ni (just below Sa)
        case .komalNi: return -2   // mandra komal Ni
        case .dha: return -3       // mandra Dha
        }
    }

    var label: String {
        switch self {
        case .pa: return "Pa"
        case .ma: return "Ma"
        case .shuddhNi: return "Ni"
        case .komalNi: return "ni"
        case .dha: return "Dha"
        }
    }

    var subtitle: String {
        switch self {
        case .pa: return "Pancham · most ragas"
        case .ma: return "Madhyam · Pa-less ragas (Malkauns, Bageshri)"
        case .shuddhNi: return "Nishad · Kirana / Marwa-type"
        case .komalNi: return "Komal Ni"
        case .dha: return "Dhaivat · Marwa alternative"
        }
    }
}

/// A single sounding string of the tanpura, as a semitone offset from madhya Sa plus a
/// relative loudness and decay character.
struct TanpuraVoice: Identifiable, Hashable {
    let id = UUID()
    let offset: Int
    let role: Role
    /// Relative amplitude (0...1).
    let gain: Float
    /// Decay time (T60, seconds). The kharaj rings noticeably longer.
    let decay: Float

    enum Role: String { case drone, sa, kharaj, secondary }

    var label: String { Saptak.decoratedSargam(forOffset: offset) }
}

/// Full configuration of the tanpura instrument.
struct TanpuraConfig: Equatable {
    var droneNote: DroneNote = .pa
    /// 4 (Pa-sa-sa-Sa) or 5 (Pa-Ni-sa-sa-Sa) strings.
    var stringCount: Int = 4
    /// The extra drone-register voice used by the 5-string layout.
    var secondaryDrone: DroneNote = .shuddhNi

    /// Build the ordered list of sounding voices (pluck order: drone → mids → kharaj).
    func voices() -> [TanpuraVoice] {
        var result: [TanpuraVoice] = []
        result.append(TanpuraVoice(offset: droneNote.offset, role: .drone, gain: 0.95, decay: 7.0))
        if stringCount >= 5 {
            result.append(TanpuraVoice(offset: secondaryDrone.offset, role: .secondary, gain: 0.7, decay: 6.5))
        }
        result.append(TanpuraVoice(offset: 0, role: .sa, gain: 1.0, decay: 6.0))
        result.append(TanpuraVoice(offset: 0, role: .sa, gain: 0.9, decay: 6.0))
        result.append(TanpuraVoice(offset: -12, role: .kharaj, gain: 1.0, decay: 10.0))
        return result
    }

    /// Human-readable tuning pattern, e.g. "Pa · sa · sa · Sa".
    var patternLabel: String {
        voices().map { $0.label }.joined(separator: " · ")
    }
}

/// Timbre presets that bias the synthesis toward a register/voice character.
enum TanpuraTimbre: String, CaseIterable, Identifiable {
    case sitar
    case male
    case female

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sitar: return "Sitar"
        case .male: return "Male"
        case .female: return "Female"
        }
    }

    /// Suggested madhya-Sa chromatic + octave for this preset (C = 0).
    var suggestedSa: (chromatic: Int, octave: Int) {
        switch self {
        case .sitar:  return (1, 3) // C#3 — Ravi Shankar convention
        case .male:   return (1, 3) // C#3
        case .female: return (8, 3) // G#3
        }
    }

    /// Baseline jiva/brightness (0...1).
    var defaultBrightness: Double {
        switch self {
        case .sitar: return 0.62
        case .male: return 0.5
        case .female: return 0.55
        }
    }
}
