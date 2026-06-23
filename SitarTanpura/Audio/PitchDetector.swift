import Foundation
import AVFoundation
import Accelerate

/// Real-time monophonic pitch detection using the McLeod Pitch Method (NSDF).
///
/// MPM/NSDF is markedly more robust than naive autocorrelation or spectral trackers for
/// a plucked, overtone-rich, slowly-decaying string with sympathetic resonance — exactly
/// the sitar case — and avoids the octave errors that plague spectral ptrack on low Sa.
/// Computed with Accelerate (vDSP); no third-party dependency.
final class PitchDetector {

    /// Called on the main thread with (frequency Hz, clarity 0...1) when a pitch is found.
    var onPitch: ((Double, Double) -> Void)?
    /// Called on the main thread when the signal is too quiet / unpitched.
    var onSilence: (() -> Void)?

    private let analysisQueue = DispatchQueue(label: "com.soham.SitarTanpura.pitch", qos: .userInitiated)
    private(set) var isRunning = false

    @discardableResult
    func start(engine: AVAudioEngine) -> Bool {
        guard !isRunning else { return true }
        let input = engine.inputNode
        // Passing nil uses the input bus's own format — robust against the 0-sample-rate
        // window right after a session category switch, which the explicit-format path missed.
        input.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
            self?.handle(buffer: buffer, sampleRate: buffer.format.sampleRate)
        }
        isRunning = true
        return true
    }

    func stop(engine: AVAudioEngine) {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        isRunning = false
    }

    private func handle(buffer: AVAudioPCMBuffer, sampleRate: Double) {
        guard sampleRate > 0 else { return }
        guard let channels = buffer.floatChannelData else { return }
        let available = Int(buffer.frameLength)
        guard available >= 1024 else {
            DispatchQueue.main.async { [weak self] in self?.onSilence?() }
            return
        }
        // A longer window gives enough periods for a stable low-Sa (Laraj ~69 Hz) estimate
        // — 2048 samples at 48 k is only ~3 periods. Cap at the tap's 4096.
        let count = min(available, 4096)
        let start = available - count
        let src = channels[0]
        var samples = [Float](repeating: 0, count: count)
        for i in 0..<count { samples[i] = src[start + i] }

        analysisQueue.async { [weak self] in
            guard let self = self else { return }
            if let (freq, clarity) = self.detect(samples, sampleRate: sampleRate) {
                DispatchQueue.main.async { self.onPitch?(freq, clarity) }
            } else {
                DispatchQueue.main.async { self.onSilence?() }
            }
        }
    }

    /// NSDF-based detection. Returns nil when the window is too quiet or unpitched.
    private func detect(_ x: [Float], sampleRate: Double) -> (Double, Double)? {
        let n = x.count
        guard n >= 512 else { return nil }
        let maxLag = n / 2

        var rms: Float = 0
        vDSP_rmsqv(x, 1, &rms, vDSP_Length(n))
        if rms < 0.006 { return nil }   // amplitude gate

        // Prefix sums of squares -> O(1) windowed energy for the NSDF denominator.
        var sq = [Float](repeating: 0, count: n)
        vDSP_vsq(x, 1, &sq, 1, vDSP_Length(n))
        var prefix = [Float](repeating: 0, count: n + 1)
        var acc: Float = 0
        for i in 0..<n { acc += sq[i]; prefix[i + 1] = acc }

        var nsdf = [Float](repeating: 0, count: maxLag)
        x.withUnsafeBufferPointer { bp in
            guard let base = bp.baseAddress else { return }
            for tau in 0..<maxLag {
                let len = n - tau
                var acf: Float = 0
                vDSP_dotpr(base, 1, base + tau, 1, &acf, vDSP_Length(len))
                let m = prefix[n - tau] + (prefix[n] - prefix[tau])
                nsdf[tau] = m > 1e-9 ? (2 * acf / m) : 0
            }
        }

        // Skip the lag-0 hump, then gather local maxima (key-maximum picking).
        var t = 1
        while t < maxLag - 1 && nsdf[t] > 0 { t += 1 }

        var globalMax: Float = 0
        var maxima: [(lag: Int, val: Float)] = []
        var i = t
        while i < maxLag - 1 {
            if nsdf[i] > nsdf[i - 1] && nsdf[i] >= nsdf[i + 1] {
                maxima.append((i, nsdf[i]))
                if nsdf[i] > globalMax { globalMax = nsdf[i] }
            }
            i += 1
        }
        // A decaying sitar pluck's fundamental NSDF peak falls below 0.5 within ~1 s while
        // overtone peaks survive; a lower gate keeps tracking the note instead of dropping to
        // silence (and the key-maximum picking below still biases toward the true fundamental).
        guard !maxima.isEmpty, globalMax >= 0.4 else { return nil }

        // First maximum above 80% of the strongest peak = the fundamental period.
        let threshold = 0.8 * globalMax
        var chosenLag = -1
        var chosenVal: Float = 0
        for m in maxima where m.val >= threshold {
            chosenLag = m.lag
            chosenVal = m.val
            break
        }
        guard chosenLag >= 1, chosenLag < maxLag - 1 else { return nil }

        // Parabolic interpolation for sub-sample period precision.
        let a = nsdf[chosenLag - 1], b = nsdf[chosenLag], c = nsdf[chosenLag + 1]
        let denom = a - 2 * b + c
        let delta = abs(denom) > 1e-9 ? 0.5 * (a - c) / denom : 0
        let period = Double(chosenLag) + Double(delta)
        guard period > 0 else { return nil }

        let freq = sampleRate / period
        guard freq >= 30, freq <= 2000 else { return nil }
        return (freq, Double(min(max(chosenVal, 0), 1)))
    }
}
