import SwiftUI
import Combine

/// A *prahar* is one of the eight three-hour divisions of the Hindustani day, each tied to
/// its own family of ragas (raga *samay*). The whole app re-skins itself to the prahar that
/// is current right now — dawn glows rose-gold, midday opens to a bright cerulean, dusk burns
/// saffron, deep night settles into indigo. The colour world *is* the time of day.
///
/// Inspired by ragya.com's prahar view, translated into pure gradient atmospheres (no photos)
/// so the mood stays sharp, calm, and asset-free.
struct PraharPalette {
    let bgTop: Color
    let bgBottom: Color
    let glow: Color          // the diya / sun — a warm radial bloom
    let glowAt: UnitPoint    // where in the frame it sits (horizon, overhead, …)
    let accent: Color
    let accentSoft: Color
    let accentDeep: Color
    let onAccent: Color       // text/icon colour that sits on an accent fill
    let textPrimary: Color
    let textSecondary: Color
}

enum Prahar: Int, CaseIterable, Identifiable, Equatable {
    case pratah        // 06–09  Bhairav        dawn
    case purvahna      // 09–12  Gujari Todi    late morning
    case madhyahna     // 12–15  Brindabani Sarang   midday
    case aparahna      // 15–18  Bhimpalasi     afternoon
    case sayahna       // 18–21  Yaman          dusk
    case pradosh       // 21–24  Bageshri       night
    case nishita       // 00–03  Malkauns       midnight
    case usha          // 03–06  Lalit          pre-dawn

    var id: Int { rawValue }

    /// The prahar for a given 24-hour hour (the Hindustani day begins at ~6 a.m.).
    static func at(hour: Int) -> Prahar {
        switch hour {
        case 6..<9:   return .pratah
        case 9..<12:  return .purvahna
        case 12..<15: return .madhyahna
        case 15..<18: return .aparahna
        case 18..<21: return .sayahna
        case 21..<24: return .pradosh
        case 0..<3:   return .nishita
        default:      return .usha          // 3..<6
        }
    }

    static func current() -> Prahar {
        at(hour: Calendar.current.component(.hour, from: Date()))
    }

    /// Roman name of the prahar.
    var english: String {
        switch self {
        case .pratah:    return "Pratah"
        case .purvahna:  return "Purvahna"
        case .madhyahna: return "Madhyahna"
        case .aparahna:  return "Aparahna"
        case .sayahna:   return "Sayahna"
        case .pradosh:   return "Pradosh"
        case .nishita:   return "Nishita"
        case .usha:      return "Usha"
        }
    }

    var devanagari: String {
        switch self {
        case .pratah:    return "प्रातः"
        case .purvahna:  return "पूर्वाह्न"
        case .madhyahna: return "मध्याह्न"
        case .aparahna:  return "अपराह्न"
        case .sayahna:   return "सायाह्न"
        case .pradosh:   return "प्रदोष"
        case .nishita:   return "निशीथ"
        case .usha:      return "उषा"
        }
    }

    /// A warm time-of-day greeting, in the spirit of ragya's full-bleed scene.
    var greeting: String {
        switch self {
        case .pratah, .purvahna:  return "Good Morning"
        case .madhyahna, .aparahna: return "Good Afternoon"
        case .sayahna:            return "Good Evening"
        case .pradosh, .nishita:  return "Good Night"
        case .usha:               return "Before Dawn"
        }
    }

    /// The ragas traditionally sung in this prahar — shown as a quiet hint.
    var ragas: [String] {
        switch self {
        case .pratah:    return ["Bhairav", "Ramkali", "Ahir Bhairav"]
        case .purvahna:  return ["Gujari Todi", "Bilaskhani Todi", "Jaunpuri"]
        case .madhyahna: return ["Brindabani Sarang", "Bhimpalasi", "Multani"]
        case .aparahna:  return ["Bhimpalasi", "Patdeep", "Madhuvanti"]
        case .sayahna:   return ["Yaman", "Marwa", "Puriya", "Shree"]
        case .pradosh:   return ["Bageshri", "Bihag", "Kedar"]
        case .nishita:   return ["Malkauns", "Darbari Kanada", "Chandrakauns"]
        case .usha:      return ["Lalit", "Sohini", "Paraj"]
        }
    }

    var signatureRaga: String { ragas.first ?? "" }

