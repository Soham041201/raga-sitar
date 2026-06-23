import SwiftUI
import UIKit

/// Lets individual screens lock orientation (the Notation editor forces landscape; the rest of
/// the app stays portrait).
final class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .portrait
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.orientationLock
    }
}

/// Locks (and best-effort auto-rotates) the app's orientation. The Notation editor forces
/// landscape; everything else stays portrait.
enum AppOrientation {
    static func lock(_ mask: UIInterfaceOrientationMask) {
        AppDelegate.orientationLock = mask
        let pref: UIInterfaceOrientationMask = (mask == .landscape) ? .landscapeRight : .portrait
        if let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: pref))
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}

@main
struct SitarTanpuraApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var music: MusicState
    @StateObject private var host: AudioEngineHost
    @StateObject private var tanpura: TanpuraEngine
    @StateObject private var swarmandal: SwarmandalController
    @StateObject private var tuner: TunerEngine
    @StateObject private var alankar: AlankarEngine
    @StateObject private var notation: NotationController
    @StateObject private var prahar = PraharClock()

    init() {
        Theme.palette = Prahar.current().palette
        AppAppearance.configure()
        let music = MusicState()
        let host = AudioEngineHost()
        _music = StateObject(wrappedValue: music)
        _host = StateObject(wrappedValue: host)
        _tanpura = StateObject(wrappedValue: TanpuraEngine(music: music, host: host))
        _swarmandal = StateObject(wrappedValue: SwarmandalController(music: music, host: host))
        _tuner = StateObject(wrappedValue: TunerEngine(music: music, host: host))
        _alankar = StateObject(wrappedValue: AlankarEngine(music: music, host: host))
        _notation = StateObject(wrappedValue: NotationController(music: music, host: host))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(music)
                .environmentObject(host)
                .environmentObject(tanpura)
                .environmentObject(swarmandal)
                .environmentObject(tuner)
                .environmentObject(alankar)
                .environmentObject(notation)
                .environmentObject(prahar)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
