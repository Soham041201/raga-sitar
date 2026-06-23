import Foundation

/// A scale (thaat) or raga, represented by the set of swara pitch classes it uses.
///
/// `degrees` holds the sorted, unique semitone offsets (0...11) present in the scale.
/// All downstream features (swarmandal string layout, sympathetic-string tuning, drone
/// suggestion) are derived from this set, so adding a raga is just adding its degrees.
struct Raga: Identifiable, Hashable {
    let name: String
    let degrees: [Int]      // sorted, unique, 0...11
    let kind: Kind
    let thaat: String?
    let note: String?       // optional performance note shown in UI
    let prahar: Prahar?     // the time of day (samay) this raga belongs to, if time-bound

    enum Kind: String { case thaat, raga }

    var id: String { "\(kind.rawValue):\(name)" }

    init(name: String, degrees: [Int], kind: Kind, thaat: String? = nil, note: String? = nil, prahar: Prahar? = nil) {
        self.name = name
        self.degrees = Array(Set(degrees.map { ((($0 % 12) + 12) % 12) })).sorted()
        self.kind = kind
        self.thaat = thaat
        self.note = note
        self.prahar = prahar
    }

    func contains(_ pitchClass: Int) -> Bool {
        degrees.contains(((pitchClass % 12) + 12) % 12)
    }

    /// Number of notes (jati): 5 = audav, 6 = shadav, 7 = sampurna.
    var jati: String {
        switch degrees.count {
        case 5: return "Audav (5)"
        case 6: return "Shadav (6)"
        case 7: return "Sampurna (7)"
        default: return "\(degrees.count) notes"
        }
    }

    /// The sargam string of the scale, e.g. "Sa Re Ga Ma\u{2032} Pa Dha Ni".
    var sargamLine: String {
        degrees.map { Swara(offset: $0).sargam }.joined(separator: " ")
    }

    /// Suggested tanpura drone string for this scale.
    ///
    /// Pa is the default whenever the scale contains it. When Pa is absent, shuddh Ma
    /// is the classic substitute; failing that (Marwa-type scales lacking both Pa and
    /// shuddh Ma) Ni or Dha is used. This is only a *suggestion* — always overridable.
    var suggestedDrone: DroneNote {
        if contains(7) { return .pa }
        if contains(5) { return .ma }
        if contains(11) { return .shuddhNi }
        if contains(10) { return .komalNi }
        if contains(9) { return .dha }
        return .pa
    }
}

/// The shipped catalogue of scales. Thaats give a full 12-tone framework for tuning;
/// ragas carry the specific, performance-accurate pitch sets a sitarist practises with.
enum RagaCatalog {

    // MARK: Thaats — the 10 Bilawal-system parent scales.
    static let thaats: [Raga] = [
        Raga(name: "Bilawal",  degrees: [0,2,4,5,7,9,11], kind: .thaat, note: "Major scale equivalent"),
        Raga(name: "Kalyan",   degrees: [0,2,4,6,7,9,11], kind: .thaat, note: "Tivra Ma"),
        Raga(name: "Khamaj",   degrees: [0,2,4,5,7,9,10], kind: .thaat, note: "Komal Ni"),
        Raga(name: "Bhairav",  degrees: [0,1,4,5,7,8,11], kind: .thaat, note: "Komal re & komal dha"),
        Raga(name: "Bhairavi", degrees: [0,1,3,5,7,8,10], kind: .thaat, note: "All komal swaras"),
        Raga(name: "Asavari",  degrees: [0,2,3,5,7,8,10], kind: .thaat, note: "Komal ga, dha, ni"),
        Raga(name: "Todi",     degrees: [0,1,3,6,7,8,11], kind: .thaat, note: "Komal re/ga/dha, tivra Ma"),
        Raga(name: "Purvi",    degrees: [0,1,4,6,7,8,11], kind: .thaat, note: "Komal re/dha, tivra Ma"),
        Raga(name: "Marwa",    degrees: [0,1,4,6,7,9,11], kind: .thaat, note: "Komal re, tivra Ma"),
        Raga(name: "Kafi",     degrees: [0,2,3,5,7,9,10], kind: .thaat, note: "Komal ga & ni")
    ]

