import Foundation
import Combine
#if canImport(UIKit)
import UIKit
#endif

/// Live reading shown on the tuner needle.
struct TunerReading {
    var frequency: Double = 0
    var cents: Double = 0          // signed deviation from the target (string target when anchored)
    var swaraLabel: String = "—"
    var roleLabel: String = ""     // the string being tuned, e.g. "Baaj (Ma)" — empty when free
    var noteName: String = ""
    var clarity: Double = 0
    var inTune: Bool = false
    var hasSignal: Bool = false
}

/// A drift warning raised by Tune Watch when a sounded string is meaningfully off.
struct DriftAlert: Identifiable, Equatable {
    let id = UUID()
    let swaraLabel: String
    let cents: Double
    var direction: String { cents > 0 ? "sharp" : "flat" }
}

/// The guided, gharana- and raga-aware sitar tuner.
///
/// Models the full string set (baaj/jod/chikari/bass + sympathetic tarab), plays a target
/// reference tone for any string, and — while listening — maps the mic pitch to the
/// nearest swara with cents deviation, snapping octaves toward the selected string's
/// target to defeat the octave errors common on a low Sa.
@MainActor
final class TunerEngine: ObservableObject {

    /// Switching gharana resets the tarab count to that gharana's default. `reconfiguring`
    /// suppresses the tarabCount didSet's rebuild so the layout rebuilds exactly once.
    private var reconfiguring = false
    @Published var gharana: Gharana = .maihar {
        didSet {
            reconfiguring = true
            tarabCount = gharana.defaultTarabCount
            reconfiguring = false
            rebuild()
        }
    }
    @Published var tarabCount: Int = Gharana.maihar.defaultTarabCount {
        didSet { if !reconfiguring { rebuild() } }
    }

    @Published private(set) var mainStrings: [SitarString] = []
    @Published private(set) var tarabStrings: [SitarString] = []

    @Published private(set) var isListening = false
    @Published private(set) var reading = TunerReading()
    /// The string the player is currently tuning (drives octave snapping + highlight).
    @Published var selectedStringID: UUID?
    /// The string the tuner auto-detected from the mic (highlight while listening).
    @Published private(set) var detectedStringID: UUID?
    @Published private(set) var isPlayingReference = false

    /// Green-zone tolerance in cents.
    let tolerance: Double = 5.0

    // Tune Watch (drift alarm) ---------------------------------------------
    /// When on, the tuner passively listens and raises an alarm if a sounded string
    /// drifts past `driftThreshold`.
    @Published private(set) var watchEnabled = false
    @Published var driftThreshold: Double = 15.0
    @Published var driftAlert: DriftAlert?
    private var driftStreak = 0
    private var driftStreakOffset = Int.min   // octave-correct string offset, not bare pitch class
    private var lastAlarmTime: Date = .distantPast

    private let music: MusicState
    private let host: AudioEngineHost
    private var cancellables = Set<AnyCancellable>()

    // Smoothing.
    private var freqHistory: [Double] = []
    private let historyLength = 5

    init(music: MusicState, host: AudioEngineHost) {
        self.music = music
        self.host = host

        // Restore last gharana + tarab count (observers don't fire during init).
        let d = UserDefaults.standard
        if let g = d.string(forKey: "tuner.gharana").flatMap(Gharana.init(rawValue:)) { gharana = g }
        tarabCount = (d.object(forKey: "tuner.tarab") as? Int) ?? gharana.defaultTarabCount

        $gharana.dropFirst().sink { UserDefaults.standard.set($0.rawValue, forKey: "tuner.gharana") }
            .store(in: &cancellables)
        $tarabCount.dropFirst().sink { UserDefaults.standard.set($0, forKey: "tuner.tarab") }
            .store(in: &cancellables)

        // The string layout depends on raga + gharana (gharana via its own didSet); Sa and
        // tuning-mode are applied live in handlePitch, so don't rebuild on those.
        music.$selectedRaga
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuild() }
            .store(in: &cancellables)

