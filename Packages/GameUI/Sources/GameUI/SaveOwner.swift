// Owner: platform-ui-engineer. The single main-actor owner of the player's `SaveGame`.
import CoreContracts
import Foundation
import GameCore
import GameServices
import Observation
import os

/// Holds the one in-memory `SaveGame`. Settings, the tutorial flag and run results all change it through
/// `mutate`, synchronously on the main actor, so no change can overwrite another. Writes are whole-value and
/// strictly ordered: one writer at a time, and a write that finds newer changes saves the latest value next.
@MainActor @Observable
public final class SaveOwner {
    public private(set) var save: SaveGame
    /// Fields the loader reset because they were out of range or unreadable. Shown once as a neutral notice.
    public private(set) var repairedFields: [String] = []
    /// True while the last write failed; cleared by the next successful write. The UI shows a notice.
    public private(set) var writeFailed = false
    public private(set) var isLoaded = false

    @ObservationIgnored private let store: any SaveStore
    @ObservationIgnored private let starterCar: CarID
    @ObservationIgnored private var dirty = false
    @ObservationIgnored private var writer: Task<Void, Never>?
    private static let log = Logger(subsystem: "GameUI", category: "save")

    public init(store: any SaveStore, starterCar: CarID = "nippy") {
        self.store = store; self.starterCar = starterCar
        save = .fresh(starterCar: starterCar)
    }

    /// Loads once at launch. Call before showing anything that reads the save.
    public func load() async {
        let result = await store.load(starterCar: starterCar)
        save = result.save
        repairedFields = result.repairedFields
        isLoaded = true
    }

    /// Changes the save in memory now and queues a write of the latest value.
    public func mutate(_ change: (inout SaveGame) -> Void) {
        var copy = save
        change(&copy)
        guard copy != save else { return }
        save = copy
        dirty = true
        startWriterIfNeeded()
    }

    public func dismissRepairNotice() { repairedFields = [] }

    /// Waits until every queued change has been handed to the store. For tests and for leaving the app.
    public func flush() async { await writer?.value }

    private func startWriterIfNeeded() {
        guard writer == nil else { return }
        writer = Task { [weak self] in
            while let self, self.dirty {
                self.dirty = false
                let snapshot = self.save
                do {
                    try await self.store.save(snapshot)
                    self.writeFailed = false
                } catch {
                    self.writeFailed = true
                    Self.log.error("Save failed: \(String(describing: type(of: error)), privacy: .public)")
                }
            }
            self?.writer = nil
        }
    }

    /// Applies a finished run exactly as `Economy.apply` defines it. Returns the save before and after.
    @discardableResult
    public func apply(_ result: RunResult, core: CoreTuning) -> (before: SaveGame, after: SaveGame) {
        let before = save
        mutate { $0 = Economy.apply(result, to: $0, economy: core.economy, progression: core.progression, modeRules: core.modeRules) }
        return (before, save)
    }
}
