import Foundation
import AVFoundation
import MediaPlayer
import Combine

/// Central audio facade owning the `AVAudioEngine` graph and coordinating the synth, the
/// session, the pitch detector and the lock-screen transport.
///
///   SynthEngine.sourceNode -> mainMixerNode -> outputNode
///   inputNode --(tap, tuner only)--> PitchDetector
@MainActor
final class AudioEngineHost: ObservableObject {

    private(set) var engine = AVAudioEngine()
    let synth = SynthEngine()
    let sampledTanpura = SampledTanpura()
    let sampledSitar = SampledPluck(manifestName: "sitar-manifest")
    let sampledSwarmandal = SampledPluck(manifestName: "swarmandal-manifest")
    let pitch = PitchDetector()
    private let sessionManager = AudioSessionManager()

    @Published private(set) var isRunning = false
    @Published private(set) var isTuning = false

    /// Master output volume (0...1) applied to the mixer (covers synth + sampled tanpura).
    @Published var masterVolume: Float = 0.85 {
        didSet { engine.mainMixerNode.outputVolume = masterVolume }
    }

    // Lock-screen transport hooks (wired by the tanpura controller).
    var onRemoteToggle: (() -> Void)?
    var onRemoteStop: (() -> Void)?
    /// Called after an interruption ends and the system suggests resuming.
    var onShouldResume: (() -> Void)?

    private var sourceNode: AVAudioSourceNode?
    private let graphSampleRate: Double = 48_000

    init() {
        // The audio graph is built lazily on first start (ensureGraphBuilt), AFTER the
        // .playback session is active. Building/preparing the engine here at launch — under
        // the default `soloAmbient` session — poisons the device's audio I/O so it reports
        // `isRunning == true` yet emits no sound (works in the Simulator, silent on device).
        wireSession()
        setupRemoteCommands()
    }

