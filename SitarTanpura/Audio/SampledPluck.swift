import Foundation
import AVFoundation
import os

/// One recorded note in a pluck bank.
private struct PluckSample: Decodable {
    let file: String
    let baseHz: Double      // the recorded fundamental frequency of this note
}

/// A real-sample, polyphonic plucked-string voice.
///
/// The user requires *real recorded* notes, not synthesis (the additive `SynthEngine` sounded
/// "mid"). One instance per instrument, each loaded from its own manifest:
///   • a **swarmandal** bank drives the Swarmandal tab,
///   • a **sitar** bank drives Riyaz and the Notation feature.
///
/// Each note picks the **nearest recorded pitch** — to keep the resample ratio small and the
/// timbre natural — then reads that buffer with a fractional cursor + linear interpolation,
/// advancing at `nativeSR/graphSR · targetHz/baseHz` so the note lands on the *exact*
/// (just-intonation) target frequency the rest of the app uses.
///
/// A strum or a fast alankar fires many overlapping notes, so playback is a pool of one-shot
/// voices; the oldest voice is stolen when the pool is full. The recorded sample carries its
/// own decay, so no synthetic envelope is applied. If the manifest is missing, `isLoaded` is
/// false and callers fall back to the synth.
///
///   sourceNode ──▶ mixer
final class SampledPluck {

    /// A loaded, mono, full-resolution sample buffer.
    private struct Loaded {
        let samples: [Float]
        let frames: Int
        let baseHz: Double
        let nativeSR: Double
    }

    /// A playback cursor reading one loaded buffer.
    private struct Voice {
        var sampleIdx = 0
        var cursor: Double = 0
        var step: Double = 0
        var amp: Float = 0
        var active = false
        var age: UInt64 = 0
    }

    /// A pluck request handed from a control thread to the render thread.
    private struct Cmd {
        var sampleIdx = 0
        var step: Double = 0
        var amp: Float = 0
    }

    private let manifestName: String
    private var bank: [Loaded] = []
    private(set) var isLoaded = false

    private var graphSR: Double = 48_000

    // Voice pool (plenty of headroom for a full 36-string strum).
    private let voiceCount = 48
    private var voices: [Voice]
    private var ageCounter: UInt64 = 0

