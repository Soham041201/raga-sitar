import Foundation

/// The twelve swaras of an octave, indexed 0...11 as semitone offsets from Sa.
///
/// Naming convention (Bhatkhande / standard Hindustani):
///   - Uppercase initial  -> shuddh (natural) form
///   - lowercase initial   -> komal (flat) form
///   - tivra is the *only* raised variant and applies to Ma alone.
///   - Sa (0) and Pa (7) are achal (immovable) — they have no komal/tivra variant.
///
/// This is the single source of truth for the semitone <-> swara mapping used by the
/// tanpura, swarmandal and tuner. Never store fixed Western note names for musical
/// content; always store a semitone offset and render an absolute frequency from the
/// user's chosen Sa.
enum Swara: Int, CaseIterable, Identifiable, Hashable {
    case sa = 0        // Sa
    case komalRe = 1   // re (komal Re)
    case re = 2        // Re
    case komalGa = 3   // ga (komal Ga)
    case ga = 4        // Ga
    case ma = 5        // ma (shuddh Ma)
    case tivraMa = 6   // Ma′ (tivra Ma)
    case pa = 7        // Pa
    case komalDha = 8  // dha (komal Dha)
    case dha = 9       // Dha
    case komalNi = 10  // ni (komal Ni)
    case ni = 11       // Ni

    var id: Int { rawValue }

    /// Pitch class (0...11) — identical to the raw value, exposed for clarity.
    var pitchClass: Int { rawValue }

    /// Construct the swara for an arbitrary semitone offset (may be negative or > 11).
    init(offset: Int) {
        let pc = ((offset % 12) + 12) % 12
        self = Swara(rawValue: pc) ?? .sa
    }

    var isKomal: Bool {
        switch self {
        case .komalRe, .komalGa, .komalDha, .komalNi: return true
        default: return false
        }
    }

    var isTivra: Bool { self == .tivraMa }

    /// Short sargam label. tivra Ma is marked with a prime ( ′ ).
    var sargam: String {
        switch self {
        case .sa: return "Sa"
        case .komalRe: return "re"
        case .re: return "Re"
        case .komalGa: return "ga"
        case .ga: return "Ga"
        case .ma: return "ma"
        case .tivraMa: return "Ma\u{2032}"
        case .pa: return "Pa"
        case .komalDha: return "dha"
        case .dha: return "Dha"
        case .komalNi: return "ni"
        case .ni: return "Ni"
        }
    }

    /// Spoken-style full name used in longer labels.
    var fullName: String {
        switch self {
        case .sa: return "Shadj (Sa)"
        case .komalRe: return "Komal Rishabh (re)"
        case .re: return "Rishabh (Re)"
        case .komalGa: return "Komal Gandhar (ga)"
        case .ga: return "Gandhar (Ga)"
        case .ma: return "Madhyam (ma)"
        case .tivraMa: return "Tivra Madhyam (Ma\u{2032})"
        case .pa: return "Pancham (Pa)"
        case .komalDha: return "Komal Dhaivat (dha)"
        case .dha: return "Dhaivat (Dha)"
        case .komalNi: return "Komal Nishad (ni)"
        case .ni: return "Nishad (Ni)"
        }
    }
}

/// Western chromatic note names, indexed 0 = C ... 11 = B. Sharps only.
enum WesternNote {
    static let names = ["C", "C\u{266F}", "D", "D\u{266F}", "E", "F",
                        "F\u{266F}", "G", "G\u{266F}", "A", "A\u{266F}", "B"]

    /// Name of the chromatic pitch class (0...11).
    static func name(_ chromatic: Int) -> String {
        names[((chromatic % 12) + 12) % 12]
    }

    /// Western note name for a swara, given Sa's chromatic pitch class.
    static func name(forSwara swara: Swara, saChromatic: Int) -> String {
        name(saChromatic + swara.rawValue)
    }
}

/// Octave register markers used in Hindustani notation.
/// mandra = lower (dot below), madhya = middle (plain), taar = upper (dot above).
enum Saptak {
    /// Returns a register-decorated sargam string for a semitone offset from madhya Sa,
    /// e.g. -12 -> "Sȧ" style lower-octave, +12 -> upper-octave.
    static func decoratedSargam(forOffset offset: Int) -> String {
        let swara = Swara(offset: offset)
        let octave = Int(floor(Double(offset) / 12.0))
        let base = swara.sargam
        switch octave {
        case let o where o < 0:
            // mandra (and below): combining dot below
            return base + String(repeating: "\u{0323}", count: min(-o, 2))
        case 0:
            return base
        default:
            // taar (and above): combining dot above
            return base + String(repeating: "\u{0307}", count: min(octave, 2))
        }
    }
}
