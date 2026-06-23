import Foundation
import Combine
import UIKit

/// One tappable swara in the input palette (an in-raga pitch in the chosen register).
struct PaletteNote: Identifiable, Hashable {
    let id: Int        // = offset, stable for the current register
    let offset: Int
}

/// Drives the Notation feature: an in-raga input palette, the written composition (a flat
/// list of matras for v1), editing, and playback. Reuses the Swarmandal's in-raga pitch
/// building and the Alankar playback loop; notes sound through the **sitar** bank (synth
/// fallback until real sitar samples are bundled).
@MainActor
final class NotationController: ObservableObject {

    @Published private(set) var palette: [PaletteNote] = []
    @Published var taal: Taal = TaalCatalog.default
    @Published private(set) var matras: [Matra] = []
    @Published var tempo: Double = 0.4          // 0 slow … 1 fast
    @Published var groupNext = false            // next tap joins the current matra
    @Published var script: NotationScript = .english

    @Published private(set) var isPlaying = false
    @Published private(set) var playStep = -1

    /// True while at least one Mac viewer is connected over the local network.
    @Published private(set) var macConnected = false
    /// Whether the user has turned Mac sync on. Off by default, so the one-time local-network
    /// permission prompt only appears when they opt in — it never blocks note entry.
    @Published private(set) var macSyncOn = false

    private let music: MusicState
    private let host: AudioEngineHost
    private let link = NotationLink(role: .host, displayName: UIDevice.current.name)
    private var cancellables = Set<AnyCancellable>()
    private var generation = 0
    private var stepIndex = 0

    init(music: MusicState, host: AudioEngineHost) {
        self.music = music
        self.host = host
        music.$selectedRaga
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildPalette() }
            .store(in: &cancellables)
        rebuildPalette()

        // Mirror Mac-viewer connection state. Advertising starts only when the user opts in
        // (toggleMacSync), so the local-network prompt never appears unprompted.
        link.$connectedCount
            .receive(on: DispatchQueue.main)
            .sink { [weak self] count in self?.macConnected = count > 0 }
            .store(in: &cancellables)

        // Broadcast on every composition-shaping change. `dropFirst` skips the initial value so
        // we don't fire before the controller is fully set up; the sinks then push live edits.
        $taal.dropFirst()
            .sink { [weak self] _ in self?.broadcast() }
            .store(in: &cancellables)
        $script.dropFirst()
            .sink { [weak self] _ in self?.broadcast() }
            .store(in: &cancellables)
        music.$selectedRaga.dropFirst()
            .sink { [weak self] _ in self?.broadcast() }
            .store(in: &cancellables)
        music.$saFrequency.dropFirst()
            .sink { [weak self] _ in self?.broadcast() }
            .store(in: &cancellables)
    }

    deinit { link.stop() }

    /// Turn the live Mac link on/off. Turning it on begins advertising (triggers the one-time
    /// local-network permission prompt) and pushes the current composition.
    func toggleMacSync() {
        macSyncOn.toggle()
        if macSyncOn { link.start(); broadcast() } else { link.stop() }
    }

    // MARK: - Live broadcast

    /// Send the current composition snapshot to any connected Mac viewer.
    private func broadcast() {
        let payload = NotationPayload(
            matras: matras,
            taalName: taal.name,
            script: script.rawValue,
            ragaName: music.selectedRaga.name,
            saNoteName: music.saNoteName
        )
        link.send(payload.encoded())
    }

    // MARK: - Palette

    func rebuildPalette() {
        let degrees = music.selectedRaga.degrees.sorted()
        guard !degrees.isEmpty else { palette = []; return }
        var offs: [Int] = []
        for oct in -1...2 {                        // mandra → madhya → taar (+ the top Sa)
            for d in degrees {
                let o = d + 12 * oct
                if o >= -12 && o <= 24 { offs.append(o) }
            }
        }
        palette = Array(Set(offs)).sorted().map { PaletteNote(id: $0, offset: $0) }
    }

    // MARK: - Sound

    private func play(offset: Int, amplitude: Float = 0.85) {
        host.ensureStarted()
        let freq = music.frequency(forOffset: offset)
        if host.isSitarLoaded {
            host.pluckSitar(frequency: freq, amplitude: amplitude)
        } else {
            host.pluck(frequency: freq, amplitude: amplitude, brightness: 0.6, jawari: 0.4, decay: 1.8)
        }
    }

    // MARK: - Editing

    /// Tap a palette swara: hear it and write it down.
    func tap(offset: Int) {
        play(offset: offset)
        let note = NotatedSwara(offset: offset)
        if groupNext, let last = matras.last, case .swaras(var arr) = last.token {
            arr.append(note)
            matras[matras.count - 1].token = .swaras(arr)
            groupNext = false
        } else {
            matras.append(Matra(token: .swaras([note])))
            groupNext = false
        }
        broadcast()
    }

    func appendHold() { matras.append(Matra(token: .hold)); broadcast() }
    func appendRest() { matras.append(Matra(token: .rest)); broadcast() }
    func backspace() { if !matras.isEmpty { matras.removeLast(); broadcast() } }
    func clearAll() { stop(); matras.removeAll(); broadcast() }

    // MARK: - Playback

    func toggle() { isPlaying ? stop() : start() }

    func start() {
        guard !isPlaying, !matras.isEmpty else { return }
        host.ensureStarted()
        isPlaying = true
        stepIndex = 0
        generation &+= 1
        tick(gen: generation)
    }

    func stop() {
        guard isPlaying else { return }
        isPlaying = false
        generation &+= 1
        playStep = -1
    }

    private func tick(gen: Int) {
        guard isPlaying, gen == generation else { return }
        if stepIndex >= matras.count { stop(); return }
        playStep = stepIndex

        if case .swaras(let notes) = matras[stepIndex].token {
            for (j, n) in notes.enumerated() {
                let freq = music.frequency(forOffset: n.offset)
                let delay = Double(j) * 0.06   // quick roll for grouped notes
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let self, self.isPlaying, gen == self.generation else { return }
                    if self.host.isSitarLoaded {
                        self.host.pluckSitar(frequency: freq, amplitude: 0.85)
                    } else {
                        self.host.pluck(frequency: freq, amplitude: 0.85, brightness: 0.6, jawari: 0.4, decay: 1.8)
                    }
                }
            }
        }
        // .hold / .rest: let the previous note ring (or stay silent) for the beat.

        stepIndex += 1
        let interval = 0.62 - 0.46 * tempo
        DispatchQueue.main.asyncAfter(deadline: .now() + max(interval, 0.14)) { [weak self] in
            self?.tick(gen: gen)
        }
    }
}
