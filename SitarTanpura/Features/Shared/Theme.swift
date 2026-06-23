import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// "Twilight Raga" — a warm, lamp-lit (*mehfil*) design system that re-skins itself to the
/// current prahar (see `Prahar.swift`). The palette is dynamic: every colour token resolves
/// from `Theme.palette`, which `RootView` swaps when the prahar changes. Call sites keep using
/// `Theme.accent`, `Theme.textPrimary`, … unchanged — they now follow the time of day.
///
/// Type pairing stays: New York *serif* is the landmark (headings + numerals); SF *rounded* is
/// the calm UI voice. Roman only — no italic headers.
enum Theme {
    /// The active prahar palette. `RootView` sets this on launch and on every prahar flip.
    static var palette: PraharPalette = Prahar.current().palette

    // Palette-driven (follow the prahar) ------------------------------------
    static var background: Color    { palette.bgBottom }
    static var accent: Color        { palette.accent }
    static var accentSoft: Color    { palette.accentSoft }
    static var accentDeep: Color    { palette.accentDeep }
    static var onAccent: Color      { palette.onAccent }
    static var textPrimary: Color   { palette.textPrimary }
    static var textSecondary: Color { palette.textSecondary }

    // Neutral glass layer (constant across prahars — the gradient carries the identity) -----
    static let surface       = Color.white.opacity(0.07)   // glass panel / idle fill
    static let surfaceMuted  = Color.white.opacity(0.11)   // chips, tracks, segmented bg
    static let surfaceRaised  = Color.white.opacity(0.11)  // legacy alias
    static let separator     = Color.white.opacity(0.14)
    static let hairline      = Color.white.opacity(0.10)

    // Semantic tuning colours (legible on every dark prahar ground) ----------
    static let inTune        = Color(red: 0.46, green: 0.80, blue: 0.56)
    static let flat          = Color(red: 0.52, green: 0.68, blue: 0.88) // dusty blue
    static let sharp         = Color(red: 0.92, green: 0.55, blue: 0.45) // warm terracotta
    static let stringColor   = Color(red: 0.82, green: 0.74, blue: 0.58) // gold taupe
}

enum Spacing {
    static let xs: CGFloat = 6
    static let s: CGFloat = 10
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    static let screen: CGFloat = 20
    static let card: CGFloat = 16
}

enum AppFont {
    // Serif — the landmark. Roman only.
    static let display     = Font.system(size: 44, weight: .medium, design: .serif)
    static let hero        = Font.system(size: 38, weight: .regular, design: .serif)
    static let title       = Font.system(.title2, design: .serif).weight(.medium)
    static let section     = Font.system(.title3, design: .serif).weight(.medium)
    static let numeral     = Font.system(.title2, design: .serif).weight(.regular)

    // Rounded — the voice.
    static let headline    = Font.system(.headline, design: .rounded).weight(.semibold)
    static let body        = Font.system(.body, design: .rounded)
    static let caption      = Font.system(.caption, design: .rounded)
    static let caption2     = Font.system(.caption2, design: .rounded)

    /// De-slopped eyebrow — calm, low-tracking, sentence-cased at the call site.
    static let eyebrow     = Font.system(.caption2, design: .rounded).weight(.semibold)
}

/// The atmospheric ground for every screen — a deep prahar gradient with a soft diya/sun glow
/// bloom positioned by time of day. Calm but alive.
struct PraharBackground: View {
    var palette: PraharPalette = Theme.palette
    var body: some View {
        ZStack {
            // base sky
            LinearGradient(colors: [palette.bgTop, palette.bgBottom],
                           startPoint: .top, endPoint: .bottom)
            // the diya / sun — a bold saturated bloom
            RadialGradient(colors: [palette.glow.opacity(0.62), palette.glow.opacity(0.10), palette.glow.opacity(0.0)],
                           center: palette.glowAt, startRadius: 0, endRadius: 360)
                .blendMode(.screen)
            // a wide soft halo carrying the colour further across the frame
            RadialGradient(colors: [palette.glow.opacity(0.16), palette.glow.opacity(0.0)],
                           center: palette.glowAt, startRadius: 0, endRadius: 760)
                .blendMode(.screen)
            // gentle vignette for depth + card legibility
            RadialGradient(colors: [Color.clear, Color.black.opacity(0.32)],
                           center: .center, startRadius: 240, endRadius: 720)
        }
        .ignoresSafeArea()
    }
}

/// A serif section heading with an optional drawn gold accent — emphasis without italics/caps.
struct SectionHead: View {
    let title: String
    var underline: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(AppFont.section).foregroundColor(Theme.textPrimary)
            if underline {
                Rectangle().fill(Theme.accent.opacity(0.6))
                    .frame(width: 28, height: 2)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A gold hairline ornament with a centred diamond — the classical ◈ divider.
struct OrnamentDivider: View {
    var body: some View {
        HStack(spacing: 8) {
            line
            Image(systemName: "diamond.fill")
                .font(.system(size: 5))
                .foregroundColor(Theme.accent.opacity(0.7))
            line
        }
    }
    private var line: some View {
        Rectangle()
            .fill(LinearGradient(colors: [Theme.hairline, Theme.accent.opacity(0.35), Theme.hairline],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(height: 1)
    }
}

/// A frosted glass panel lifted off the prahar ground, edged with a faint gold hairline.
struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Theme.accent.opacity(0.28), Theme.hairline],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 22, x: 0, y: 12)
    }
}

