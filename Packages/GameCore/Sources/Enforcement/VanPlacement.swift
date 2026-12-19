// Owner: gameplay-engineer (T-025). GDD 4.6.1, level data `mobileVanRules.pickRule`.
import CoreContracts

/// What the enforcer needs to know about the run to place mobile vans. The simulation builds it from
/// `RunSetup` plus the van seed (Time Trial: fresh per run, saved with the result and ghost; Clean Licence:
/// the run seed). The contract has no van seed field yet, so it is passed here.
public struct VanRunInfo: Sendable, Hashable {
    public var mode: GameMode
    public var sections: [SectionID]
    public var vanSeed: UInt64
    /// First-launch tutorial run: the van is `firstRunCandidate` (level data `firstRunCandidateId`), no draw.
    public var firstRun: Bool
    public var firstRunCandidate: CameraID?
    public init(mode: GameMode, sections: [SectionID], vanSeed: UInt64, firstRun: Bool = false, firstRunCandidate: CameraID? = nil) {
        self.mode = mode; self.sections = sections; self.vanSeed = vanSeed
        self.firstRun = firstRun; self.firstRunCandidate = firstRunCandidate
    }
}

enum VanPlacement {
    /// Number of vans this run gets (enforcement.json: mobileVan).
    static func count(_ run: VanRunInfo, _ tuning: EnforcementTuning.MobileVan) -> Int {
        guard tuning.modes.contains(run.mode.rawValue) else { return 0 }
        guard run.mode == .timeTrial else { return tuning.vansPerSection }
        return run.sections.contains(where: { tuning.timeTrialSections.contains($0.rawValue) }) ? tuning.timeTrialVansPerSection : 0
    }

    /// Indices into `candidates` (in level-data order). `routeDistances[i]` is candidate i's route distance.
    /// Uses only its own generator (`vanSeed ^ placementSeedSalt`), never the traffic stream.
    static func pick(count: Int, candidates: [CameraData], routeDistances: [Double], run: VanRunInfo,
                     tuning: EnforcementTuning.MobileVan) throws -> [Int] {
        guard count > 0 else { return [] }
        guard !candidates.isEmpty else {
            throw DataError.invalid(file: "route", reason: "mobile vans are enabled but the section has no van candidates")
        }
        if run.firstRun {
            guard let id = run.firstRunCandidate, let index = candidates.firstIndex(where: { $0.id == id }) else {
                throw DataError.invalid(file: "route", reason: "first-run van candidate is missing from the route data")
            }
            return [index]
        }
        var rng = SeededGenerator(seed: run.vanSeed ^ tuning.placementSeedSalt)
        var chosen: [Int] = []
        while chosen.count < count {
            let open = candidates.indices.filter { i in
                !chosen.contains(i) && chosen.allSatisfy { abs(routeDistances[$0] - routeDistances[i]) >= tuning.minSpacingMetres }
            }
            guard !open.isEmpty else { break }
            chosen.append(open[Int(rng.nextUnitDouble() * Double(open.count))])
        }
        return chosen
    }
}
