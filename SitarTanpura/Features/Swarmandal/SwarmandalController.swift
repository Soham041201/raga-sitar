import Foundation
import Combine

/// One string of the swarmandal.
struct SwarString: Identifiable, Hashable {
    let id: Int
    let offset: Int         // semitones from madhya Sa
    let frequency: Double
    let label: String       // register-decorated sargam
    let isSa: Bool
}

/// Builds and plays the swarmandal: an ordered, ascending array of *in-raga* pitches.
///
/// Only the swaras of the selected raga appear (varjit swaras are omitted entirely — not
/// shown as disabled strings), so any strum or sweep is always melodically valid. Sa is
/// duplicated at each octave boundary so glissandi land on the tonic.
@MainActor
final class SwarmandalController: ObservableObject {

    @Published private(set) var strings: [SwarString] = []
    /// 21 (≈3 octaves) default, or 36 for a wider pro layout.
    @Published var stringCount: Int = 21 { didSet { rebuild() } }
    /// Lowest octave offset from madhya Sa (-1 starts at mandra Sa).
    private let lowestOctave = -1

    private let music: MusicState
    private let host: AudioEngineHost
    private var cancellables = Set<AnyCancellable>()

    init(music: MusicState, host: AudioEngineHost) {
        self.music = music
        self.host = host

        // Strings depend on raga (which notes), Sa (frequencies) and mode (JI/ET). Deliver
        // on main so rebuild() reads the committed values, not stale pre-willSet ones.
        Publishers.CombineLatest3(music.$selectedRaga, music.$saFrequency, music.$tuningMode)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _ in self?.rebuild() }
            .store(in: &cancellables)

        rebuild()
    }

    /// Recompute string pitches from (Sa + raga + mode).
    func rebuild() {
        let set = music.selectedRaga.degrees.sorted()
        guard !set.isEmpty else { strings = []; return }

        var offsets: [Int] = []
        var octave = lowestOctave
        outer: while offsets.count < stringCount {
            for degree in set {
                offsets.append(degree + 12 * octave)
                if offsets.count >= stringCount { break outer }
            }
            octave += 1
            if octave > lowestOctave + 8 { break }   // safety
        }

        strings = offsets.enumerated().map { idx, off in
            SwarString(id: idx,
                       offset: off,
                       frequency: music.frequency(forOffset: off),
                       label: Saptak.decoratedSargam(forOffset: off),
                       isSa: ((off % 12) + 12) % 12 == 0)
        }
    }

    // MARK: - Playing

    func ensureStarted() { host.ensureStarted() }

    /// Pluck a single string.
    func pluck(stringID: Int, amplitude: Float = 0.85) {
        guard stringID >= 0, stringID < strings.count else { return }
        host.ensureStarted()
        let s = strings[stringID]
        if host.isSwarmandalLoaded {
            host.pluckSwarmandal(frequency: s.frequency, amplitude: amplitude)
        } else {
            host.pluck(frequency: s.frequency,
                       amplitude: amplitude,
                       brightness: 0.7,
                       jawari: 0.0,            // ordinary bridge — no jawari buzz
                       decay: 2.6)
        }
    }

    /// Strum across a contiguous range of strings with a small, speed-dependent stagger
    /// so the notes overlap into a glissando.
    func strum(from startID: Int, to endID: Int, stagger: Double = 0.028, amplitude: Float = 0.8) {
        guard !strings.isEmpty else { return }
        host.ensureStarted()
        let lo = max(0, min(startID, endID))
        let hi = min(strings.count - 1, max(startID, endID))
        guard lo <= hi else { return }
        let ascending = endID >= startID
        let ids = ascending ? Array(lo...hi) : Array((lo...hi).reversed())

        for (i, sid) in ids.enumerated() {
            let s = strings[sid]
            let delay = Double(i) * stagger
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                if self.host.isSwarmandalLoaded {
                    self.host.pluckSwarmandal(frequency: s.frequency, amplitude: amplitude)
                } else {
                    self.host.pluck(frequency: s.frequency,
                                    amplitude: amplitude,
                                    brightness: 0.72,
                                    jawari: 0.0,
                                    decay: 2.6)
                }
            }
        }
    }
}
