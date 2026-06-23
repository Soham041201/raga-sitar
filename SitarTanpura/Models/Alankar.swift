import Foundation

/// An alankar (palta) — a melodic practice pattern walked up and down a raga.
///
/// `cell` is a small unit expressed as offsets into the raga's *ascending degree list*
/// (not semitones). The unit is slid one degree at a time up the scale, then mirrored on
/// the way down, producing the full ascending/descending exercise in the chosen raga.
struct Alankar: Identifiable, Hashable {
    let name: String
    let difficulty: Difficulty
    let cell: [Int]
    let detail: String

    var id: String { name }

    enum Difficulty: String, CaseIterable, Identifiable {
        case beginner, intermediate, advanced
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    }

    var maxOffset: Int { cell.max() ?? 0 }
}

enum AlankarCatalog {
    static let all: [Alankar] = [
        Alankar(name: "Aroha–Avaroha", difficulty: .beginner, cell: [0],
                detail: "Straight up and down the scale — the foundation."),
        Alankar(name: "Paltā · pairs", difficulty: .beginner, cell: [0, 1],
                detail: "Sa Re, Re Ga, Ga Ma … two notes per step."),
        Alankar(name: "Paltā · threes", difficulty: .beginner, cell: [0, 1, 2],
                detail: "Sa Re Ga, Re Ga Ma … three-note groups."),
        Alankar(name: "Paltā · fours", difficulty: .intermediate, cell: [0, 1, 2, 3],
                detail: "Sa Re Ga Ma, Re Ga Ma Pa … four-note groups."),
        Alankar(name: "Sa Ga Re", difficulty: .intermediate, cell: [0, 2, 1],
                detail: "A skip-and-fill turn: Sa Ga Re, Re Ma Ga …"),
        Alankar(name: "Turn", difficulty: .intermediate, cell: [0, 1, 2, 1],
                detail: "Sa Re Ga Re, Re Ga Ma Ga … a rocking turn."),
        Alankar(name: "Zig-zag", difficulty: .advanced, cell: [0, 1, 2, 3, 2, 1],
                detail: "Up-four, down-two weaving pattern."),
        Alankar(name: "Vakra run", difficulty: .advanced, cell: [0, 2, 1, 3, 2, 4],
                detail: "A crooked (vakra) pattern for finger agility.")
    ]

    static var beginnerDefault: Alankar { all.first { $0.name == "Paltā · threes" } ?? all[0] }
}
