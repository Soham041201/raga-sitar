import Foundation
import SwiftUI
import Combine

/// Owns the viewer-side `NotationLink` and republishes the latest decoded payload + connection
/// state to SwiftUI. The link starts browsing for the iPhone host as soon as the model is created.
@MainActor
final class ReceiverModel: ObservableObject {
    /// The most recent composition received from the iPhone (nil until the first payload arrives).
    @Published var payload: NotationPayload?
    /// Mirrors `link.connectedCount` so the view can show a "waiting" vs "connected" state.
    @Published var connectedCount: Int = 0
    /// User-editable name for the piece, shown in the display header and used as the PDF heading
    /// and default export filename. Lives on the Mac only (never sent back to the phone).
    @Published var title: String = "Untitled bandish"

    private let link: NotationLink
    private var cancellable: AnyCancellable?

    init() {
        let name = Host.current().localizedName ?? "Mac"
        link = NotationLink(role: .viewer, displayName: name)

        link.onReceive = { [weak self] data in
            // NotationLink delivers on the main thread; hop to the MainActor for Swift concurrency.
            Task { @MainActor in self?.payload = NotationPayload.decode(data) }
        }

        // Bridge the link's @Published connectedCount onto this @MainActor model.
        cancellable = link.$connectedCount
            .receive(on: RunLoop.main)
            .sink { [weak self] count in self?.connectedCount = count }

        link.start()
    }

    /// True once at least one peer (the iPhone host) is connected.
    var isConnected: Bool { connectedCount > 0 }
}
