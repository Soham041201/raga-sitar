import Foundation
import Combine

/// One note in a generated alankar sequence.
struct AlankarNote: Identifiable, Hashable {
    let id: Int
    let offset: Int        // semitones from madhya Sa
    let label: String
}

/// Generates and plays alankars (riyaz patterns) in the current raga and Sa.
@MainActor
final class AlankarEngine: ObservableObject {

    @Published var selected: Alankar = AlankarCatalog.beginnerDefault { didSet { rebuild() } }
    @Published var octaves: Int = 2 { didSet { rebuild() } }
    /// 0 = slow … 1 = fast.
    @Published var tempo: Double = 0.4
    @Published var loop = true
    @Published private(set) var sequence: [AlankarNote] = []
    @Published private(set) var isPlaying = false
    @Published private(set) var currentStep = -1

    private let music: MusicState
    private let host: AudioEngineHost
    private var cancellables = Set<AnyCancellable>()
    private var generation = 0
    private var stepIndex = 0

    init(music: MusicState, host: AudioEngineHost) {
        self.music = music
        self.host = host

        // The note sequence depends only on the raga (Sa/mode are applied live per note).
        music.$selectedRaga
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuild() }
            .store(in: &cancellables)

        rebuild()
    }

    /// Build the ascending+descending note list for the selected alankar.
    func rebuild() {
        let set = music.selectedRaga.degrees.sorted()
        guard !set.isEmpty else { sequence = []; finishRebuild(); return }

        // Ascending in-raga degree list across the requested octaves (Sa..Sa).
        var degrees: [Int] = []
        let topOctave = max(1, octaves)
        for oct in 0...topOctave {
            for d in set {
                let off = d + 12 * oct
                if off <= 12 * topOctave { degrees.append(off) }
            }
        }
        if degrees.last != 12 * topOctave { degrees.append(12 * topOctave) }
        degrees = Array(Set(degrees)).sorted()

        let cell = selected.cell
        let maxOff = selected.maxOffset
        var asc: [Int] = []
        var start = 0
        while start + maxOff < degrees.count {
            for p in cell { asc.append(degrees[start + p]) }
            start += 1
        }
        guard !asc.isEmpty else { sequence = []; finishRebuild(); return }

        // Mirror for the descent (drop the repeated top note).
        let desc = Array(asc.reversed().dropFirst())
        let offsets = asc + desc

        sequence = offsets.enumerated().map { idx, off in
            AlankarNote(id: idx, offset: off, label: Saptak.decoratedSargam(forOffset: off))
        }
        finishRebuild()
    }

    /// Keep the playback cursor valid after the sequence is rebuilt.
    private func finishRebuild() {
        if sequence.isEmpty {
            currentStep = -1
            if isPlaying { stop() }
        } else if isPlaying {
            stepIndex = 0
            currentStep = 0
        } else {
            currentStep = -1
        }
    }

    // MARK: - Playback

    func toggle() { isPlaying ? stop() : start() }

    func start() {
        guard !isPlaying, !sequence.isEmpty else { return }
        host.ensureStarted()
        isPlaying = true
        stepIndex = 0
        generation &+= 1
        tick(gen: generation)
    }

    func stop() {
        guard isPlaying else { return }
        isPlaying = false
        generation &+= 1
        currentStep = -1
    }

    private func tick(gen: Int) {
        guard isPlaying, gen == generation else { return }
        if stepIndex >= sequence.count {
            if loop { stepIndex = 0 } else { stop(); return }
        }
        let note = sequence[stepIndex]
        currentStep = stepIndex
        let freq = music.frequency(forOffset: note.offset)
        if host.isSitarLoaded {
            host.pluckSitar(frequency: freq, amplitude: 0.85)
        } else {
            host.pluck(frequency: freq, amplitude: 0.85, brightness: 0.6, jawari: 0.4, decay: 1.8)
        }

        let interval = 0.62 - 0.46 * tempo     // 0.62s slow … 0.16s fast
        stepIndex += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + max(interval, 0.12)) { [weak self] in
            self?.tick(gen: gen)
        }
    }
}
