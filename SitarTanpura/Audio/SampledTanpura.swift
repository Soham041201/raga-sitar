import Foundation
import AVFoundation

/// One recorded tanpura loop in the bank.
private struct TanpuraSample: Decodable {
    let file: String
    let tuning: String     // "saPa" | "saMa"
    let semitone: Int
    let saHz: Double
}

/// Plays a real recorded acoustic tanpura, choosing the NEAREST recorded key to the user's
/// Sa so the pitch-shift is tiny (≤ ~50 cents = pristine), and switching between the Sa-Pa
/// and Sa-Ma tuning banks for the drone note. The iTabla-Pro approach: real recordings,
/// minimal processing.
///
///   player ──▶ timePitch ──▶ mainMixer
///
/// Buffers are loaded on demand (only the current key sits in RAM). timePitch shifts pitch
/// (to land on the user's exact Sa) and rate (tempo) independently.
final class SampledTanpura {

    enum Tuning: String { case saPa, saMa }

    private let player = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()

    private var samples: [TanpuraSample] = []
    private var currentBuffer: AVAudioPCMBuffer?
    private var currentFile: String?
    private var currentSampleSaHz: Double = 138.59

    private var targetSaHz: Double = 138.59
    private var targetTuning: Tuning = .saPa
    private var rate: Float = 1.0
    private var volume: Float = 0.95
    private var wantPlaying = false

    private(set) var isLoaded = false

    /// Tunings actually present in the bank (drives which drone options the UI shows).
    var availableTunings: Set<Tuning> {
        Set(samples.compactMap { Tuning(rawValue: $0.tuning) })
    }

    func attach(to engine: AVAudioEngine, mixer: AVAudioMixerNode, graphSampleRate: Double) {
        loadManifest()
        // Connect at the graph/hardware rate — NOT a hardcoded 44100. A mixer input whose rate
        // differs from the mixer/output rate can stop the device's output unit from rendering the
        // whole graph (engine.isRunning stays true but the speaker is silent — the regression).
        // AVAudioPlayerNode resamples the loaded buffers to this bus format internally.
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: graphSampleRate, channels: 2) else { return }
        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(player, to: timePitch, format: fmt)
        engine.connect(timePitch, to: mixer, format: fmt)
        isLoaded = !samples.isEmpty
    }

    private func loadManifest() {
        if let url = Bundle.main.url(forResource: "manifest", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let arr = try? JSONDecoder().decode([TanpuraSample].self, from: data), !arr.isEmpty {
            samples = arr
        } else if Bundle.main.url(forResource: "TanpuraAcousticCsharp", withExtension: "wav") != nil {
            // Fallback: the single bundled CC0 C# loop.
            samples = [TanpuraSample(file: "TanpuraAcousticCsharp.wav", tuning: "saPa", semitone: 1, saHz: 138.73)]
        }
    }

    /// Nearest recorded sample for a target Sa + tuning, minimising the residual
    /// (octave-folded) pitch shift.
    private func nearest(saHz: Double, tuning: Tuning) -> TanpuraSample? {
        var pool = samples.filter { $0.tuning == tuning.rawValue }
        if pool.isEmpty { pool = samples }
        guard !pool.isEmpty else { return nil }
        func residualCents(_ s: TanpuraSample) -> Double {
            let c = 1200 * log2(saHz / s.saHz)
            return abs(c - 1200 * (c / 1200).rounded())
        }
        return pool.min { residualCents($0) < residualCents($1) }
    }

    private func makeBuffer(_ file: String) -> AVAudioPCMBuffer? {
        let base = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: base, withExtension: ext),
              let f = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat,
                                         frameCapacity: AVAudioFrameCount(f.length)) else { return nil }
        try? f.read(into: buf)
        return buf
    }

    private func applyPitch() {
        // nearest() picks the key with the smallest octave-folded residual, so apply only
        // that residual (≤ ~50 cents) — never a full-octave stretch that would smear the tone.
        let raw = 1200 * log2(targetSaHz / currentSampleSaHz)
        let folded = raw - 1200 * (raw / 1200).rounded()
        timePitch.pitch = Float(max(-600, min(600, folded)))
    }

    /// Ensure the buffer for the current target is loaded; returns true if it changed.
    @discardableResult
    private func ensureBuffer() -> Bool {
        guard let s = nearest(saHz: targetSaHz, tuning: targetTuning) else { return false }
        if s.file == currentFile, currentBuffer != nil { return false }
        guard let buf = makeBuffer(s.file) else { return false }
        currentBuffer = buf
        currentFile = s.file
        currentSampleSaHz = s.saHz
        return true
    }

    private func schedule() {
        guard let buf = currentBuffer else { return }
        player.stop()
        player.scheduleBuffer(buf, at: nil, options: [.loops], completionHandler: nil)
        player.play()
    }

    // MARK: - Control

    func play(saHz: Double, tuning: Tuning, tempo: Float, volume: Float) {
        guard isLoaded else { return }
        targetSaHz = saHz
        targetTuning = tuning
        rate = max(0.5, min(1.6, tempo))
        self.volume = max(0, min(1, volume))
        wantPlaying = true
        ensureBuffer()
        applyPitch()
        timePitch.rate = rate
        player.volume = self.volume
        schedule()
    }

    func setSa(_ hz: Double) {
        targetSaHz = hz
        guard wantPlaying else { return }
        if ensureBuffer() { schedule() }   // crossed into a different key → reload
        applyPitch()
    }

    func setTuning(_ tuning: Tuning) {
        targetTuning = tuning
        guard wantPlaying else { return }
        if ensureBuffer() { schedule() }
        applyPitch()
    }

    func setTempo(_ tempo: Float) {
        rate = max(0.5, min(1.6, tempo))
        timePitch.rate = rate
    }

    func setVolume(_ v: Float) {
        volume = max(0, min(1, v))
        player.volume = volume
    }

    func stop() {
        wantPlaying = false
        player.stop()
    }

    func restartIfNeeded() {
        guard wantPlaying, currentBuffer != nil else { return }
        schedule()
    }

    var isPlaying: Bool { wantPlaying }
}
