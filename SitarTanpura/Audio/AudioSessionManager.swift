import Foundation
import AVFoundation

/// Owns the `AVAudioSession` configuration and reacts to interruptions / route changes.
///
/// Two configurations:
///  - Playback: `.playback` — best quality for the continuous drone, plays in background.
///  - Tuning: `.playAndRecord` + `.measurement` — the tuner mic must run while the drone
///    plays. `.measurement` gives the cleanest raw mic (no speech AEC that would corrupt
///    musical F0). `.defaultToSpeaker` keeps audio on the speaker when not on headphones.
final class AudioSessionManager {

    /// `true` = an interruption began (e.g. a phone call); `false` = it ended and the
    /// boolean associated value indicates whether the system suggests resuming.
    var onInterruptionBegan: (() -> Void)?
    var onInterruptionEnded: ((_ shouldResume: Bool) -> Void)?
    var onRouteChange: (() -> Void)?

    private let session = AVAudioSession.sharedInstance()

    var sampleRate: Double { session.sampleRate }

    init() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification, object: session)
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification, object: session)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    // DBG: result of the most recent setActive(true), surfaced by the startup diagnostic.
    private(set) var lastActivation = "not attempted"

    func configureForPlayback() {
        // Activate first in its own do/catch: a throwing *preference* below must never skip
        // setActive — otherwise the session is left inactive and the whole app goes silent.
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            // Request the hardware rate BEFORE activating, so the output (RemoteIO) comes up at
            // 48k and the mainMixer->output edge negotiates the correct rate. Requesting it AFTER
            // setActive can leave a stale 44.1k output edge — engine.isRunning stays true but the
            // device emits no sound (the regression we're fixing).
            try? session.setPreferredSampleRate(48_000)
            try? session.setPreferredIOBufferDuration(0.01)   // gentler than 5 ms; safer on device
            try session.setActive(true)
            lastActivation = "ok"
        } catch {
            lastActivation = "FAILED: \(error)"
            print("[AudioSession] playback config failed: \(error)")
        }
    }

    // DBG: full session snapshot for the startup audio diagnostic.
    func sessionDiagnostics() -> String {
        let route = session.currentRoute.outputs
            .map { "\($0.portType.rawValue):\($0.portName)" }
            .joined(separator: ",")
        return """
        setActive=\(lastActivation)
        category=\(session.category.rawValue) mode=\(session.mode.rawValue)
        route=\(route.isEmpty ? "<none>" : route)
        isOtherAudioPlaying=\(session.isOtherAudioPlaying) secondarySilenced=\(session.secondaryAudioShouldBeSilencedHint)
        hwSampleRate=\(session.sampleRate) preferredSR=\(session.preferredSampleRate)
        outputVolume=\(session.outputVolume) ioBuffer=\(session.ioBufferDuration) outChannels=\(session.outputNumberOfChannels)
        """
    }

    func configureForTuning() {
        do {
            // .defaultToSpeaker is ignored under .measurement mode, so route to the
            // speaker explicitly after activation.
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.allowBluetoothA2DP])
            try session.setPreferredSampleRate(48_000)
            try session.setActive(true)
            try? session.overrideOutputAudioPort(.speaker)
        } catch {
            print("[AudioSession] tuning config failed: \(error)")
        }
    }

    func requestRecordPermission(_ completion: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        } else {
            session.requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }

    /// Whether headphones (any non-built-in output) are connected — the recommended way
    /// to tune, since it stops the drone bleeding into the tuner mic.
    var isUsingHeadphones: Bool {
        session.currentRoute.outputs.contains { output in
            switch output.portType {
            case .headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .usbAudio, .airPlay:
                return true
            default:
                return false
            }
        }
    }

    @objc private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            onInterruptionBegan?()
        case .ended:
            var shouldResume = false
            if let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt {
                shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
            }
            onInterruptionEnded?(shouldResume)
        @unknown default:
            break
        }
    }

    @objc private func handleRouteChange(_ note: Notification) {
        onRouteChange?()
    }
}
