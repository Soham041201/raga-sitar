import Foundation

/// The two principal sitar tuning systems.
enum Gharana: String, CaseIterable, Identifiable {
    case maihar          // Ravi Shankar / Maihar — Kharaj-Pancham, 7 main strings, with bass
    case imdadkhani      // Vilayat Khan / Imdadkhani — Gandhar-Pancham, 6 main strings, no bass

    var id: String { rawValue }

    var title: String {
        switch self {
        case .maihar: return "Maihar · Kharaj-Pancham"
        case .imdadkhani: return "Imdadkhani · Gandhar-Pancham"
        }
    }

    var subtitle: String {
        switch self {
        case .maihar: return "Ravi Shankar style — 7 main strings incl. bass (kharaj)"
        case .imdadkhani: return "Vilayat Khan / gayaki style — 6 strings, no bass, Ga string"
        }
    }

    var defaultTarabCount: Int { self == .maihar ? 13 : 11 }
}

/// A tunable string of the sitar (a main/playing string or a tarab/sympathetic string),
/// expressed as a semitone offset from madhya Sa.
struct SitarString: Identifiable, Hashable {
    let id = UUID()
    let offset: Int
    let role: Role
    /// Short human label, e.g. "Baaj", "Jod", "Chikari", "Kharaj".
    let roleLabel: String

    enum Role: String { case baaj, jod, chikari, pancham, bass, tarab }

    /// Register-decorated sargam, e.g. "Ma", "Sȧ", "Ṡa".
    var swaraLabel: String { Saptak.decoratedSargam(forOffset: offset) }

    var isTarab: Bool { role == .tarab }
}

/// Builds the string layout for a chosen gharana and raga.
enum SitarTuning {

    /// The main (playing/drone) strings for a gharana, returned in the recommended
    /// tuning order: fix Sa first, then the chikari/drone block, then the baaj last.
    ///
    /// Maihar (Kharaj-Pancham), Sa = C# example -> f#, c#, G#, C#, g#, c#', c#''
    /// Imdadkhani (Gandhar-Pancham), Sa = C# -> c#, f#, Ga, g#, c#', c#''
    ///
    /// `raga` only affects the Imdadkhani Ga string (major vs komal third).
    static func mainStrings(gharana: Gharana, raga: Raga) -> [SitarString] {
        switch gharana {
        case .maihar:
            return [
                SitarString(offset: 0,   role: .jod,     roleLabel: "Jod (Sa)"),
                SitarString(offset: 7,   role: .pancham, roleLabel: "Pancham chikari (Pa)"),
                SitarString(offset: 12,  role: .chikari, roleLabel: "Chikari (Sa)"),
                SitarString(offset: 24,  role: .chikari, roleLabel: "Chikari (Sa\u{0307})"),
                SitarString(offset: -12, role: .bass,    roleLabel: "Laraj (low Sa)"),
                SitarString(offset: -5,  role: .bass,    roleLabel: "Kharaj (low Pa)"),
                SitarString(offset: 5,   role: .baaj,    roleLabel: "Baaj (Ma)")
            ]
        case .imdadkhani:
            // The Ga string replaces the bass strings; major (Ga, +4) or komal (ga, +3)
            // depending on the selected raga.
            let gaOffset = raga.contains(4) ? 4 : (raga.contains(3) ? 3 : 4)
            let gaLabel = gaOffset == 4 ? "Chikari (Ga)" : "Chikari (ga)"
            return [
                SitarString(offset: 0,   role: .jod,     roleLabel: "Jod (Sa)"),
                SitarString(offset: gaOffset, role: .chikari, roleLabel: gaLabel),
                SitarString(offset: 7,   role: .pancham, roleLabel: "Pancham chikari (Pa)"),
                SitarString(offset: 12,  role: .chikari, roleLabel: "Chikari (Sa)"),
                SitarString(offset: 24,  role: .chikari, roleLabel: "Chikari (Sa\u{0307})"),
                SitarString(offset: 5,   role: .baaj,    roleLabel: "Baaj (Ma)")
            ]
        }
    }

    /// The sympathetic (tarab) strings tuned to the selected raga.
    ///
    /// Convention (India Instruments): the series runs strictly ascending from the
    /// "next lower seventh" — the highest in-raga swara *below* Sa — up through the
    /// scale; for an 11-string sampurna set this lands on the high third. Non-raga
    /// swaras are omitted entirely and komal/tivra variants substituted, so every
    /// string is a valid note of the raga.
    static func tarabStrings(raga: Raga, count: Int) -> [SitarString] {
        let set = raga.degrees.sorted()
        guard !set.isEmpty, count > 0 else { return [] }

        // Generate all in-raga offsets across a wide register span, ascending.
        var all: [Int] = []
        for octave in -2...5 {
            for degree in set {
                all.append(degree + 12 * octave)
            }
        }
        all.sort()

        // Start at the highest in-raga note strictly below Sa (the "lower seventh").
        let startIndex = all.lastIndex(where: { $0 < 0 }) ?? (all.firstIndex(where: { $0 >= 0 }) ?? 0)
        var result: [SitarString] = []
        var i = startIndex
        while result.count < count && i < all.count {
            result.append(SitarString(offset: all[i], role: .tarab, roleLabel: "Tarab"))
            i += 1
        }
        return result
    }

    /// The recommended ordered checklist for a guided tuning pass.
    static func tuningSteps(gharana: Gharana) -> [String] {
        var steps = [
            "Tune Jod (Sa) to the reference Sa first — this anchors everything.",
            "Tune the chikari / pancham drone strings against Sa."
        ]
        if gharana == .maihar {
            steps.append("Tune the bass strings (Laraj Sa, Kharaj Pa) an octave / fifth below.")
        } else {
            steps.append("Tune the Ga string (raga's third) — it replaces the bass strings.")
        }
        steps.append("Tune the Baaj (Ma) — the main playing string — last among the mains.")
        steps.append("Finally tune all sympathetic (tarab) strings to the raga, low to high.")
        steps.append("Re-check the tarab whenever you adjust a main string.")
        return steps
    }
}
