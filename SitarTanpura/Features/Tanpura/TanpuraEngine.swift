import Foundation
import Combine

/// How the tanpura is produced.
enum TanpuraMode: String, CaseIterable, Identifiable {
    case acoustic   // real recorded tanpura, looped + pitched to Sa (iTabla-Pro style)
    case synth      // in-app additive synthesis (flexible drone note / jiva)
    var id: String { rawValue }
    var label: String { self == .acoustic ? "Acoustic" : "Synth" }
}

/// Drives the tanpura.
///
/// Reactivity is wired through MusicState's concrete publishers delivered on the main queue
/// (so consumers see the *committed* value, not the stale pre-willSet one). Raga changes
/// update the drone suggestion; Sa changes retune the live drone; both modes stay in sync.
@MainActor
final class TanpuraEngine: ObservableObject {

    @Published private(set) var isPlaying = false
    @Published var mode: TanpuraMode = .acoustic {
        didSet {
            guard oldValue != mode else { return }
            let wasPlaying = isPlaying
            stop()
            if wasPlaying { start() }    // auto-continue across the Acoustic↔Synth toggle
        }
    }

    /// Acoustic-mode drone bank: real Sa-Pa or Sa-Ma recordings.
    @Published var acousticDrone: SampledTanpura.Tuning = .saPa {
        didSet {
            if mode == .acoustic && isPlaying { host.setSampledTanpuraTuning(acousticDrone) }
        }
    }

    // Synth-mode configuration.
    @Published var config = TanpuraConfig()
    @Published var timbre: TanpuraTimbre = .sitar
    @Published var brightness: Double = TanpuraTimbre.sitar.defaultBrightness
    @Published var autoDrone = true

    /// 0 = very slow … 1 = brisk (both modes).
    @Published var tempo: Double = 0.4 {
        didSet {
            if mode == .acoustic && isPlaying { host.setSampledTanpuraTempo(acousticRate) }
        }
    }

    private let music: MusicState
    private let host: AudioEngineHost
    private var cancellables = Set<AnyCancellable>()

    private var generation = 0
    private var voiceIndex = 0
    private var cachedVoices: [TanpuraVoice] = []

    private var acousticRate: Float { Float(0.78 + 0.5 * tempo) }

    init(music: MusicState, host: AudioEngineHost) {
        self.music = music
        self.host = host

        // Restore last tanpura settings (observers don't fire during init).
        let d = UserDefaults.standard
        if let m = d.string(forKey: "tanpura.mode").flatMap(TanpuraMode.init(rawValue:)) { mode = m }
        if d.object(forKey: "tanpura.tempo") != nil { tempo = d.double(forKey: "tanpura.tempo") }
        if d.object(forKey: "tanpura.auto") != nil { autoDrone = d.bool(forKey: "tanpura.auto") }
        acousticDrone = d.bool(forKey: "tanpura.acousticMa") ? .saMa : .saPa
        if let t = d.string(forKey: "tanpura.timbre").flatMap(TanpuraTimbre.init(rawValue:)) { timbre = t }
        if d.object(forKey: "tanpura.brightness") != nil { brightness = d.double(forKey: "tanpura.brightness") }
        if let dn = d.string(forKey: "tanpura.drone").flatMap(DroneNote.init(rawValue:)) { config.droneNote = dn }
        if let sd = d.string(forKey: "tanpura.secondary").flatMap(DroneNote.init(rawValue:)) { config.secondaryDrone = sd }
        if d.object(forKey: "tanpura.strings") != nil { config.stringCount = d.integer(forKey: "tanpura.strings") }

        $mode.dropFirst().sink { UserDefaults.standard.set($0.rawValue, forKey: "tanpura.mode") }.store(in: &cancellables)
        $tempo.dropFirst().sink { UserDefaults.standard.set($0, forKey: "tanpura.tempo") }.store(in: &cancellables)
        $autoDrone.dropFirst().sink { UserDefaults.standard.set($0, forKey: "tanpura.auto") }.store(in: &cancellables)
        $acousticDrone.dropFirst().sink { UserDefaults.standard.set($0 == .saMa, forKey: "tanpura.acousticMa") }.store(in: &cancellables)
        $timbre.dropFirst().sink { UserDefaults.standard.set($0.rawValue, forKey: "tanpura.timbre") }.store(in: &cancellables)
        $brightness.dropFirst().sink { UserDefaults.standard.set($0, forKey: "tanpura.brightness") }.store(in: &cancellables)
        $config.dropFirst().sink { c in
            let u = UserDefaults.standard
            u.set(c.droneNote.rawValue, forKey: "tanpura.drone")
            u.set(c.secondaryDrone.rawValue, forKey: "tanpura.secondary")
            u.set(c.stringCount, forKey: "tanpura.strings")
        }.store(in: &cancellables)

        // Raga change → refresh the drone suggestion (downstream didSet / $config sinks
        // push the actual retune to whichever engine is playing).
        music.$selectedRaga
            .receive(on: DispatchQueue.main)
            .sink { [weak self] raga in
                guard let self, self.autoDrone else { return }
                // The raga's own tanpura character — drone, 5-string companion, jiva.
                let p = raga.profile
                var c = self.config
                c.droneNote = p.drone
                c.secondaryDrone = p.secondary
                self.config = c                 // single publish → one synth restart
                self.brightness = p.jiva
                self.acousticDrone = p.acoustic
            }
            .store(in: &cancellables)

        // Sa change → retune the live drone (committed value delivered on main).
        music.$saFrequency
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hz in
                guard let self, self.isPlaying else { return }
                if self.mode == .acoustic { self.host.setSampledTanpuraSa(hz) }
                else { self.restartLoop() }
            }
            .store(in: &cancellables)

