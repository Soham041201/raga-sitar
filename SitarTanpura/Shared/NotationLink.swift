import Foundation
import MultipeerConnectivity

/// Live local-network link for the notation, over Multipeer Connectivity (same Wi-Fi / Bluetooth,
/// no account or server). The iPhone is the **host** (advertises and sends the composition); the
/// Mac display is the **viewer** (browses, connects, and receives). Works on iOS and macOS.
///
/// Requires, in each app's Info.plist:
///   NSLocalNetworkUsageDescription  — why the app uses the local network
///   NSBonjourServices               — ["_sitar-notation._tcp", "_sitar-notation._udp"]
final class NotationLink: NSObject, ObservableObject {
    enum Role { case host, viewer }

    /// Number of peers currently connected (drives a "connected" indicator).
    @Published private(set) var connectedCount = 0

    /// Viewer side: called on the main thread with each payload that arrives.
    var onReceive: ((Data) -> Void)?

    private let serviceType = "sitar-notation"   // ≤ 15 chars, lowercase letters/digits/hyphen
    private let role: Role
    private let myPeerID: MCPeerID
    private let session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var lastData: Data?

    init(role: Role, displayName: String) {
        self.role = role
        let trimmed = String(displayName.prefix(63))
        self.myPeerID = MCPeerID(displayName: trimmed.isEmpty ? "device" : trimmed)
        self.session = MCSession(peer: myPeerID, securityIdentity: nil, encryptionPreference: .optional)
        super.init()
        session.delegate = self
        switch role {
        case .host:
            let adv = MCNearbyServiceAdvertiser(peer: myPeerID, discoveryInfo: nil, serviceType: serviceType)
            adv.delegate = self
            advertiser = adv
        case .viewer:
            let br = MCNearbyServiceBrowser(peer: myPeerID, serviceType: serviceType)
            br.delegate = self
            browser = br
        }
    }

    func start() {
        advertiser?.startAdvertisingPeer()
        browser?.startBrowsingForPeers()
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session.disconnect()
    }

    /// Host: broadcast the latest composition to all connected viewers (and remember it so any
    /// peer that joins later immediately gets the current state).
    func send(_ data: Data) {
        lastData = data
        guard !session.connectedPeers.isEmpty else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
    }
}

extension NotationLink: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async { self.connectedCount = session.connectedPeers.count }
        if state == .connected, role == .host, let data = lastData {
            try? session.send(data, toPeers: [peerID], with: .reliable)   // catch the new peer up
        }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.onReceive?(data) }
    }
    func session(_: MCSession, didReceive _: InputStream, withName _: String, fromPeer _: MCPeerID) {}
    func session(_: MCSession, didStartReceivingResourceWithName _: String, fromPeer _: MCPeerID, with _: Progress) {}
    func session(_: MCSession, didFinishReceivingResourceWithName _: String, fromPeer _: MCPeerID, at _: URL?, withError _: Error?) {}
}

extension NotationLink: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer _: MCPeerID,
                    withContext _: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)   // accept any viewer
    }
}

extension NotationLink: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                 withDiscoveryInfo _: [String: String]?) {
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 15)   // viewer invites host
    }
    func browser(_: MCNearbyServiceBrowser, lostPeer _: MCPeerID) {}
}
