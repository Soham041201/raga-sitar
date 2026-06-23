import Foundation

/// A small, fast, allocation-free pseudo-random generator for per-pluck variation.
/// Avoids touching the system RNG (which can lock/syscall) on the audio thread.
struct XorShift32 {
    var state: UInt32
    init(seed: UInt32) { state = seed == 0 ? 0x9E3779B9 : seed }
    mutating func nextFloat() -> Float {        // [-1, 1)
        var x = state
        x ^= x << 13
        x ^= x >> 17
        x ^= x << 5
        state = x
        return Float(x) * (2.0 / 4294967296.0) - 1.0
    }
}

/// A single plucked-string voice rendered by **additive synthesis**.
///
/// A tanpura/swarmandal note is, perceptually, a rich harmonic series whose upper
/// partials shimmer (the jawari bridge keeps feeding them) and whose strings beat gently
/// against one another. Additive synthesis models exactly that and avoids the harsh,
/// sterile artefacts of a naive Karplus-Strong nonlinearity:
///
///  - many partials with a warm spectral tilt,
///  - a jawari "shimmer" formant that lifts a band of high harmonics (tanpura only),
///  - per-partial natural decay (highs fade first, the warm core sustains),
///  - a soft attack (no click),
///  - a touch of inharmonicity + a per-pluck detune so unison strings *beat*.
///
/// Per-partial state lives in contiguous buffers owned by `SynthEngine`; the struct is
/// mutated in place inside the render loop via an `UnsafeMutableBufferPointer`.
struct AdditiveVoice {
    let phase: UnsafeMutablePointer<Float>   // 0..1 per partial
    let inc: UnsafeMutablePointer<Float>     // phase increment per sample
    let amp: UnsafeMutablePointer<Float>     // current amplitude per partial
    let dec: UnsafeMutablePointer<Float>     // per-sample decay multiplier per partial
    let maxPartials: Int

    let sine: UnsafePointer<Float>           // shared sine wavetable
    let sineSize: Int
    let sineMask: Int

    var count = 0
    var active = false
    var gain: Float = 0
    var attack: Float = 0
    var attackInc: Float = 0
    var env: Float = 0
    var rng: XorShift32

    init(phase: UnsafeMutablePointer<Float>, inc: UnsafeMutablePointer<Float>,
         amp: UnsafeMutablePointer<Float>, dec: UnsafeMutablePointer<Float>,
         maxPartials: Int, sine: UnsafePointer<Float>, sineSize: Int, seed: UInt32) {
        self.phase = phase
        self.inc = inc
        self.amp = amp
        self.dec = dec
        self.maxPartials = maxPartials
        self.sine = sine
        self.sineSize = sineSize
        self.sineMask = sineSize - 1
        self.rng = XorShift32(seed: seed)
    }

    /// Excite a fresh pluck.
    /// - jawari 0…1 controls the high-harmonic shimmer (tanpura ≈ 0.6, swarmandal = 0).
    /// - brightness 0…1 tilts the overall spectrum.
    /// - decayT60 is the fundamental's −60 dB time in seconds.
    mutating func pluck(frequency: Float, sampleRate: Float, amplitude: Float,
                        brightness: Float, jawari: Float, decayT60: Float) {
        let sr = sampleRate
        let nyquist = sr * 0.46
        let ln1000: Float = 6.907755

        // Per-pluck detune (±~0.06%) so near-unison strings beat slowly.
        let detune = 1.0 + rng.nextFloat() * 0.0006
        let f0 = max(frequency, 20) * detune

        let b = min(max(brightness, 0), 1)
        let jw = min(max(jawari, 0), 1)
        let tilt = 0.85 + (1 - b) * 0.65          // darker => steeper rolloff
        let shimmerPeak = 7 + 9 * jw              // jawari formant centre (harmonic #)
        let shimmerWidth: Float = 5.5
        let decRolloff = 0.11 - 0.05 * jw         // smaller => highs sustain longer

        var k = 0
        var total: Float = 0
        var p = 1
        while p <= maxPartials {
            let fp = f0 * Float(p) * (1.0 + 0.0002 * Float(p))   // slight inharmonicity
            if fp >= nyquist { break }

            var a = 1.0 / powf(Float(p), tilt)
            if jw > 0 {
                let d = (Float(p) - shimmerPeak) / shimmerWidth
                a += jw * 0.8 * expf(-d * d)
            }
            // Gently roll off the very top to avoid fizz.
            a *= 1.0 / (1.0 + powf(fp / (nyquist * 0.7), 4))

            amp[k] = a
            inc[k] = fp / sr
            phase[k] = 0.5 * (rng.nextFloat() + 1)               // random start phase

            let t60p = decayT60 / (1 + decRolloff * Float(p - 1))
            dec[k] = expf(-ln1000 / (max(t60p, 0.2) * sr))

            total += a
            k += 1
            p += 1
        }

        count = k
        let norm = total > 0 ? amplitude / total : 0
        for i in 0..<k { amp[i] *= norm }

        gain = 1.0
        attack = 0
        attackInc = 1.0 / (sr * 0.018)            // ~18 ms soft attack
        env = k > 0 ? amp[0] : 0
        active = k > 0
    }

    /// Produce one output sample and advance the partial bank.
    mutating func process() -> Float {
        var s: Float = 0
        let ts = Float(sineSize)
        let mask = sineMask
        let tbl = sine
        let n = count
        for i in 0..<n {
            var ph = phase[i] + inc[i]
            ph -= Float(Int(ph))                  // wrap to 0..1
            phase[i] = ph
            let x = ph * ts
            let xi = Int(x)
            let fr = x - Float(xi)
            let i0 = xi & mask
            let a0 = tbl[i0]
            let a1 = tbl[(i0 + 1) & mask]
            s += amp[i] * (a0 + fr * (a1 - a0))
            amp[i] *= dec[i]
        }

        if attack < 1 {
            attack += attackInc
            if attack > 1 { attack = 1 }
        }
        env = n > 0 ? amp[0] : 0
        if env < 0.00002 {
            active = false
            gain = 0
        }
        return s * attack * gain
    }
}