        host.pitch.onPitch = { [weak self] freq, clarity in
            self?.handlePitch(freq: freq, clarity: clarity)
        }
        host.pitch.onSilence = { [weak self] in
            self?.handleSilence()
        }

        rebuild()
    }

    var allStrings: [SitarString] { mainStrings + tarabStrings }

    var tuningSteps: [String] { SitarTuning.tuningSteps(gharana: gharana) }

    func string(for id: UUID?) -> SitarString? {
        guard let id else { return nil }
        return allStrings.first { $0.id == id }
    }

    // MARK: - Layout

    func rebuild() {
        mainStrings = SitarTuning.mainStrings(gharana: gharana, raga: music.selectedRaga)
        tarabStrings = SitarTuning.tarabStrings(raga: music.selectedRaga, count: tarabCount)
    }

    func frequency(for string: SitarString) -> Double {
        music.frequency(forOffset: string.offset)
    }

    // MARK: - Octave-aware string matching (shared by guided tuning, auto-detect, drift)

    /// Fold `freq` into the octave nearest `target`, so a string sounded an octave off
    /// still reads against the correct target instead of being mislabelled.
    private func octaveSnapped(_ freq: Double, toward target: Double) -> Double {
        guard freq > 0, target > 0 else { return freq }
        var f = freq
        while f / target > 1.5 { f /= 2 }
        while target / f > 1.5 { f *= 2 }
        return f
    }

    /// The enabled string whose target is closest to `freq` in octave-folded cents.
    func nearestString(to freq: Double, among strings: [SitarString]) -> (string: SitarString, cents: Double)? {
        guard freq > 0 else { return nil }
        var best: (SitarString, Double)?
        for s in strings {
            let target = frequency(for: s)
            guard target > 0 else { continue }
            let c = Tuning.centsDeviation(freq: octaveSnapped(freq, toward: target), target: target)
            if best == nil || abs(c) < abs(best!.1) { best = (s, c) }
        }
        return best
    }

    // MARK: - Reference tone ("tap to hear the target")

    func toggleReference(for string: SitarString) {
        if isPlayingReference && selectedStringID == string.id {
            stopReference()
        } else {
            selectedStringID = string.id
            host.ensureStarted()
            host.setReference(frequency: frequency(for: string), gain: 0.5)
            isPlayingReference = true
        }
    }

    func selectString(_ string: SitarString) {
        selectedStringID = string.id
        if isPlayingReference {
            host.setReference(frequency: frequency(for: string), gain: 0.5)
        }
    }

    func stopReference() {
        host.stopReference()
        isPlayingReference = false
    }

    // MARK: - Listening (shared by guided tuning + Tune Watch)

    /// User pressed the guided "Listen" control.
    @Published private(set) var guidedListening = false

    /// Turn the guided needle on/off.
    func setGuidedListening(_ on: Bool, onResult: ((Bool) -> Void)? = nil) {
        if on { stopReference() }
        guidedListening = on
        syncMic(onResult)
    }

    /// Toggle the passive drift alarm.
    func toggleWatch(onResult: ((Bool) -> Void)? = nil) {
        watchEnabled.toggle()
        if watchEnabled {
            stopReference()   // don't let the reference tone bleed into the mic and self-trigger
        } else {
            driftAlert = nil
            driftStreak = 0
        }
        syncMic(onResult)
    }

    /// Start/stop the mic to match the desired (guided || watch) state.
    private func syncMic(_ onResult: ((Bool) -> Void)?) {
        let want = guidedListening || watchEnabled
        if want && !isListening {
            host.startTuning { [weak self] granted in
                guard let self else { return }
                self.isListening = granted
                if !granted {
                    self.guidedListening = false
                    self.watchEnabled = false
                    self.reading = TunerReading()
                }
                onResult?(granted)
            }
        } else if !want && isListening {
            isListening = false
            freqHistory.removeAll()
            reading = TunerReading()
            detectedStringID = nil
            driftStreak = 0
            host.stopTuning()
            onResult?(true)
        } else {
            onResult?(true)
        }
    }

    /// Stop everything (called when leaving the tuner screen).
    func stopAllListening() {
        guidedListening = false
        watchEnabled = false
        driftAlert = nil
        if isListening {
            isListening = false
            freqHistory.removeAll()
            reading = TunerReading()
            detectedStringID = nil
            host.stopTuning()
        }
        stopReference()
    }

    var usingHeadphones: Bool { host.isUsingHeadphones }

    // MARK: - Pitch handling

    private func handleSilence() {
        guard isListening else { return }
        var r = reading
        r.hasSignal = false
        r.clarity = 0
        reading = r
    }

    private func handlePitch(freq rawFreq: Double, clarity: Double) {
        guard isListening, rawFreq > 0 else { return }

        // Anchor = the string we're tuning. When guided with an explicit pick, lock to it;
        // otherwise auto-detect the nearest enabled string (octave-aware) so Tune Watch and
        // free listening label and snap correctly without a manual tap.
        let locked = guidedListening ? string(for: selectedStringID) : nil
        let anchor = locked ?? nearestString(to: rawFreq, among: allStrings)?.string
        detectedStringID = anchor?.id

        // Octave-snap toward the anchor target to defeat octave errors on low/high strings.
        var freq = rawFreq
        if let anchor {
            let target = frequency(for: anchor)
            if target > 0 { freq = octaveSnapped(freq, toward: target) }
        }

        // Median-of-N smoothing.
        freqHistory.append(freq)
        if freqHistory.count > historyLength { freqHistory.removeFirst() }
        let smoothed = freqHistory.sorted()[freqHistory.count / 2]

        var r = TunerReading()
        r.frequency = smoothed
        r.clarity = clarity
        r.hasSignal = true

        if let anchor {
            // Cents directly against THIS string's target — never jumps swara, octave-correct.
            let target = frequency(for: anchor)
            r.cents = Tuning.centsDeviation(freq: smoothed, target: target)
            r.swaraLabel = anchor.swaraLabel
            r.roleLabel = anchor.roleLabel
            let swara = Swara(offset: ((anchor.offset % 12) + 12) % 12)
            r.noteName = WesternNote.name(forSwara: swara, saChromatic: music.saChromatic)
        } else {
            let result = Tuning.nearestSwara(freq: smoothed, saHz: music.saFrequency, mode: music.tuningMode)
            r.cents = result.cents
            r.swaraLabel = Saptak.decoratedSargam(forOffset: result.pitchClass + 12 * result.octave)
            r.noteName = WesternNote.name(forSwara: Swara(offset: result.pitchClass), saChromatic: music.saChromatic)
        }
        r.inTune = abs(r.cents) <= tolerance
        reading = r

        if watchEnabled, let anchor {
            evaluateDrift(offset: anchor.offset, label: anchor.swaraLabel, cents: r.cents, clarity: clarity)
        }
    }

    /// Raise an alarm when the same string reads off-pitch for several stable frames.
    /// Keyed on the string's octave-correct offset so adjacent octaves never merge.
    private func evaluateDrift(offset: Int, label: String, cents: Double, clarity: Double) {
        guard clarity >= 0.7 else { return }   // only trust strong, stable readings
        if abs(cents) > driftThreshold {
            if offset == driftStreakOffset {
                driftStreak += 1
            } else {
                driftStreakOffset = offset
                driftStreak = 1
            }
            if driftStreak >= 4 && Date().timeIntervalSince(lastAlarmTime) > 4.0 {
                lastAlarmTime = Date()
                driftAlert = DriftAlert(swaraLabel: label, cents: cents)
                fireHaptic()
            }
        } else {
            // Note is acceptable — relax the streak.
            if offset == driftStreakOffset { driftStreak = 0 }
        }
    }

    func dismissDriftAlert() { driftAlert = nil; driftStreak = 0 }

    private func fireHaptic() {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
        #endif
    }
}