    var palette: PraharPalette {
        switch self {
        case .pratah:    // dawn — Bhairav. Violet night torn open by a saturated coral-gold sunrise.
            return PraharPalette(
                bgTop: rgb(0.13, 0.07, 0.27), bgBottom: rgb(0.34, 0.10, 0.24),
                glow: rgb(1.00, 0.60, 0.42), glowAt: .bottom,
                accent: rgb(1.00, 0.66, 0.42), accentSoft: rgb(1.00, 0.81, 0.62), accentDeep: rgb(0.90, 0.41, 0.34),
                onAccent: rgb(0.22, 0.07, 0.11),
                textPrimary: rgb(0.99, 0.94, 0.91), textSecondary: rgb(0.87, 0.74, 0.80))
        case .purvahna:  // late morning — Todi. Saturated teal sky, a bright marigold sun climbing.
            return PraharPalette(
                bgTop: rgb(0.03, 0.16, 0.21), bgBottom: rgb(0.05, 0.25, 0.24),
                glow: rgb(1.00, 0.80, 0.34), glowAt: .topTrailing,
                accent: rgb(1.00, 0.76, 0.28), accentSoft: rgb(1.00, 0.88, 0.55), accentDeep: rgb(0.90, 0.56, 0.16),
                onAccent: rgb(0.08, 0.14, 0.05),
                textPrimary: rgb(0.98, 0.98, 0.92), textSecondary: rgb(0.68, 0.86, 0.83))
        case .madhyahna: // midday — Sarang. Vivid azure-cerulean, a brilliant white-gold sun overhead.
            return PraharPalette(
                bgTop: rgb(0.04, 0.20, 0.40), bgBottom: rgb(0.07, 0.30, 0.50),
                glow: rgb(1.00, 0.96, 0.76), glowAt: .top,
                accent: rgb(1.00, 0.83, 0.40), accentSoft: rgb(1.00, 0.93, 0.68), accentDeep: rgb(0.96, 0.68, 0.26),
                onAccent: rgb(0.04, 0.17, 0.30),
                textPrimary: rgb(1.00, 1.00, 0.97), textSecondary: rgb(0.74, 0.90, 0.99))
        case .aparahna:  // afternoon — Bhimpalasi. Rich burnt-sienna heat, low honeyed light.
            return PraharPalette(
                bgTop: rgb(0.23, 0.10, 0.10), bgBottom: rgb(0.37, 0.16, 0.07),
                glow: rgb(1.00, 0.72, 0.36), glowAt: .trailing,
                accent: rgb(1.00, 0.65, 0.28), accentSoft: rgb(1.00, 0.79, 0.50), accentDeep: rgb(0.84, 0.42, 0.18),
                onAccent: rgb(0.22, 0.10, 0.05),
                textPrimary: rgb(1.00, 0.93, 0.85), textSecondary: rgb(0.90, 0.75, 0.65))
        case .sayahna:   // dusk — Yaman. Magenta-purple sky burning into vivid saffron — the cinematic hour.
            return PraharPalette(
                bgTop: rgb(0.22, 0.06, 0.32), bgBottom: rgb(0.46, 0.08, 0.20),
                glow: rgb(1.00, 0.50, 0.22), glowAt: .bottom,
                accent: rgb(1.00, 0.55, 0.24), accentSoft: rgb(1.00, 0.70, 0.45), accentDeep: rgb(0.92, 0.31, 0.22),
                onAccent: rgb(0.24, 0.05, 0.11),
                textPrimary: rgb(1.00, 0.94, 0.89), textSecondary: rgb(0.94, 0.72, 0.82))
        case .pradosh:   // early night — Bageshri. Royal indigo, a cool luminous moon.
            return PraharPalette(
                bgTop: rgb(0.03, 0.05, 0.24), bgBottom: rgb(0.06, 0.10, 0.34),
                glow: rgb(0.74, 0.84, 1.00), glowAt: .top,
                accent: rgb(0.95, 0.84, 0.58), accentSoft: rgb(1.00, 0.93, 0.74), accentDeep: rgb(0.70, 0.60, 0.40),
                onAccent: rgb(0.05, 0.07, 0.20),
                textPrimary: rgb(0.96, 0.97, 1.00), textSecondary: rgb(0.70, 0.77, 0.96))
        case .nishita:   // midnight — Malkauns. Near-black, a deep amethyst bloom from the dark.
            return PraharPalette(
                bgTop: rgb(0.04, 0.03, 0.13), bgBottom: rgb(0.10, 0.05, 0.23),
                glow: rgb(0.58, 0.36, 0.92), glowAt: .center,
                accent: rgb(0.92, 0.74, 0.46), accentSoft: rgb(0.98, 0.86, 0.62), accentDeep: rgb(0.64, 0.48, 0.32),
                onAccent: rgb(0.07, 0.04, 0.16),
                textPrimary: rgb(0.95, 0.93, 1.00), textSecondary: rgb(0.70, 0.64, 0.88))
        case .usha:      // pre-dawn — Lalit. Slate-violet, a pale luminous periwinkle first light.
            return PraharPalette(
                bgTop: rgb(0.10, 0.10, 0.23), bgBottom: rgb(0.18, 0.15, 0.33),
                glow: rgb(0.72, 0.74, 1.00), glowAt: .topLeading,
                accent: rgb(0.98, 0.74, 0.66), accentSoft: rgb(1.00, 0.85, 0.78), accentDeep: rgb(0.72, 0.50, 0.56),
                onAccent: rgb(0.16, 0.10, 0.18),
                textPrimary: rgb(0.97, 0.95, 1.00), textSecondary: rgb(0.78, 0.74, 0.92))
        }
    }

    private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
}

/// Publishes the current prahar and flips it as the clock crosses each three-hour boundary.
/// The app observes this and re-skins itself when `current` changes.
final class PraharClock: ObservableObject {
    @Published private(set) var current: Prahar = .current()
    /// True when `current` tracks the real clock; false while the user is previewing.
    @Published private(set) var isLive = true
    private var timer: Timer?

    init() {
        // Re-check every minute — cheap, and the flip only matters on the 3-hour boundary.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    /// Manual override for previewing a prahar (tap-through in the header). Pauses live tracking.
    func preview(_ prahar: Prahar) {
        current = prahar
        isLive = (prahar == Prahar.current())
    }

    /// Return to the real time-of-day.
    func goLive() {
        isLive = true
        current = Prahar.current()
    }

    /// Advance to the next prahar for preview (wraps around).
    func previewNext() {
        let all = Prahar.allCases
        let idx = all.firstIndex(of: current) ?? 0
        preview(all[(idx + 1) % all.count])
    }

    func refresh() {
        guard isLive else { return }   // don't clobber a manual preview
        let now = Prahar.current()
        if now != current { current = now }
    }

    deinit { timer?.invalidate() }
}
