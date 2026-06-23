import SwiftUI

/// macOS "viewer" companion to the SitarTanpura iPhone app. It joins the same Multipeer
/// Connectivity session the phone hosts and renders the live Bhatkhande notation full-screen,
/// so the composition can be projected on a big display while you play.
@main
struct SitarNotationMacApp: App {
    @StateObject private var receiver = ReceiverModel()

    var body: some Scene {
        WindowGroup("Sitar Notation") {
            NotationDisplayView()
                .environmentObject(receiver)
                .frame(minWidth: 760, minHeight: 480)
                .preferredColorScheme(.light)
                .tint(Theme.accent)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1100, height: 700)
    }
}
