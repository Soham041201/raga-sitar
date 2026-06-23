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
        case .pratah:    // dawn — Bhairav. Indigo night lifting into rose-gold at the horizon.
            return PraharPalette(
                bgTop: rgb(0.10, 0.09, 0.18), bgBottom: rgb(0.22, 0.11, 0.16),
                glow: rgb(0.96, 0.72, 0.56), glowAt: .bottom,
                accent: rgb(0.93, 0.67, 0.46), accentSoft: rgb(0.97, 0.80, 0.64), accentDeep: rgb(0.80, 0.47, 0.34),
                onAccent: rgb(0.17, 0.10, 0.10),
                textPrimary: rgb(0.97, 0.93, 0.89), textSecondary: rgb(0.80, 0.73, 0.72))
        case .purvahna:  // late morning — Todi. Cool teal with a warm climbing sun.
            return PraharPalette(
                bgTop: rgb(0.06, 0.12, 0.15), bgBottom: rgb(0.10, 0.17, 0.17),
                glow: rgb(0.99, 0.82, 0.48), glowAt: .topTrailing,
                accent: rgb(0.96, 0.74, 0.32), accentSoft: rgb(0.99, 0.86, 0.58), accentDeep: rgb(0.82, 0.57, 0.22),
                onAccent: rgb(0.12, 0.12, 0.08),
                textPrimary: rgb(0.96, 0.95, 0.90), textSecondary: rgb(0.74, 0.78, 0.76))
        case .madhyahna: // midday — Sarang. Deep cerulean sky, a high white-gold sun.
            return PraharPalette(
                bgTop: rgb(0.06, 0.13, 0.23), bgBottom: rgb(0.09, 0.19, 0.27),
                glow: rgb(1.00, 0.93, 0.68), glowAt: .top,
                accent: rgb(0.98, 0.81, 0.41), accentSoft: rgb(1.00, 0.91, 0.64), accentDeep: rgb(0.86, 0.63, 0.26),
                onAccent: rgb(0.10, 0.13, 0.17),
                textPrimary: rgb(0.97, 0.96, 0.93), textSecondary: rgb(0.74, 0.82, 0.87))
        case .aparahna:  // afternoon — Bhimpalasi. Warm umber, low honeyed light.
            return PraharPalette(
                bgTop: rgb(0.15, 0.10, 0.10), bgBottom: rgb(0.22, 0.14, 0.09),
                glow: rgb(0.96, 0.74, 0.44), glowAt: .trailing,
                accent: rgb(0.91, 0.63, 0.33), accentSoft: rgb(0.97, 0.77, 0.51), accentDeep: rgb(0.73, 0.43, 0.23),
                onAccent: rgb(0.17, 0.10, 0.07),
                textPrimary: rgb(0.97, 0.92, 0.86), textSecondary: rgb(0.82, 0.73, 0.67))
        case .sayahna:   // dusk — Yaman. Purple-maroon sky over a burning saffron horizon.
            return PraharPalette(
                bgTop: rgb(0.16, 0.08, 0.19), bgBottom: rgb(0.27, 0.09, 0.14),
                glow: rgb(0.99, 0.56, 0.33), glowAt: .bottom,
                accent: rgb(0.97, 0.57, 0.31), accentSoft: rgb(0.99, 0.71, 0.49), accentDeep: rgb(0.81, 0.37, 0.25),
                onAccent: rgb(0.18, 0.07, 0.10),
                textPrimary: rgb(0.98, 0.92, 0.88), textSecondary: rgb(0.84, 0.71, 0.75))
        case .pradosh:   // early night — Bageshri. Indigo, a cool moon overhead.
            return PraharPalette(
                bgTop: rgb(0.05, 0.06, 0.15), bgBottom: rgb(0.09, 0.08, 0.19),
                glow: rgb(0.86, 0.86, 0.72), glowAt: .top,
                accent: rgb(0.86, 0.79, 0.56), accentSoft: rgb(0.93, 0.89, 0.71), accentDeep: rgb(0.63, 0.56, 0.41),
                onAccent: rgb(0.08, 0.08, 0.13),
                textPrimary: rgb(0.94, 0.94, 0.91), textSecondary: rgb(0.68, 0.70, 0.80))
        case .nishita:   // midnight — Malkauns. Near-black blue, a deep violet bloom.
            return PraharPalette(
                bgTop: rgb(0.03, 0.04, 0.10), bgBottom: rgb(0.07, 0.05, 0.14),
                glow: rgb(0.47, 0.37, 0.64), glowAt: .center,
                accent: rgb(0.81, 0.67, 0.43), accentSoft: rgb(0.89, 0.79, 0.59), accentDeep: rgb(0.56, 0.43, 0.31),
                onAccent: rgb(0.06, 0.05, 0.11),
                textPrimary: rgb(0.91, 0.91, 0.93), textSecondary: rgb(0.62, 0.62, 0.74))
        case .usha:      // pre-dawn — Lalit. Charcoal-violet, a pale cool first light.
            return PraharPalette(
                bgTop: rgb(0.09, 0.09, 0.16), bgBottom: rgb(0.14, 0.12, 0.21),
                glow: rgb(0.74, 0.72, 0.93), glowAt: .topLeading,
                accent: rgb(0.87, 0.71, 0.63), accentSoft: rgb(0.93, 0.81, 0.75), accentDeep: rgb(0.63, 0.49, 0.51),
                onAccent: rgb(0.12, 0.10, 0.14),
                textPrimary: rgb(0.95, 0.93, 0.96), textSecondary: rgb(0.72, 0.69, 0.79))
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
    private var timer: Timer?

    init() {
        // Re-check every minute — cheap, and the flip only matters on the 3-hour boundary.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    /// Manual override for previewing a prahar (tap-through in the header).
    func preview(_ prahar: Prahar) { current = prahar }
    func refresh() {
        let now = Prahar.current()
        if now != current { current = now }
    }

    deinit { timer?.invalidate() }
}
