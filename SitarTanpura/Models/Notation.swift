import Foundation

/// Which script the swaras render in.
enum NotationScript: String, CaseIterable { case english, devanagari }

/// One sounded swara in a composition: a semitone offset from madhya Sa, decomposed on
/// demand into its `Swara` (pitch class) and octave register. Offset is the source of truth
/// (the app's rule: never store Western names for musical content).
struct NotatedSwara: Hashable, Codable {
    var offset: Int
    var swara: Swara { Swara(offset: offset) }
    /// 0 = madhya, -1 mandra, +1 taar, ±2 ati- (same floor-divide as `Saptak`).
    var octave: Int { Int(floor(Double(offset) / 12.0)) }
}

/// What occupies one matra (beat).
enum Token: Hashable, Codable {
    case swaras([NotatedSwara])   // 1 = a plain note; >1 = several notes grouped in one beat
    case hold                     // sustain the previous note — renders "–"
    case rest                     // silence — renders "–" (same glyph, different meaning)
}

/// One beat of the composition.
struct Matra: Identifiable, Hashable, Codable {
    let id: UUID
    var token: Token
    init(id: UUID = UUID(), token: Token) { self.id = id; self.token = token }
}

/// A taal — drives the grid columns, vibhag dividers and the X / 0 / tali marker row.
struct Taal: Identifiable, Hashable, Codable {
    let name: String
    let matras: Int
    let vibhags: [Int]      // beat-group sizes; sum == matras
    let sam: Int            // 1-based matra of sam (the "X")
    let tali: [Int]         // 1-based clapped beats (excluding sam), numbered 2,3,…
    let khali: [Int]        // 1-based empty beats (the "0")
    let theka: [String]     // per-matra bols (display)
    var id: String { name }

    /// Marker above matra `m` (1-based): "X" sam, "0" khali, "2"/"3"/… tali, else nil.
    func marker(for m: Int) -> String? {
        if m == sam { return "X" }
        if khali.contains(m) { return "0" }
        if let idx = tali.firstIndex(of: m) { return "\(idx + 2)" }
        return nil
    }

    /// True if matra `m` (1-based) begins a vibhag (draw a divider before it).
    func isVibhagStart(_ m: Int) -> Bool {
        var acc = 1
        for v in vibhags {
            if m == acc { return true }
            acc += v
        }
        return false
    }
}

enum TaalCatalog {
    static let teentaal = Taal(
        name: "Teentaal", matras: 16, vibhags: [4, 4, 4, 4], sam: 1, tali: [5, 13], khali: [9],
        theka: ["Dha","Dhin","Dhin","Dha","Dha","Dhin","Dhin","Dha",
                "Dha","Tin","Tin","Ta","Ta","Dhin","Dhin","Dha"])
    static let jhaptaal = Taal(
        name: "Jhaptaal", matras: 10, vibhags: [2, 3, 2, 3], sam: 1, tali: [3, 8], khali: [6],
        theka: ["Dhi","Na","Dhi","Dhi","Na","Tin","Na","Dhi","Dhi","Na"])
    static let ektaal = Taal(
        name: "Ektaal", matras: 12, vibhags: [2, 2, 2, 2, 2, 2], sam: 1, tali: [5, 9, 11], khali: [3, 7],
        theka: ["Dhin","Dhin","Dha","Ge","Tu","Na","Kat","Ta","Dha","Ge","Dhin","Na"])
    static let dadra = Taal(
        name: "Dadra", matras: 6, vibhags: [3, 3], sam: 1, tali: [], khali: [4],
        theka: ["Dha","Dhin","Na","Dha","Tin","Na"])
    static let keherwa = Taal(
        name: "Keherwa", matras: 8, vibhags: [4, 4], sam: 1, tali: [], khali: [5],
        theka: ["Dha","Ge","Na","Ti","Na","Ka","Dhi","Na"])
    static let rupak = Taal(
        name: "Rupak", matras: 7, vibhags: [3, 2, 2], sam: 1, tali: [4, 6], khali: [],
        theka: ["Tin","Tin","Na","Dhin","Na","Dhin","Na"])

    static let all: [Taal] = [teentaal, jhaptaal, ektaal, dadra, keherwa, rupak]
    static var `default`: Taal { teentaal }
}
