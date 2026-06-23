import Foundation
import AVFoundation
import os

/// A pluck request handed from a control thread to the audio render thread.
private struct PluckCommand {
    var frequency: Float = 0
    var amplitude: Float = 0
    var brightness: Float = 0
    var jawari: Float = 0
    var decay: Float = 0
}

/// Polyphonic additive synthesiser feeding a single `AVAudioSourceNode`.
///
/// All three instruments share one instance: each pluck carries its own timbre (the
/// tanpura passes a jawari shimmer depth, the swarmandal passes 0), so drone and strum can
/// sound together. A separate reference oscillator provides the tuner's "tap to hear" tone.
///
/// Threading: control threads enqueue plucks under an `os_unfair_lock`; the audio thread
/// drains the queue with `trylock` so it never blocks. Partial state lives in contiguous
/// Float buffers mutated in place through an `UnsafeMutableBufferPointer` of value structs.
final class SynthEngine {

    private(set) var sampleRate: Double = 48_000

    /// Internal headroom before the soft-clip; the user volume lives on the mixer.
    var masterGain: Float = 1.0

    // Voice pool ------------------------------------------------------------
    private let voiceCount = 24
    private let maxPartials = 48
    private var voices: [AdditiveVoice]
    private let phaseBuf: UnsafeMutablePointer<Float>
    private let incBuf: UnsafeMutablePointer<Float>
    private let ampBuf: UnsafeMutablePointer<Float>
    private let decBuf: UnsafeMutablePointer<Float>

    // Shared sine wavetable -------------------------------------------------
    private let sineSize = 4096
    private let sineTable: UnsafeMutablePointer<Float>

    // Command ring buffer ---------------------------------------------------
    private var commands = [PluckCommand](repeating: PluckCommand(), count: 128)
    private var cmdHead = 0
    private var cmdTail = 0
    private var clearRequested = false
    private let lock: UnsafeMutablePointer<os_unfair_lock>

    // Reference oscillator --------------------------------------------------
    private var refPhase: Float = 0
    private var refFreq: Float = 220
    private var refTargetFreq: Float = 220
    private var refGain: Float = 0
    private var refTargetGain: Float = 0

    // Master smoothing + tone ----------------------------------------------
    private var currentMaster: Float = 1.0
    private var lpState: Float = 0

    init() {
        let block = voiceCount * maxPartials
        phaseBuf = UnsafeMutablePointer<Float>.allocate(capacity: block); phaseBuf.initialize(repeating: 0, count: block)
        incBuf = UnsafeMutablePointer<Float>.allocate(capacity: block); incBuf.initialize(repeating: 0, count: block)
        ampBuf = UnsafeMutablePointer<Float>.allocate(capacity: block); ampBuf.initialize(repeating: 0, count: block)
        decBuf = UnsafeMutablePointer<Float>.allocate(capacity: block); decBuf.initialize(repeating: 0, count: block)

        sineTable = UnsafeMutablePointer<Float>.allocate(capacity: sineSize)
        for i in 0..<sineSize {
            sineTable[i] = sinf(2.0 * Float.pi * Float(i) / Float(sineSize))
        }

        lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())