    // Command ring buffer (control thread → render thread), guarded by an unfair lock the
    // render thread only ever `trylock`s, so it never blocks.
    private var cmds = [Cmd](repeating: Cmd(), count: 256)
    private var cmdHead = 0
    private var cmdTail = 0
    private var clearRequested = false
    private let lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)

    private var sourceNode: AVAudioSourceNode?
    private var limGain: Float = 1.0   // smooth output limiter state (audio thread only)

    /// - Parameter manifestName: bundle resource name (no extension) of the JSON bank, e.g.
    ///   "sitar-manifest" or "swarmandal-manifest".
    init(manifestName: String) {
        self.manifestName = manifestName
        voices = Array(repeating: Voice(), count: voiceCount)
        lock.initialize(to: os_unfair_lock())
    }

    deinit {
        lock.deinitialize(count: 1)
        lock.deallocate()
    }

    // MARK: - Setup

    func attach(to engine: AVAudioEngine, mixer: AVAudioMixerNode, graphSampleRate: Double) {
        self.graphSR = graphSampleRate
        loadBank()
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: graphSampleRate, channels: 2) else { return }
        let node = makeSourceNode()
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: mixer, format: fmt)
        isLoaded = !bank.isEmpty
    }

    private func loadBank() {
        guard let url = Bundle.main.url(forResource: manifestName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let arr = try? JSONDecoder().decode([PluckSample].self, from: data), !arr.isEmpty else {
            return
        }
        bank = arr.compactMap { load($0) }
    }

    private func load(_ s: PluckSample) -> Loaded? {
        let base = (s.file as NSString).deletingPathExtension
        let ext = (s.file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: base, withExtension: ext),
              let f = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat,
                                         frameCapacity: AVAudioFrameCount(f.length)),
              (try? f.read(into: buf)) != nil,
              let ch = buf.floatChannelData else { return nil }

        let n = Int(buf.frameLength)
        guard n >= 2, s.baseHz > 0 else { return nil }
        let chans = Int(buf.format.channelCount)
        var mono = [Float](repeating: 0, count: n)
        for i in 0..<n {
            var acc: Float = 0
            for c in 0..<chans { acc += ch[c][i] }
            mono[i] = acc / Float(max(chans, 1))
        }
        return Loaded(samples: mono, frames: n, baseHz: s.baseHz,
                      nativeSR: f.processingFormat.sampleRate)
    }

    private func makeSourceNode() -> AVAudioSourceNode {
        AVAudioSourceNode { [unowned self] _, _, frameCount, ablPtr in
            let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
            let frames = Int(frameCount)
            guard let raw0 = abl[0].mData else { return noErr }
            let ch0 = raw0.assumingMemoryBound(to: Float.self)
            let ch1: UnsafeMutablePointer<Float>
            if abl.count > 1, let raw1 = abl[1].mData {
                ch1 = raw1.assumingMemoryBound(to: Float.self)
            } else {
                ch1 = ch0
            }
            self.render(frames: frames, left: ch0, right: ch1)
            return noErr
        }
    }

    // MARK: - Control API (UI / sequencer threads)

    /// Trigger a note at an exact target frequency.
    func pluck(targetHz: Double, amplitude: Float) {
        guard !bank.isEmpty, targetHz > 0 else { return }

        // Nearest recorded pitch → smallest resample ratio → most natural tone.
        var idx = 0
        var best = Double.greatestFiniteMagnitude
        for (i, b) in bank.enumerated() {
            let d = abs(log2(targetHz / b.baseHz))
            if d < best { best = d; idx = i }
        }
        let b = bank[idx]
        let step = (b.nativeSR / graphSR) * (targetHz / b.baseHz)

        os_unfair_lock_lock(lock)
        let next = (cmdTail + 1) % cmds.count
        if next != cmdHead {
            cmds[cmdTail] = Cmd(sampleIdx: idx, step: step, amp: max(0, min(amplitude, 1)))
            cmdTail = next
        }
        os_unfair_lock_unlock(lock)
    }

    func allNotesOff() {
        os_unfair_lock_lock(lock)
        clearRequested = true
        cmdHead = cmdTail
        os_unfair_lock_unlock(lock)
    }

    // MARK: - Render thread

    private func render(frames: Int, left: UnsafeMutablePointer<Float>,
                        right: UnsafeMutablePointer<Float>) {
        drainCommands()

        let mix: Float = 0.42            // headroom so overlapping notes don't slam the limiter
        let threshold: Float = 0.9       // limiter ceiling
        let attack: Float = 0.25         // duck fast when a strum overshoots
        let release: Float = 0.0008      // recover slowly so single notes stay full
        var g = limGain

        for frame in 0..<frames {
            var sum: Float = 0
            for vi in 0..<voiceCount where voices[vi].active {
                let pos = voices[vi].cursor
                if !pos.isFinite { voices[vi].active = false; continue }
                let b = bank[voices[vi].sampleIdx]
                let i0 = Int(pos)
                if i0 < 0 || i0 >= b.frames - 1 { voices[vi].active = false; continue }
                let frac = Float(pos - Double(i0))
                let s0 = b.samples[i0]
                let s1 = b.samples[i0 + 1]
                sum += (s0 + frac * (s1 - s0)) * voices[vi].amp
                voices[vi].cursor += voices[vi].step
            }
            // Smooth peak limiter — keeps single notes at full level but pulls dense
            // strums down gracefully instead of clipping them into noise.
            var s = sum * mix
            let mag = s < 0 ? -s : s
            let target: Float = mag > threshold ? threshold / mag : 1.0
            g += (target < g ? attack : release) * (target - g)
            s *= g
            if !s.isFinite { s = 0; g = 1 }   // never feed NaN/Inf to the graph
            s = tanh(s)                        // soft-clip: smoothly saturate any residual onset
            left[frame] = s                    // overshoot instead of hard-clipping it into noise
            right[frame] = s
        }
        limGain = g
    }

    private func drainCommands() {
        guard os_unfair_lock_trylock(lock) else { return }
        if clearRequested {
            clearRequested = false
            for i in 0..<voiceCount { voices[i].active = false }
        }
        while cmdHead != cmdTail {
            let c = cmds[cmdHead]
            cmdHead = (cmdHead + 1) % cmds.count
            trigger(c)
        }
        os_unfair_lock_unlock(lock)
    }

    private func trigger(_ c: Cmd) {
        // Reuse a free voice, else steal the oldest.
        var slot = -1
        var oldestAge = UInt64.max
        var oldestIdx = 0
        for i in 0..<voiceCount {
            if !voices[i].active { slot = i; break }
            if voices[i].age < oldestAge { oldestAge = voices[i].age; oldestIdx = i }
        }
        if slot < 0 { slot = oldestIdx }
        ageCounter &+= 1
        voices[slot] = Voice(sampleIdx: c.sampleIdx, cursor: 0, step: c.step,
                             amp: c.amp, active: true, age: ageCounter)
    }
}
