import SwiftUI

struct RootView: View {
    @EnvironmentObject private var music: MusicState
    @EnvironmentObject private var tuner: TunerEngine
    @EnvironmentObject private var notation: NotationController
    @EnvironmentObject private var prahar: PraharClock
    @State private var showScalePicker = false
    @State private var selectedTab = 0
    @Environment(\.verticalSizeClass) private var vSize

    var body: some View {
        // Resolve every colour token to the active prahar before the tree renders.
        Theme.palette = prahar.current.palette
        return VStack(spacing: 0) {
            if vSize != .compact {   // hide the title bar in landscape (the Notation editor) for height
                header
                Divider().background(Theme.separator)
            }
            TabView(selection: $selectedTab) {
                TanpuraView()
                    .tabItem { Label("Tanpura", systemImage: "waveform") }.tag(0)
                AlankarView()
                    .tabItem { Label("Riyaz", systemImage: "music.note.list") }.tag(1)
                NotationView()
                    .tabItem { Label("Notation", systemImage: "music.quarternote.3") }.tag(2)
                TunerView()
                    .tabItem { Label("Tuner", systemImage: "tuningfork") }.tag(3)
                SwarmandalView()
                    .tabItem { Label("Swarmandal", systemImage: "pianokeys") }.tag(4)
            }
            .id(prahar.current)   // rebuild the tree so every screen re-reads the new palette
            .onChange(of: selectedTab) { newTab in
                // TabView never fires onDisappear on switches — handle side effects explicitly.
                if newTab != 3 { tuner.stopAllListening() }
                if newTab != 2 { notation.stop() }
                AppOrientation.lock(newTab == 2 ? .landscape : .portrait)   // Notation = landscape
            }
        }
        .screenBackground()
        .animation(.easeInOut(duration: 0.8), value: prahar.current)
        .onChange(of: prahar.current) { _ in AppAppearance.configure() }   // chrome follows the sky
        .sheet(isPresented: $showScalePicker) {
            ScalePickerView().environmentObject(music)
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            praharStrip
            scaleButton
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial.opacity(0.4))
    }

    /// The time-of-day greeting — the prahar made visible (ragya's "Good Afternoon" idea).
    /// Tap to preview the other prahars and watch the whole app change colour.
    private var praharStrip: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Button {
                withAnimation { prahar.previewNext() }
            } label: {
                HStack(alignment: .center, spacing: Spacing.s) {
                    Image(systemName: praharIcon)
                        .font(.system(size: 18, weight: .light))
                        .foregroundColor(Theme.accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(prahar.current.greeting)
                            .font(AppFont.title).foregroundColor(Theme.textPrimary)
                        Text("\(prahar.current.devanagari) · \(prahar.current.english) · \(prahar.current.signatureRaga)")
                            .font(AppFont.caption).foregroundColor(Theme.textSecondary)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            if !prahar.isLive {
                Button { withAnimation { prahar.goLive() } } label: {
                    Label("Now", systemImage: "location.fill")
                        .font(AppFont.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Theme.accent.opacity(0.18))
                        .foregroundColor(Theme.accent)
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.4), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale))
            }
        }
    }

    private var praharIcon: String {
        switch prahar.current {
        case .pratah, .purvahna: return "sunrise.fill"
        case .madhyahna:         return "sun.max.fill"
        case .aparahna:          return "sun.haze.fill"
        case .sayahna:           return "sunset.fill"
        case .pradosh, .nishita: return "moon.stars.fill"
        case .usha:              return "moon.fill"
        }
    }

    private var scaleButton: some View {
        Button {
            showScalePicker = true
        } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Sa").font(AppFont.eyebrow).foregroundColor(Theme.textSecondary)
                    Text(music.saNoteName)
                        .font(AppFont.numeral)
                        .foregroundColor(Theme.accent)
                        .contentTransition(.numericText())
                }
                Rectangle().fill(Theme.separator).frame(width: 1, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(music.selectedRaga.kind == .raga ? "Raga" : "Thaat")
                        .font(AppFont.eyebrow).foregroundColor(Theme.textSecondary)
                    Text(music.selectedRaga.name)
                        .font(AppFont.section)
                        .foregroundColor(Theme.textPrimary)
                }
                Spacer()
                Text(music.tuningMode.shortLabel)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.surfaceMuted)
                    .foregroundColor(Theme.textSecondary)
                    .clipShape(Capsule())
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }
}