        voices = []
        voices.reserveCapacity(voiceCount)
        for i in 0..<voiceCount {
            let off = i * maxPartials
            voices.append(AdditiveVoice(phase: phaseBuf.advanced(by: off),
                                        inc: incBuf.advanced(by: off),
                                        amp: ampBuf.advanced(by: off),
                                        dec: decBuf.advanced(by: off),
                                        maxPartials: maxPartials,
                                        sine: UnsafePointer(sineTable),
                                        sineSize: sineSize,
                                        seed: UInt32(i) &* 2654435761 &+ 1))
        }
    }

    deinit {
        let block = voiceCount * maxPartials
        phaseBuf.deinitialize(count: block); phaseBuf.deallocate()
        incBuf.deinitialize(count: block); incBuf.deallocate()
        ampBuf.deinitialize(count: block); ampBuf.deallocate()
        decBuf.deinitialize(count: block); decBuf.deallocate()
        sineTable.deinitialize(count: sineSize); sineTable.deallocate()
        lock.deinitialize(count: 1); lock.deallocate()
    }

    // MARK: - Source node

    func makeSourceNode(sampleRate: Double) -> AVAudioSourceNode {
        self.sampleRate = sampleRate
        return AVAudioSourceNode { [unowned self] _, _, frameCount, ablPtr in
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
            self.render(frameCount: frames, left: ch0, right: ch1)
            return noErr
        }
    }

    // MARK: - Control API (UI / sequencer threads)

    func pluck(frequency: Double, amplitude: Float, brightness: Float,
               jawari: Float, decay: Float) {
        os_unfair_lock_lock(lock)
        let next = (cmdTail + 1) % commands.count
        if next != cmdHead {
            commands[cmdTail] = PluckCommand(frequency: Float(frequency),
                                             amplitude: amplitude,
                                             brightness: brightness,
                                             jawari: jawari,
                                             decay: decay)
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

    func setReference(frequency: Double, gain: Float) {
        refTargetFreq = Float(max(frequency, 20))
        refTargetGain = max(0, min(gain, 1))
    }

    func stopReference() { refTargetGain = 0 }

    // MARK: - Render thread

    private func render(frameCount: Int, left: UnsafeMutablePointer<Float>,
                        right: UnsafeMutablePointer<Float>) {
        drainCommands()

        let sr = Float(sampleRate)
        let twoPi = 2.0 * Float.pi
        let mix: Float = 0.26
        let refSmooth: Float = 0.0008
        let masterSmooth: Float = 0.0009
        let lpCoeff: Float = 0.62          // ~7.5 kHz one-pole, tames any fizz

        var phase = refPhase
        var rGain = refGain
        var rFreq = refFreq
        var cm = currentMaster
        var lp = lpState
        let target = masterGain
        let rTargetGain = refTargetGain
        let rTargetFreq = refTargetFreq

        voices.withUnsafeMutableBufferPointer { vp in
            for frame in 0..<frameCount {
                var sum: Float = 0
                for vi in 0..<vp.count where vp[vi].active {
                    sum += vp[vi].process()
                }
                sum *= mix

                rGain += refSmooth * (rTargetGain - rGain)
                rFreq += refSmooth * (rTargetFreq - rFreq)
                if rGain > 0.0002 {
                    phase += twoPi * rFreq / sr
                    if phase > twoPi { phase -= twoPi }
                    let f1 = sin(phase)
                    let f2 = sin(2 * phase) * 0.28
                    let f3 = sin(3 * phase) * 0.13
                    sum += (f1 + f2 + f3) * rGain * 0.5
                }

                cm += masterSmooth * (target - cm)
                var out = sum * cm
                lp += lpCoeff * (out - lp)        // gentle master low-pass
                out = lp
                out = tanh(out)                    // soft-clip safety
                left[frame] = out
                right[frame] = out
            }
        }

        refPhase = phase
        refGain = rGain
        refFreq = rFreq
        currentMaster = cm
        lpState = lp
    }

    private func drainCommands() {
        guard os_unfair_lock_trylock(lock) else { return }
        if clearRequested {
            clearRequested = false
            for i in 0..<voices.count {
                voices[i].active = false
                voices[i].gain = 0
                voices[i].env = 0
            }
        }
        while cmdHead != cmdTail {
            let c = commands[cmdHead]
            cmdHead = (cmdHead + 1) % commands.count
            triggerVoice(c)
        }
        os_unfair_lock_unlock(lock)
    }

    private func triggerVoice(_ c: PluckCommand) {
        var idx = -1
        var lowestEnv: Float = .greatestFiniteMagnitude
        for i in 0..<voices.count {
            if !voices[i].active { idx = i; break }
            if voices[i].env < lowestEnv { lowestEnv = voices[i].env; idx = i }
        }
        guard idx >= 0 else { return }
        voices[idx].pluck(frequency: c.frequency,
                          sampleRate: Float(sampleRate),
                          amplitude: c.amplitude,
                          brightness: c.brightness,
                          jawari: c.jawari,
                          decayT60: c.decay)
    }
}
