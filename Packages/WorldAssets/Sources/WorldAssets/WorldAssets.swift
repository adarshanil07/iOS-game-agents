// Owner: technical-architect (accessor). Assets themselves: art-audio.
import Foundation

/// Bundled models, textures and audio. Load models with `Entity(named:in: WorldAssets.bundle)` during the
/// loading screen.
public enum WorldAssets {
    public static var bundle: Bundle { .module }

    /// `manifest.json`: one entry per asset with its source and licence (mirrors docs/CREDITS.md).
    public struct Manifest: Decodable, Sendable {
        public struct Entry: Decodable, Sendable {
            public var file: String
            public var licence: String
            public var source: String
        }
        public var assets: [Entry]
    }

    public static func manifest() throws -> Manifest {
        guard let url = bundle.url(forResource: "manifest", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url))
    }
}
