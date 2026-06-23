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

    enum Kind: String { case thaat, raga }

    var id: String { "\(kind.rawValue):\(name)" }

    init(name: String, degrees: [Int], kind: Kind, thaat: String? = nil, note: String? = nil) {
        self.name = name
        self.degrees = Array(Set(degrees.map { ((($0 % 12) + 12) % 12) })).sorted()
        self.kind = kind
        self.thaat = thaat
        self.note = note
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
             note: "Tivra Ma; evening raga. Pa drone."),
        Raga(name: "Bhairav",    degrees: [0,1,4,5,7,8,11], kind: .raga, thaat: "Bhairav",
             note: "Komal re & komal dha (andolan); dawn raga."),
        Raga(name: "Bhairavi",   degrees: [0,1,3,5,7,8,10], kind: .raga, thaat: "Bhairavi",
             note: "All komal; concluding raga. (Strict thaat set shown.)"),
        Raga(name: "Bhimpalasi", degrees: [0,2,3,5,7,9,10], kind: .raga, thaat: "Kafi",
             note: "Komal ga & ni; Re/Pa omitted in ascent."),
        Raga(name: "Bageshri",   degrees: [0,2,3,5,7,9,10], kind: .raga, thaat: "Kafi",
             note: "Same pitch set as Bhimpalasi; differs by phrasing. Pa is weak — Ma drone is common."),
        Raga(name: "Desh",       degrees: [0,2,4,5,7,9,10,11], kind: .raga, thaat: "Khamaj",
             note: "Shuddh Ni in ascent, komal Ni in descent (both shown)."),
        Raga(name: "Malkauns",   degrees: [0,3,5,8,10], kind: .raga, thaat: "Bhairavi",
             note: "Audav; no Re or Pa. Ma drone (no Pa)."),
        Raga(name: "Bhupali",    degrees: [0,2,4,7,9], kind: .raga, thaat: "Kalyan",
             note: "Audav; Sa Re Ga Pa Dha. Ma & Ni omitted.")
    ]

    static let all: [Raga] = thaats + ragas

    static func raga(named name: String) -> Raga? {
        all.first { $0.name == name }
    }

    /// Default selection on first launch.
    static var defaultRaga: Raga { ragas.first { $0.name == "Yaman" } ?? thaats[0] }
}