/// Light haptic taps — the 60fps-feel detail that makes touches feel physical.
enum Haptics {
    #if canImport(UIKit)
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    #else
    static func tap(_ style: Int = 0) {}
    static func select() {}
    #endif
}

/// Staggered entrance — each card rises and fades in just after the one above it. A calm,
/// cascading reveal (respects Reduce Motion: collapses to a plain fade).
private struct RevealOnAppear: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                let delay = reduceMotion ? 0 : Double(index) * 0.06
                withAnimation(.spring(response: 0.55, dampingFraction: 0.85).delay(delay)) {
                    shown = true
                }
            }
    }
}

extension View {
    /// Cascading entrance for stacked content. Pass the item's position in the stack.
    func reveal(_ index: Int) -> some View { modifier(RevealOnAppear(index: index)) }
}

/// Gentle press feedback for any tappable element.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    func screenBackground() -> some View {
        self.background(PraharBackground())
    }

    /// Selection chip: warm accent fill when selected, glass when not.
    func calmChip(selected: Bool) -> some View {
        self
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(selected ? Theme.accent : Theme.surfaceMuted)
            .foregroundColor(selected ? Theme.onAccent : Theme.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Color.clear : Theme.hairline, lineWidth: 1)
            )
            .shadow(color: selected ? Theme.accent.opacity(0.45) : .clear, radius: 14, y: 5)
            .animation(.easeInOut(duration: 0.2), value: selected)
    }
}

/// The breathing drone control — a glowing diya. Resonant rings ripple out while it plays.
struct BreathingPlayButton: View {
    let isPlaying: Bool
    var size: CGFloat = 128
    let action: () -> Void
    @State private var breathe = false

    var body: some View {
        Button(action: { Haptics.tap(.medium); action() }) {
            ZStack {
                // warm halo
                Circle()
                    .fill(RadialGradient(colors: [Theme.accent.opacity(isPlaying ? 0.55 : 0.18),
                                                  Theme.accent.opacity(0.0)],
                                         center: .center, startRadius: 0, endRadius: size * 0.95))
                    .frame(width: size * 2.0, height: size * 2.0)
                    .scaleEffect(isPlaying && breathe ? 1.12 : 1.0)
                // resonant ring
                if isPlaying {
                    Circle()
                        .stroke(Theme.accentSoft.opacity(0.5), lineWidth: 1.5)
                        .frame(width: size, height: size)
                        .scaleEffect(breathe ? 1.7 : 1.0)
                        .opacity(breathe ? 0 : 0.7)
                }
                // core
                Circle()
                    .fill(isPlaying
                          ? AnyShapeStyle(LinearGradient(colors: [Theme.accentSoft, Theme.accent],
                                                         startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Theme.surface))
                    .overlay(Circle().strokeBorder(Theme.accent.opacity(isPlaying ? 0 : 0.55), lineWidth: 1.5))
                    .frame(width: size, height: size)
                    .shadow(color: Theme.accent.opacity(isPlaying ? 0.5 : 0.18),
                            radius: isPlaying ? 30 : 14, x: 0, y: 8)
                    .scaleEffect(isPlaying && breathe ? 1.05 : 1.0)
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: size * 0.3, weight: .medium))
                    .foregroundColor(isPlaying ? Theme.onAccent : Theme.accent)
            }
            .frame(width: size * 2.0, height: size * 2.0)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onChange(of: isPlaying) { playing in
            if playing {
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { breathe = true }
            } else {
                withAnimation(.easeOut(duration: 0.4)) { breathe = false }
            }
        }
    }
}

#if canImport(UIKit)
/// Dark, warm tab-bar + segmented-control appearance, tuned to the active prahar accent.
/// Re-run whenever the prahar flips so the chrome follows the sky.
enum AppAppearance {
    static func configure() {
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        tab.backgroundEffect = UIBlurEffect(style: .systemThinMaterialDark)
        tab.backgroundColor = UIColor(white: 0.04, alpha: 0.55)
        tab.shadowColor = UIColor(white: 1, alpha: 0.10)
        let item = tab.stackedLayoutAppearance
        item.selected.iconColor = UIColor(Theme.accent)
        item.selected.titleTextAttributes = [.foregroundColor: UIColor(Theme.accent)]
        item.normal.iconColor = UIColor(Theme.textSecondary)
        item.normal.titleTextAttributes = [.foregroundColor: UIColor(Theme.textSecondary)]
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let seg = UISegmentedControl.appearance()
        seg.selectedSegmentTintColor = UIColor(Theme.accent)
        seg.backgroundColor = UIColor(white: 1, alpha: 0.08)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(Theme.onAccent),
                                    .font: UIFont.systemFont(ofSize: 13, weight: .semibold)], for: .selected)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(Theme.textSecondary)], for: .normal)
    }
}
#endif
