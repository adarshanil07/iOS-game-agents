// Owner: platform-ui-engineer. Loads the real tuning from the repo for tests.
import CoreContracts
import Foundation
@testable import GameUI

enum TestData {
    /// <repo>/data/tuning, found relative to this file (Packages/GameUI/Tests/GameUITests).
    static let tuningURL: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "data/tuning")

    static func tuning() throws -> UITuning { try UITuning.load(TuningLoader(source: .directory(tuningURL))) }
}

extension TestData {
    static func config() throws -> GameConfig { try GameConfig.load(TuningLoader(source: .directory(tuningURL))) }
}
