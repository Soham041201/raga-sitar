//
//  MixRecorder.swift
//  Records the live mainMixerNode to a 16-bit PCM .wav in Documents, and writes an objective
//  peak/RMS/duration summary so the result can be verified without listening. Playback is done
//  by AudioEngineHost via AVAudioPlayer (a path independent of the AVAudioEngine output unit).
//
//  Why the mixer tap: installing a tap on mainMixerNode forces that node to render to feed the
//  tap, independent of whether the RemoteIO output is pulling the graph. So this captures the
//  app's GENERATED audio even when the hardware output path is broken.
//
//  Format note: we write a 16-bit interleaved PCM WAV whose rate/channels are taken from the
//  live tap format, and we tap in that SAME format — so AVAudioFile does a straight Float32->
//  Int16 conversion with no resampling. (An earlier version used the
//  AVAudioFile(forWriting:settings:commonFormat:interleaved:) overload, which mismatched the
//  file format and produced a 1/3-length, garbled file — the "scary voice".)
//
import Foundation
import AVFoundation

/// Records `mainMixerNode` to an AVAudioFile and meters it. Off the main actor because the
/// render-thread tap callback writes to it directly (same pattern as the existing PeakBox).
final class MixRecorder {

    private(set) var fileURL: URL?
    private var file: AVAudioFile?
    private weak var mixer: AVAudioMixerNode?
    private var isRecording = false

    // Meters + diagnostics (touched only on the audio render thread while recording).
    private var peak: Float = 0
    private var sumSquares: Double = 0
    private var frameCount: AVAudioFrameCount = 0
    private var writeErrors = 0
    private var tapSampleRate: Double = 0
    private var sampleRate: Double = 48_000
    private var channelCount: AVAudioChannelCount = 2

    private static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Begin tapping `mixer`. Returns false if the file could not be opened.
    @discardableResult
    func start(tapping mixer: AVAudioMixerNode, fileName: String = "feature-recording.wav") -> Bool {
        guard !isRecording else { return true }

        // Tap in the mixer's OWN running format; write a 16-bit PCM WAV at the SAME rate/channels.
        let tapFormat = mixer.outputFormat(forBus: 0)
        let url = Self.documents.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: tapFormat.sampleRate,
            AVNumberOfChannelsKey: tapFormat.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        do {
            file = try AVAudioFile(forWriting: url, settings: settings)
        } catch {
            print("[MixRecorder] open for writing failed: \(error)")
            return false
        }

        self.mixer = mixer
        fileURL = url
        tapSampleRate = tapFormat.sampleRate
        sampleRate = tapFormat.sampleRate
        channelCount = tapFormat.channelCount
        peak = 0; sumSquares = 0; frameCount = 0; writeErrors = 0
        isRecording = true

        mixer.installTap(onBus: 0, bufferSize: 4096, format: tapFormat) { [weak self] buffer, _ in
            guard let self, self.isRecording else { return }
            do { try self.file?.write(from: buffer) } catch { self.writeErrors += 1 }
            guard let ch = buffer.floatChannelData?[0] else { return }
            let n = Int(buffer.frameLength)
            var p: Float = 0
            var s: Double = 0
            for i in 0..<n {
                let v = ch[i]; let a = abs(v)
                if a > p { p = a }
                s += Double(v) * Double(v)
            }
            if p > self.peak { self.peak = p }
            self.sumSquares += s
            self.frameCount += AVAudioFrameCount(n)
        }
        return true
    }

    /// Stop tapping, finalize the file, write the objective summary, and return the file URL.
    @discardableResult
    func stop(summaryName: String = "record-summary.txt") -> URL? {
        guard isRecording else { return fileURL }
        isRecording = false
        mixer?.removeTap(onBus: 0)
        mixer = nil
        let writtenFrames = file?.length ?? 0
        file = nil   // closes/finalizes the AVAudioFile

        let frames = Double(frameCount)
        let duration = sampleRate > 0 ? frames / sampleRate : 0
        let fileDuration = sampleRate > 0 ? Double(writtenFrames) / sampleRate : 0
        let rms = frames > 0 ? Float((sumSquares / frames).squareRoot()) : 0
        let peakDB = peak > 0 ? 20 * log10(peak) : -120
        let rmsDB = rms > 0 ? 20 * log10(rms) : -120
        let verdict = peak < 0.0005 ? "SILENT — the app generated NO audio (mixer rendered silence)"
                    : peak < 0.02   ? "QUIET — barely-audible signal, check gains"
                    :                 "OK — the app generated audible audio at the mixer"

        let summary = """
        === RECORDING SUMMARY ===
        file=\(fileURL?.lastPathComponent ?? "<none>")
        tapSampleRate=\(tapSampleRate) channels=\(channelCount)
        meteredFrames=\(frameCount) (\(String(format: "%.3f", duration))s)
        writtenFrames=\(writtenFrames) (\(String(format: "%.3f", fileDuration))s)  writeErrors=\(writeErrors)
        peak=\(peak) (\(String(format: "%.1f", peakDB)) dBFS)
        rms=\(rms) (\(String(format: "%.1f", rmsDB)) dBFS)
        VERDICT=\(verdict)
        =========================
        """
        let summaryURL = Self.documents.appendingPathComponent(summaryName)
        try? summary.write(to: summaryURL, atomically: true, encoding: .utf8)
        print(summary)
        return fileURL
    }
}
