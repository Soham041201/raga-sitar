import Foundation

/// The tanpura character a raga calls for — its drone (companion) string, the 5-string
/// secondary, and a jiva/brightness mood. This is what makes "different raga tanpuras" real:
/// Bageshri pulls on Ma, Marwa on Ni/Dha, Yaman rings bright on Pa with a Ni companion —
/// instead of every raga collapsing to a generic Sa–Pa.
///
/// A small authored table carries the cases tradition cares about; everything else derives a
/// sensible profile from the raga's own pitch set, so adding a raga never *requires* an entry.
struct RagaProfile {
    let drone: DroneNote          // the mandra companion string
    let secondary: DroneNote      // the extra voice in the 5-string layout
    let jiva: Double              // brightness bias 0...1 (the buzzing overtone life)
    let blurb: String             // short human description, e.g. "Sa–Pa · bright, even"

    /// Tuning label for the acoustic bank (we ship Sa–Pa and Sa–Ma recordings).
    var acoustic: SampledTanpura.Tuning { drone == .ma ? .saMa : .saPa }
}

extension Raga {
    /// The tanpura profile for this raga — authored where tradition is specific, derived otherwise.
    var profile: RagaProfile {
        if let p = RagaProfile.table[name] { return p }

        // Derived default: drone from the pitch set, a tasteful secondary, neutral jiva.
        let d = suggestedDrone
        let sec: DroneNote = contains(11) ? .shuddhNi : (contains(10) ? .komalNi : (contains(9) ? .dha : .pa))
        return RagaProfile(drone: d, secondary: sec, jiva: 0.6, blurb: "Sa–\(d.label)")
    }
}

extension RagaProfile {
    /// Authored profiles. Keyed by raga name (matches `RagaCatalog`).
    static let table: [String: RagaProfile] = [
        // — pa-drone ragas, varied jiva/secondary —
        "Yaman":      RagaProfile(drone: .pa, secondary: .shuddhNi, jiva: 0.66, blurb: "Sa–Pa · bright, Ni companion"),
        "Bhairav":    RagaProfile(drone: .pa, secondary: .dha,      jiva: 0.5,  blurb: "Sa–Pa · grave, komal-Dha pull"),
        "Bhairavi":   RagaProfile(drone: .pa, secondary: .komalNi,  jiva: 0.55, blurb: "Sa–Pa · tender, all-komal"),
        "Bhimpalasi": RagaProfile(drone: .pa, secondary: .komalNi,  jiva: 0.58, blurb: "Sa–Pa · soft afternoon"),
        "Desh":       RagaProfile(drone: .pa, secondary: .komalNi,  jiva: 0.6,  blurb: "Sa–Pa · lilting"),
        "Bhupali":    RagaProfile(drone: .pa, secondary: .dha,      jiva: 0.6,  blurb: "Sa–Pa · open pentatonic"),
        "Brindabani Sarang": RagaProfile(drone: .pa, secondary: .komalNi, jiva: 0.62, blurb: "Sa–Pa · midday"),
        "Bihag":      RagaProfile(drone: .pa, secondary: .shuddhNi, jiva: 0.62, blurb: "Sa–Pa · rich night"),
        "Kedar":      RagaProfile(drone: .pa, secondary: .shuddhNi, jiva: 0.6,  blurb: "Sa–Pa"),
        "Darbari Kanada": RagaProfile(drone: .pa, secondary: .komalNi, jiva: 0.46, blurb: "Sa–Pa · deep, slow"),
        "Gujari Todi": RagaProfile(drone: .pa, secondary: .komalNi, jiva: 0.6,  blurb: "Sa–Pa · komal, tivra-Ma"),
        "Ahir Bhairav": RagaProfile(drone: .pa, secondary: .komalNi, jiva: 0.56, blurb: "Sa–Pa · serene dawn"),
        "Ramkali":    RagaProfile(drone: .pa, secondary: .dha,      jiva: 0.5,  blurb: "Sa–Pa · dawn"),

        // — ma-drone ragas (Pa weak/absent) —
        "Bageshri":   RagaProfile(drone: .ma, secondary: .komalNi,  jiva: 0.55, blurb: "Sa–Ma · Pa is weak"),
        "Malkauns":   RagaProfile(drone: .ma, secondary: .komalNi,  jiva: 0.44, blurb: "Sa–Ma · no Pa, midnight"),
        "Chandrakauns": RagaProfile(drone: .ma, secondary: .shuddhNi, jiva: 0.46, blurb: "Sa–Ma · no Pa"),
        "Lalit":      RagaProfile(drone: .ma, secondary: .dha,      jiva: 0.5,  blurb: "Sa–Ma · both Ma, no Pa"),

        // — ni / dha drone ragas (Marwa family, no Pa) —
        "Marwa":      RagaProfile(drone: .dha, secondary: .shuddhNi, jiva: 0.5, blurb: "Sa–Dha · no Pa, dusk tension"),
        "Puriya":     RagaProfile(drone: .shuddhNi, secondary: .dha, jiva: 0.52, blurb: "Sa–Ni · no Pa"),
        "Sohini":     RagaProfile(drone: .shuddhNi, secondary: .dha, jiva: 0.54, blurb: "Sa–Ni · upper-register"),
        "Shree":      RagaProfile(drone: .pa, secondary: .komalNi,  jiva: 0.5,  blurb: "Sa–Pa · dusk, komal re"),
    ]
}