        // Manual synth config edits (drone note / string count) apply immediately.
        $config
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.mode == .synth, self.isPlaying else { return }
                self.restartLoop()
            }
            .store(in: &cancellables)

        host.onRemoteToggle = { [weak self] in self?.toggle() }
        host.onRemoteStop = { [weak self] in self?.stop() }
        host.onShouldResume = { [weak self] in
            guard let self, self.isPlaying, self.mode == .synth else { return }
            self.restartLoop()
        }
    }

    // MARK: - Control

    func toggle() { isPlaying ? stop() : start() }

    func start() {
        guard !isPlaying else { return }
        host.ensureStarted()
        if mode == .acoustic && !host.sampledTanpura.isLoaded {
            mode = .synth   // never show an ON state with silence
        }
        isPlaying = true
        if mode == .acoustic {
            host.playSampledTanpura(saHz: music.saFrequency, tuning: acousticDrone,
                                    tempo: acousticRate, volume: 0.95)
        } else {
            restartLoop()
        }
        updateNowPlaying()
    }

    func stop() {
        guard isPlaying else { return }
        isPlaying = false
        if mode == .acoustic {
            host.stopSampledTanpura()
        } else {
            generation &+= 1
            host.silence()
        }
        host.updateNowPlaying(title: "Tanpura", detail: nowPlayingDetail, isPlaying: false)
    }

    /// Apply a synth timbre preset (sets a suggested Sa octave and a baseline brightness).
    func applyTimbre(_ t: TanpuraTimbre) {
        timbre = t
        brightness = t.defaultBrightness
        let sa = t.suggestedSa
        music.setSa(chromatic: sa.chromatic, octave: sa.octave)
    }

    // MARK: - Synth sequencer

    private func restartLoop() {
        generation &+= 1
        voiceIndex = 0
        cachedVoices = config.voices()
        scheduleNext(gen: generation)
    }

    private func scheduleNext(gen: Int) {
        guard isPlaying, gen == generation, mode == .synth else { return }
        cachedVoices = config.voices()
        if cachedVoices.isEmpty { return }
        if voiceIndex >= cachedVoices.count { voiceIndex = 0 }
        let voice = cachedVoices[voiceIndex]
        fire(voice)

        let base = 1.55 - 1.0 * tempo
        var interval = base
        if voice.role == .kharaj { interval = base * 1.7 }
        let jitter = Double.random(in: -0.07...0.07) * base
        interval += jitter

        voiceIndex += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + max(interval, 0.15)) { [weak self] in
            self?.scheduleNext(gen: gen)
        }
    }

    private func fire(_ voice: TanpuraVoice) {
        let freq = music.frequency(forOffset: voice.offset)
        let jawari = Float(0.35 + 0.55 * brightness)
        let amp = voice.gain * 0.9
        host.pluck(frequency: freq, amplitude: amp, brightness: Float(brightness),
                   jawari: jawari, decay: voice.decay)
    }

    private var nowPlayingDetail: String {
        mode == .acoustic ? "\(music.saNoteName) · acoustic" : "\(music.saNoteName) · \(config.patternLabel)"
    }

    private func updateNowPlaying() {
        host.updateNowPlaying(title: "Tanpura · \(music.selectedRaga.name)",
                              detail: nowPlayingDetail, isPlaying: true)
    }
}