    private var graphBuilt = false
    private var configObserver: NSObjectProtocol?
    /// Build the graph exactly once, after the session is active — AND on a FRESH AVAudioEngine.
    /// The instance created at launch (under the default soloAmbient session) keeps a poisoned
    /// RemoteIO output unit that renders internally but drives NO hardware. Confirmed on device:
    /// the live engine tanpura was silent while an AVAudioPlayer playback of the same recording
    /// was audible — speaker/route/session are fine, the engine's output unit is the fault.
    /// A fresh engine, constructed now that .playback is active, binds RemoteIO to the live route.
    private func ensureGraphBuilt() {
        guard !graphBuilt else { return }
        engine = AVAudioEngine()
        // Rebuild the terminal mixer->output edge whenever the IO unit reconfigures (session
        // activation, sample-rate change, route change). Connections made before the IO settled
        // get invalidated; without this listener the engine runs but emits no hardware sound.
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.engine.connect(self.engine.mainMixerNode, to: self.engine.outputNode, format: nil)
                if self.isRunning && !self.engine.isRunning {
                    self.engine.prepare()
                    try? self.engine.start()
                }
            }
        }
        buildGraph()
        graphBuilt = true
    }

    private func buildGraph() {
        let mixer = engine.mainMixerNode
        let output = engine.outputNode
        // prepare() FIRST so RemoteIO binds to the LIVE route and outputNode reports its REAL
        // format. Reading outputNode.outputFormat before prepare() returns a placeholder; pinning
        // the mixer->output edge to that leaves the graph rendering internally (the mixer tap sees
        // signal) while RemoteIO drives NO hardware — the exact device-silent bug we're fixing.
        engine.prepare()
        let hwFormat = output.outputFormat(forBus: 0)
        let sr = hwFormat.sampleRate > 0 ? hwFormat.sampleRate : graphSampleRate
        let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!

        // format: nil -> the engine auto-negotiates the terminal edge against the real, live
        // RemoteIO format at connect time, never a value captured from a stale/un-prepared engine.
        engine.connect(mixer, to: output, format: nil)

        let node = synth.makeSourceNode(sampleRate: sr)
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: mixer, format: format)
        sampledTanpura.attach(to: engine, mixer: mixer, graphSampleRate: sr)
        sampledSitar.attach(to: engine, mixer: mixer, graphSampleRate: sr)
        sampledSwarmandal.attach(to: engine, mixer: mixer, graphSampleRate: sr)
        mixer.outputVolume = masterVolume
    }

    private func wireSession() {
        sessionManager.onInterruptionBegan = { [weak self] in
            Task { @MainActor in self?.isRunning = false }
        }
        sessionManager.onInterruptionEnded = { [weak self] shouldResume in
            Task { @MainActor in
                guard let self else { return }
                if shouldResume {
                    self.restartEngine()
                    self.onShouldResume?()
                }
            }
        }
        sessionManager.onRouteChange = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.isRunning && !self.engine.isRunning {
                    self.restartEngine()
                }
            }
        }
    }

    var isUsingHeadphones: Bool { sessionManager.isUsingHeadphones }

    // MARK: - Lifecycle

    /// Configure for playback and start the engine if needed (idempotent).
    func ensureStarted() {
        if !isTuning { sessionManager.configureForPlayback() }   // active .playback FIRST,
        ensureGraphBuilt()                                       // ...then build the graph under it
        if !engine.isRunning {
            engine.prepare()
            do { try engine.start() } catch { print("[Audio] start failed: \(error)") }
        }
        isRunning = engine.isRunning
    }

    // DBG: one-shot startup diagnostic. Plays a plain 440 Hz tone through the FULL output
    // path (synth source -> mainMixer -> outputNode -> hardware) and logs the session route,
    // sample-rate/format, setActive result and measured internal peak to Documents/audio-diag.txt.
    // The tone is the listening test; the file is the technical truth. Remove after diagnosis.
    func runStartupDiagnostic() {
        ensureStarted()   // real path: active .playback -> build graph under it -> start

        masterVolume = 0.9
        setReference(frequency: 440, gain: 0.7)   // loud, simple sine — same path as the tanpura

        let mixer = engine.mainMixerNode
        let peak = PeakBox()
        let fmt = mixer.outputFormat(forBus: 0)
        mixer.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buf, _ in
            guard let ch = buf.floatChannelData?[0] else { return }
            var p: Float = 0
            for i in 0..<Int(buf.frameLength) { p = max(p, abs(ch[i])) }
            if p > peak.value { peak.value = p }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self else { return }
            mixer.removeTap(onBus: 0)
            let outFmt = self.engine.outputNode.outputFormat(forBus: 0)
            let mixFmt = self.engine.mainMixerNode.outputFormat(forBus: 0)
            let dump = """
            === AUDIO DIAGNOSTIC ===
            \(self.sessionManager.sessionDiagnostics())
            engine.isRunning=\(self.engine.isRunning)
            outputNode.format: sr=\(outFmt.sampleRate) ch=\(outFmt.channelCount)
            mainMixer.format: sr=\(mixFmt.sampleRate) ch=\(mixFmt.channelCount)
            mixer.outputVolume=\(self.engine.mainMixerNode.outputVolume)
            measuredPeak(2s 440Hz tone)=\(peak.value)
            ========================
            """
            self.setReference(frequency: 440, gain: 0)
            let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("audio-diag.txt")
            try? dump.write(to: url, atomically: true, encoding: .utf8)
            print(dump)
        }
    }

    // DBG: OBJECTIVE speaker test — no human listening. Uses the tuner's proven
    // .playAndRecord+speaker path, plays a 440 Hz tone, and records it back through the mic.
    // Compares mic RMS with the tone OFF (baseline) vs ON. A high ratio => the speaker is
    // physically emitting sound; ~1 => the speaker is silent. Writes Documents/mic-test.txt.
    func runSpeakerMicTest() {
        sessionManager.requestRecordPermission { [weak self] granted in
            guard let self else { return }
            guard granted else { self.writeMicTest("mic permission: DENIED — cannot run objective test"); return }

            self.sessionManager.configureForTuning()    // .playAndRecord + speaker (the tuner's path)
            self.ensureGraphBuilt()
            self.isTuning = true
            if self.engine.isRunning { self.engine.stop() }
            self.engine.prepare()
            do { try self.engine.start() } catch { self.writeMicTest("engine start failed: \(error)"); return }

            let box = MicBox()
            let input = self.engine.inputNode
            let fmt = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: fmt) { buf, _ in
                guard let ch = buf.floatChannelData?[0] else { return }
                let n = Int(buf.frameLength); guard n > 0 else { return }
                var sum: Float = 0
                for i in 0..<n { sum += ch[i] * ch[i] }
                let rms = (sum / Float(n)).squareRoot()
                if box.tonePhase { box.toneSum += rms; box.toneN += 1 }
                else            { box.baseSum += rms; box.baseN += 1 }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                self.masterVolume = 0.95
                self.setReference(frequency: 440, gain: 0.9)   // loud tone out the speaker
                box.tonePhase = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                input.removeTap(onBus: 0)
                self.setReference(frequency: 440, gain: 0)
                let baseRMS = box.baseN > 0 ? box.baseSum / Float(box.baseN) : 0
                let toneRMS = box.toneN > 0 ? box.toneSum / Float(box.toneN) : 0
                let ratio = baseRMS > 0 ? toneRMS / baseRMS : 0
                let verdict = ratio > 3 ? "SPEAKER EMITS SOUND (mic clearly heard the tone)"
                            : ratio > 1.5 ? "WEAK/PARTIAL output"
                            : "SPEAKER SILENT (mic heard nothing extra)"
                let dump = """
                === SPEAKER MIC TEST ===
                \(self.sessionManager.sessionDiagnostics())
                baselineMicRMS(tone off)=\(baseRMS)  samples=\(box.baseN)
                toneMicRMS(440 on)=\(toneRMS)  samples=\(box.toneN)
                ratio(tone/baseline)=\(ratio)
                VERDICT=\(verdict)
                ========================
                """
                self.writeMicTest(dump)
                print(dump)
                // restore normal playback so the app stays usable
                self.isTuning = false
                self.sessionManager.configureForPlayback()
                self.restartEngine()
            }
        }
    }

    private func writeMicTest(_ text: String) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("mic-test.txt")
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func restartEngine() {
        // engine.stop() tears down the input tap, so remove + reinstall it explicitly.
        if pitch.isRunning { pitch.stop(engine: engine) }
        if engine.isRunning { engine.stop() }
        engine.prepare()
        do { try engine.start() } catch { print("[Audio] restart failed: \(error)") }
        isRunning = engine.isRunning
        guard isRunning else { return }
        sampledTanpura.restartIfNeeded()
        if isTuning { pitch.start(engine: engine) }   // survive route/interruption restarts
    }

    // MARK: - Sampled tanpura passthrough

    func playSampledTanpura(saHz: Double, tuning: SampledTanpura.Tuning, tempo: Float, volume: Float) {
        ensureStarted()
        sampledTanpura.play(saHz: saHz, tuning: tuning, tempo: tempo, volume: volume)
    }

    func stopSampledTanpura() { sampledTanpura.stop() }
    func setSampledTanpuraSa(_ hz: Double) { sampledTanpura.setSa(hz) }
    func setSampledTanpuraTuning(_ tuning: SampledTanpura.Tuning) { sampledTanpura.setTuning(tuning) }
    func setSampledTanpuraTempo(_ tempo: Float) { sampledTanpura.setTempo(tempo) }

    /// Stop all sound and the engine (e.g. user stops everything).
    func stopAll() {
        synth.allNotesOff()
        synth.stopReference()
        if engine.isRunning { engine.stop() }
        isRunning = false
        clearNowPlaying()
    }

    // MARK: - Synthesis passthrough

    func pluck(frequency: Double, amplitude: Float, brightness: Float, jawari: Float, decay: Float) {
        synth.pluck(frequency: frequency, amplitude: amplitude,
                    brightness: brightness, jawari: jawari, decay: decay)
    }

    /// Real-sample sitar note (Riyaz, Notation). `isSitarLoaded` is false until the bank is
    /// bundled, so callers fall back to the synth and nothing goes silent meanwhile.
    func pluckSitar(frequency: Double, amplitude: Float) {
        sampledSitar.pluck(targetHz: frequency, amplitude: amplitude)
    }
    var isSitarLoaded: Bool { sampledSitar.isLoaded }

    /// Real-sample swarmandal note (Swarmandal tab). Same fallback contract.
    func pluckSwarmandal(frequency: Double, amplitude: Float) {
        sampledSwarmandal.pluck(targetHz: frequency, amplitude: amplitude)
    }
    var isSwarmandalLoaded: Bool { sampledSwarmandal.isLoaded }

    // MARK: - Record / playback verification

    private let mixRecorder = MixRecorder()
    private var verifyPlayer: AVAudioPlayer?   // strong ref: AVAudioPlayer is silent if released
    @Published private(set) var isRecordingMix = false

    /// Capture whatever the app is generating (tanpura, sitar/alankar, swarmandal, notation —
    /// anything reaching mainMixerNode) to a .caf in Documents. Call after a feature is playing.
    func startRecording() {
        ensureStarted()                 // active .playback -> build graph -> start engine
        guard !isRecordingMix else { return }
        isRecordingMix = mixRecorder.start(tapping: engine.mainMixerNode)
    }

    /// Stop recording and write Documents/record-summary.txt (peak/RMS/duration + verdict).
    @discardableResult
    func stopRecording() -> URL? {
        guard isRecordingMix else { return nil }
        isRecordingMix = false
        return mixRecorder.stop()
    }

    /// Play the last recording through AVAudioPlayer — a path INDEPENDENT of the AVAudioEngine
    /// output unit. Stops the engine first, so audible playback proves the speaker/route/session
    /// are healthy and isolates any remaining fault to the engine's output path.
    func playLastRecording() {
        guard let url = mixRecorder.fileURL,
              FileManager.default.fileExists(atPath: url.path) else {
            print("[Audio] no recording to play")
            return
        }
        if isRecordingMix { _ = stopRecording() }
        if engine.isRunning { engine.stop() }
        isRunning = false
        sessionManager.configureForPlayback()
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            verifyPlayer = player        // keep alive for the duration of playback
            print("[Audio] AVAudioPlayer playing \(url.lastPathComponent), dur=\(player.duration)s")
        } catch {
            print("[Audio] AVAudioPlayer failed: \(error)")
        }
    }

    func stopPlayback() {
        verifyPlayer?.stop()
        verifyPlayer = nil
    }

    // DBG: one-shot launch self-test for "record the music and play it back to confirm".
    // Plays the real tanpura (live engine output), records it to a .caf, then plays the
    // recording back via AVAudioPlayer (a path independent of the engine output unit) and
    // writes Documents/record-summary.txt. Outcomes when the app is opened:
    //   • hear the LIVE tanpura (first ~4s)        -> engine output path is fixed.
    //   • hear ONLY the playback (after ~4.4s)     -> engine still broken, but speaker/route OK.
    //   • hear nothing, summary peak>0.02          -> session/route issue, not the graph.
    func runRecordPlaybackSelfTest() {
        playSampledTanpura(saHz: 138.59, tuning: .saPa, tempo: 1.0, volume: 0.9)  // the music
        startRecording()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self else { return }
            _ = self.stopRecording()        // writes record-summary.txt
            self.stopSampledTanpura()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.playLastRecording()    // AVAudioPlayer, independent of the engine
            }
        }
    }

    func silence() { synth.allNotesOff() }

    func setReference(frequency: Double, gain: Float = 0.5) {
        synth.setReference(frequency: frequency, gain: gain)
    }

    func stopReference() { synth.stopReference() }

    // MARK: - Tuner mode

    /// Switch to record+play, (re)start the engine and begin pitch analysis.
    func startTuning(_ completion: @escaping (_ granted: Bool) -> Void) {
        sessionManager.requestRecordPermission { [weak self] granted in
            guard let self else { return }
            guard granted else { completion(false); return }
            self.sessionManager.configureForTuning()
            self.ensureGraphBuilt()         // build under the active session, never at launch
            self.isTuning = true            // set first so restartEngine installs the mic tap
            self.restartEngine()
            completion(self.pitch.isRunning)
        }
    }

    func stopTuning() {
        guard isTuning else { return }
        isTuning = false                    // so restartEngine won't reinstall the tap
        if pitch.isRunning { pitch.stop(engine: engine) }
        synth.stopReference()
        sessionManager.configureForPlayback()
        restartEngine()
    }

    // MARK: - Now Playing / remote transport

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.onRemoteToggle?(); return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.onRemoteToggle?(); return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.onRemoteToggle?(); return .success
        }
        center.stopCommand.addTarget { [weak self] _ in
            self?.onRemoteStop?(); return .success
        }
    }

    func updateNowPlaying(title: String, detail: String, isPlaying: Bool) {
        var info = [String: Any]()
        info[MPMediaItemPropertyTitle] = title
        info[MPMediaItemPropertyArtist] = detail
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }
}

/// DBG: mutable box for the diagnostic peak meter (written on the audio thread, read on main —
/// benign race, diagnostic only). Remove with `runStartupDiagnostic`.
private final class PeakBox {
    var value: Float = 0
}

/// DBG: accumulator for the objective speaker/mic test (written on the audio thread, read on
/// main — benign race, diagnostic only).
private final class MicBox {
    var tonePhase = false
    var baseSum: Float = 0; var baseN = 0
    var toneSum: Float = 0; var toneN = 0
}
