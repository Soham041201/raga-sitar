import Foundation

/// A snapshot of the composition the iPhone streams to the Mac display. Self-contained so the
/// Mac can render the Bhatkhande grid without any other state. `taalName` resolves against the
/// shared `TaalCatalog`; `script` is `NotationScript.rawValue`.
struct NotationPayload: Codable {
    var matras: [Matra]
    var taalName: String
    var script: String
    var ragaName: String
    var saNoteName: String

    func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }
    static func decode(_ data: Data) -> NotationPayload? {
        try? JSONDecoder().decode(NotationPayload.self, from: data)
    }

    /// The resolved taal (falls back to the catalogue default if the name is unknown).
    var taal: Taal { TaalCatalog.all.first { $0.name == taalName } ?? TaalCatalog.default }
    var notationScript: NotationScript { NotationScript(rawValue: script) ?? .english }
}
