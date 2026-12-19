// Owner: gameplay-engineer (T-025). Helpers for the Enforcement tests.
import Foundation
import CoreContracts
import CoreTestSupport
@testable import Enforcement

let mphToMps = 0.44704
let tuningDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "data/tuning")

func realTuning(_ edit: (inout EnforcementTuning) -> Void = { _ in }) throws -> EnforcementTuning {
    var tuning = try TuningLoader(source: .directory(tuningDirectory)).load(EnforcementTuning.self)
    edit(&tuning)
    return tuning
}

/// A fixed speed camera across the whole `StraightRoad` at `distance` metres (the road runs towards -Z).
func fixedCamera(_ id: String = "cam", at distance: Double = 500, road: String = "straight", limitMph: Int = 50) -> CameraData {
    CameraData(id: CameraID(id), type: .fixedSpeed, origin: .osm, illustrative: false, position: Vec3(8, 0, -distance),
               enforcesRoad: RoadID(road), facingVerified: true,
               triggerLine: LineSegment(a: Vec3(-8, 0, -distance), b: Vec3(8, 0, -distance)), triggerDistance: distance,
               exitLine: nil, exitDistance: nil, limitMph: limitMph, anchor: nil, source: [])
}

/// A van candidate on the left verge at `distance` metres. Route distance on `StraightRoad` is -z.
func vanCandidate(_ id: String, at distance: Double, limitMph: Int = 50) -> CameraData {
    CameraData(id: CameraID(id), type: .mobileVan, origin: .design, illustrative: true, position: Vec3(-8, 0, -distance),
               enforcesRoad: RoadID("straight"), facingVerified: true,
               triggerLine: LineSegment(a: Vec3(-8, 0, -distance), b: Vec3(8, 0, -distance)), triggerDistance: distance,
               exitLine: nil, exitDistance: nil, limitMph: limitMph, anchor: nil, source: [])
}

/// The four r1s1 candidate positions from the level data (930, 2250, 3450, 4962 m).
let r1s1Vans = [("r1s1_van1", 930.0), ("r1s1_van2", 2250), ("r1s1_van3", 3450), ("r1s1_van4", 4962)].map { vanCandidate($0.0, at: $0.1) }

func trialRun(vanSeed: UInt64 = 1, firstRun: Bool = false, mode: GameMode = .timeTrial,
              sections: [SectionID] = [SectionID("r1s1")]) -> VanRunInfo {
    VanRunInfo(mode: mode, sections: sections, vanSeed: vanSeed, firstRun: firstRun,
               firstRunCandidate: firstRun ? CameraID("r1s1_van1") : nil)
}

func makeEnforcer(_ cameras: [CameraData], run: VanRunInfo = trialRun(sections: [SectionID("t1s1")]), length: Double = 6000,
                  edit: (inout EnforcementTuning) -> Void = { _ in }) throws -> CameraEnforcer {
    try CameraEnforcer(tuning: realTuning(edit), mphToMps: mphToMps,
                       road: StraightRoad(lengthMetres: length, cameras: cameras), run: run)
}

/// Drives the player from `from` to `to` metres along the road in 1 m steps at `mph` and returns every event.
@discardableResult
func drive(_ enforcer: inout CameraEnforcer, cameras: [CameraData], from: Double, to: Double, mph: Double,
           mode: GameMode = .timeTrial, length: Double = 6000, rng: inout SeededGenerator) -> [GameEvent] {
    let road = StraightRoad(lengthMetres: length, cameras: cameras)
    var events: [GameEvent] = []
    var z = from
    var tick: UInt64 = 0
    let direction = to >= from ? 1.0 : -1.0
    while (to - z) * direction > 0 {
        let previous = testPlayer(at: Vec3(0, 0, -z), speedMps: mph * mphToMps)
        z += direction
        let player = testPlayer(at: Vec3(0, 0, -z), speedMps: mph * mphToMps)
        var world = testTick(road: road, player: player, mode: mode, tick: tick)
        world.previousPlayer = previous
        events += enforcer.step(world, police: [], rng: &rng)
        tick += 1
    }
    return events
}

extension Array where Element == GameEvent {
    var tickets: [Penalty] { compactMap { if case .ticket(let p) = $0 { p } else { nil } } }
    var flashes: [CameraID] { compactMap { if case .cameraFlash(let id) = $0 { id } else { nil } } }
    var legalPasses: [CameraID] { compactMap { if case .cameraPassedLegally(let id) = $0 { id } else { nil } } }
    var warnings: [CameraWarning] { compactMap { if case .cameraWarning(let w) = $0 { w } else { nil } } }
    var beeps: [Double] { compactMap { if case .cameraBeep(_, let d) = $0 { d } else { nil } } }
}
