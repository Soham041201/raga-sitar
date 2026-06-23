import Foundation
import Combine
#if canImport(UIKit)
import UIKit
#endif

/// Live reading shown on the tuner needle.
struct TunerReading {
    var frequency: Double = 0
    var cents: Double = 0          // signed deviation from the nearest swara target
    var swaraLabel: String = "—"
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

    @Published var gharana: Gharana = .maihar { didSet { rebuild(); tarabCount = gharana.defaultTarabCount } }
    @Published var tarabCount: Int = Gharana.maihar.defaultTarabCount { didSet { rebuild() } }

    @Published private(set) var mainStrings: [SitarString] = []
    @Published private(set) var tarabStrings: [SitarString] = []

    @Published private(set) var isListening = false
    @Published private(set) var reading = TunerReading()
    /// The string the player is currently tuning (drives octave snapping + highlight).
    @Published var selectedStringID: UUID?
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
    private var driftStreakPitchClass = -1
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
        if !watchEnabled {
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

        // Octave-snap toward the selected string's target to defeat octave errors
        // (only when a specific string is being tuned).
        var freq = rawFreq
        if guidedListening, let target = string(for: selectedStringID).map({ frequency(for: $0) }), target > 0 {
            while freq / target > 1.5 { freq /= 2 }
            while target / freq > 1.5 { freq *= 2 }
        }

        // Median-of-N smoothing.
        freqHistory.append(freq)
        if freqHistory.count > historyLength { freqHistory.removeFirst() }
        let smoothed = freqHistory.sorted()[freqHistory.count / 2]

        let sa = music.saFrequency
        let mode = music.tuningMode
        let result = Tuning.nearestSwara(freq: smoothed, saHz: sa, mode: mode)
        let swara = Swara(offset: result.pitchClass)

        var r = TunerReading()
        r.frequency = smoothed
        r.cents = result.cents
        r.swaraLabel = Saptak.decoratedSargam(forOffset: result.pitchClass + 12 * result.octave)
        r.noteName = WesternNote.name(forSwara: swara, saChromatic: music.saChromatic)
        r.clarity = clarity
        r.hasSignal = true
        r.inTune = abs(result.cents) <= tolerance
        reading = r

        if watchEnabled { evaluateDrift(pitchClass: result.pitchClass, cents: result.cents, clarity: clarity) }
    }

    /// Raise an alarm when the same note reads off-pitch for several stable frames.
    private func evaluateDrift(pitchClass: Int, cents: Double, clarity: Double) {
        guard clarity >= 0.7 else { return }   // only trust strong, stable readings
        if abs(cents) > driftThreshold {
            if pitchClass == driftStreakPitchClass {
                driftStreak += 1
            } else {
                driftStreakPitchClass = pitchClass
                driftStreak = 1
            }
            if driftStreak >= 4 && Date().timeIntervalSince(lastAlarmTime) > 4.0 {
                lastAlarmTime = Date()
                let label = Saptak.decoratedSargam(forOffset: pitchClass)
                driftAlert = DriftAlert(swaraLabel: label, cents: cents)
                fireHaptic()
            }
        } else {
            // Note is acceptable — relax the streak.
            if pitchClass == driftStreakPitchClass { driftStreak = 0 }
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