    // MARK: Ragas — verified pitch sets for launch.
    static let ragas: [Raga] = [
        Raga(name: "Yaman",      degrees: [0,2,4,6,7,9,11], kind: .raga, thaat: "Kalyan",
             note: "Tivra Ma; evening raga. Pa drone.", prahar: .sayahna),
        Raga(name: "Bhairav",    degrees: [0,1,4,5,7,8,11], kind: .raga, thaat: "Bhairav",
             note: "Komal re & komal dha (andolan); dawn raga.", prahar: .pratah),
        Raga(name: "Bhairavi",   degrees: [0,1,3,5,7,8,10], kind: .raga, thaat: "Bhairavi",
             note: "All komal; concluding raga. (Strict thaat set shown.)", prahar: .pratah),
        Raga(name: "Bhimpalasi", degrees: [0,2,3,5,7,9,10], kind: .raga, thaat: "Kafi",
             note: "Komal ga & ni; Re/Pa omitted in ascent.", prahar: .aparahna),
        Raga(name: "Bageshri",   degrees: [0,2,3,5,7,9,10], kind: .raga, thaat: "Kafi",
             note: "Same pitch set as Bhimpalasi; differs by phrasing. Pa is weak — Ma drone is common.", prahar: .pradosh),
        Raga(name: "Desh",       degrees: [0,2,4,5,7,9,10,11], kind: .raga, thaat: "Khamaj",
             note: "Shuddh Ni in ascent, komal Ni in descent (both shown).", prahar: .pradosh),
        Raga(name: "Malkauns",   degrees: [0,3,5,8,10], kind: .raga, thaat: "Bhairavi",
             note: "Audav; no Re or Pa. Ma drone (no Pa).", prahar: .nishita),
        Raga(name: "Bhupali",    degrees: [0,2,4,7,9], kind: .raga, thaat: "Kalyan",
             note: "Audav; Sa Re Ga Pa Dha. Ma & Ni omitted.", prahar: .sayahna),

        // — Dawn (Pratah) —
        Raga(name: "Ahir Bhairav", degrees: [0,1,4,5,7,9,10], kind: .raga, thaat: "Bhairav",
             note: "Komal re, komal ni; serene dawn raga.", prahar: .pratah),
        Raga(name: "Ramkali",    degrees: [0,1,4,5,6,7,8,11], kind: .raga, thaat: "Bhairav",
             note: "Bhairav-ang with both Ma; early dawn.", prahar: .pratah),

        // — Late morning (Purvahna) —
        Raga(name: "Gujari Todi", degrees: [0,1,3,6,8,11], kind: .raga, thaat: "Todi",
             note: "Komal re/ga/dha, tivra Ma; no Pa.", prahar: .purvahna),
        Raga(name: "Bilaskhani Todi", degrees: [0,1,3,5,7,8,10], kind: .raga, thaat: "Bhairavi",
             note: "Bhairavi-ang Todi; late morning.", prahar: .purvahna),
        Raga(name: "Jaunpuri",   degrees: [0,2,3,5,7,8,10], kind: .raga, thaat: "Asavari",
             note: "Komal ga/dha/ni; morning Asavari-ang.", prahar: .purvahna),

        // — Midday (Madhyahna) —
        Raga(name: "Brindabani Sarang", degrees: [0,2,5,7,10,11], kind: .raga, thaat: "Kafi",
             note: "Sa Re Ma Pa Ni; both Ni, no Ga/Dha. Midday.", prahar: .madhyahna),
        Raga(name: "Multani",    degrees: [0,1,3,6,7,8,11], kind: .raga, thaat: "Todi",
             note: "Todi-ang with Pa; afternoon.", prahar: .madhyahna),

        // — Afternoon (Aparahna) —
        Raga(name: "Patdeep",    degrees: [0,2,3,5,7,9,11], kind: .raga, thaat: "Kafi",
             note: "Komal ga, shuddh Ni; afternoon.", prahar: .aparahna),
        Raga(name: "Madhuvanti", degrees: [0,2,3,6,7,9,11], kind: .raga, thaat: "Todi",
             note: "Komal ga, tivra Ma; afternoon.", prahar: .aparahna),

        // — Dusk (Sayahna) —
        Raga(name: "Marwa",      degrees: [0,1,4,6,9,11], kind: .raga, thaat: "Marwa",
             note: "Komal re, tivra Ma; no Pa. Dusk tension.", prahar: .sayahna),
        Raga(name: "Puriya",     degrees: [0,1,4,6,9,11], kind: .raga, thaat: "Marwa",
             note: "Marwa-ang; no Pa; dusk.", prahar: .sayahna),
        Raga(name: "Shree",      degrees: [0,1,4,6,7,8,11], kind: .raga, thaat: "Purvi",
             note: "Komal re/dha, tivra Ma; dusk.", prahar: .sayahna),

        // — Night (Pradosh) —
        Raga(name: "Bihag",      degrees: [0,2,4,5,6,7,9,11], kind: .raga, thaat: "Bilawal",
             note: "Both Ma; Ga–Ma–Pa pull. Rich night raga.", prahar: .pradosh),
        Raga(name: "Kedar",      degrees: [0,2,5,6,7,9,11], kind: .raga, thaat: "Kalyan",
             note: "Both Ma, Ma–Pa emphasis; night.", prahar: .pradosh),

        // — Midnight (Nishita) —
        Raga(name: "Darbari Kanada", degrees: [0,2,3,5,7,8,10], kind: .raga, thaat: "Asavari",
             note: "Komal ga/dha/ni, andolan; deep midnight.", prahar: .nishita),
        Raga(name: "Chandrakauns", degrees: [0,3,5,9,11], kind: .raga, thaat: "Bhairavi",
             note: "Audav; komal ga, shuddh Dha/Ni. No Re/Pa.", prahar: .nishita),

        // — Pre-dawn (Usha) —
        Raga(name: "Lalit",      degrees: [0,1,4,5,6,9,11], kind: .raga, thaat: "Marwa",
             note: "Both Ma, no Pa; mystical pre-dawn.", prahar: .usha),
        Raga(name: "Sohini",     degrees: [0,1,4,6,9,11], kind: .raga, thaat: "Marwa",
             note: "Upper-register Marwa-ang; no Pa; pre-dawn.", prahar: .usha),
        Raga(name: "Paraj",      degrees: [0,1,4,6,7,9,11], kind: .raga, thaat: "Marwa",
             note: "Komal re, tivra Ma, with Pa; late night/pre-dawn.", prahar: .usha)
    ]

    static let all: [Raga] = thaats + ragas

    static func raga(named name: String) -> Raga? {
        all.first { $0.name == name }
    }

    /// Ragas whose traditional samay is this prahar — the ragas to practise right now.
    static func ragas(for prahar: Prahar) -> [Raga] {
        ragas.filter { $0.prahar == prahar }
    }

    /// The closest raga to suggest for a prahar: an exact samay match if we ship one,
    /// otherwise the prahar's first signature raga if it's in the catalogue.
    static func suggestion(for prahar: Prahar) -> Raga? {
        if let exact = ragas(for: prahar).first { return exact }
        return prahar.ragas.compactMap { raga(named: $0) }.first
    }

    /// Default selection on first launch.
    static var defaultRaga: Raga { ragas.first { $0.name == "Yaman" } ?? thaats[0] }
}
