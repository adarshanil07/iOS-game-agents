// Owner: technical-architect (T-093): M2 contract changes C1-C7 and C9 (docs/reports/T-092-technical-architect.md §4).
import CoreContracts
import CoreTestSupport
import Foundation
import Testing

private let repoRoot: URL = {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }   // <repo>/Packages/GameCore/Tests/CoreContractsTests/<file>
    return url
}()

private func json<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

// MARK: - C6 route format 2

/// The hand-written format 1 fixture turned into a format 2 file with every new field filled in.
private let v2RouteJSON: String = {
    var s = Fixtures.minimalRouteJSON.replacingOccurrences(of: #""formatVersion": 1"#, with: #""formatVersion": 2"#)
    s = s.replacingOccurrences(of: #""source": [{ "kind": "osmWay", "id": "123" }]"#, with: #"""
    "source": [{ "kind": "osmWay", "id": "123" }],
          "edges": {
            "left": { "edgeLine": true, "bands": [{ "kind": "strip", "widthMetres": 0.5 },
                                                  { "kind": "kerb", "widthMetres": 0.15, "heightMetres": 0.12 },
                                                  { "kind": "footway", "widthMetres": 2, "heightMetres": 0.12 }] },
            "right": { "edgeLine": true, "bands": [{ "kind": "hardShoulder", "widthMetres": 3.3 },
                                                   { "kind": "verge", "widthMetres": 4 }],
                       "barrier": { "kind": "concreteStep", "offsetMetres": 5.3, "heightMetres": 0.9 } }
          },
          "pairedRoad": "t1s1_r1",
          "reservationWidthMetres": 6.5
    """#)
    s = s.replacingOccurrences(of: #""junctions": [],"#, with: #"""
    "junctions": [{ "id": "t1s1_j0", "kind": "roundabout", "position": [0, 0, -1200], "links": [],
                      "surface": { "outline": [[-20, 0, -1180], [20, 0, -1180], [20, 0, -1220], [-20, 0, -1220]],
                                   "islands": [{ "outline": [[-5, 0, -1195], [-5, 0, -1205], [5, 0, -1205], [5, 0, -1195]],
                                                 "raised": true }],
                                   "kerbHeightMetres": 0.12 } }],
    """#)
    s = s.replacingOccurrences(of: #""markings": [],"#, with: #"""
    "markings": [{ "kind": "chevrons", "outline": [[8, 0, -100], [10, 0, -100], [9, 0, -140]], "source": [] },
                   { "kind": "edgeLine", "outline": [[0, 0, -10], [0.1, 0, -10], [0.1, 0, -20]], "source": [] }],
    """#)
    s = s.replacingOccurrences(of: #""bounds": { "min": [-50, -1250], "max": [60, 10] }"#, with: #"""
    "bounds": { "min": [-50, -1250], "max": [60, 10] },
      "structures": {
        "decks": [{ "outline": [[-10, -500], [10, -500], [10, -540], [-10, -540]], "topHeightMetres": 6.5,
                    "thicknessMetres": 1.2, "roads": ["t1s1_r0"], "parapet": "parapet", "source": [] }],
        "piers": [{ "base": [0, 0, -520], "heightMetres": 5.3, "size": [8, 1.2], "yaw": 0 }],
        "portals": []
      },
      "barriers": [{ "kind": "steelBeam", "line": [[12, 0, -100], [12, 0, -300]], "heightMetres": 0.7, "source": [] }],
      "terrain": { "origin": [-50, -1250], "cellMetres": 10, "columns": 2, "rows": 3, "heights": [0, 1, 2, 3, 4, 5] }
    """#)
    return s
}()

@Suite struct RouteFormat2Tests {
    @Test func versionsSupportedDuringM2() {
        #expect(RouteSectionData.currentFormatVersion == 2)
        #expect(RouteSectionData.supportedFormatVersions == 1...2)
    }

    @Test func loaderReadsAFormat2Sample() throws {
        let loader = TuningLoader(source: .inMemory(["t1s1.route.json": Data(v2RouteJSON.utf8)]))
        let route = try loader.loadRoute("t1s1")
        #expect(route.formatVersion == 2)

        let road = try #require(route.roads.first)
        #expect(road.pairedRoad == "t1s1_r1")
        #expect(road.reservationWidthMetres == 6.5)
        let edges = try #require(road.edges)
        #expect(edges.left.bands.map(\.kind) == [.strip, .kerb, .footway])
        #expect(edges.left.bands[1].heightMetres == 0.12)
        #expect(edges.right.barrier?.kind == .concreteStep)

        let surface = try #require(route.junctions.first?.surface)
        #expect(surface.outline.count == 4)
        #expect(surface.islands.first?.raised == true)
        #expect(surface.kerbHeightMetres == 0.12)

        #expect(route.markings.map(\.kind) == [.chevrons, .edgeLine])
        #expect(route.structures.decks.first?.parapet == .parapet)
        #expect(route.structures.piers.count == 1)
        #expect(route.structures.walls.isEmpty)          // absent list = empty
        #expect(route.barriers.first?.kind == .steelBeam)
        let terrain = try #require(route.terrain)
        #expect(terrain.height(atX: -50, z: -1250) == 0)
        #expect(terrain.height(atX: -40, z: -1230) == 5)
        #expect(terrain.height(atX: -45, z: -1240) == 2.5)  // halfway along x on row 1 (2 and 3)
    }

    @Test func format2RoundTrips() throws {
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Data(v2RouteJSON.utf8))
        let again = try JSONDecoder().decode(RouteSectionData.self, from: Data(try json(route).utf8))
        #expect(again == route)
    }

    @Test func realR1S1Format1FileStillLoads() throws {
        let loader = TuningLoader(source: .directory(repoRoot.appending(path: "Packages/GameCore/Tests/Fixtures/routes-v1")))
        let route = try loader.loadRoute("r1s1")  // frozen v1 copy of the old data/routes/r1s1.route.json (git ee3a31d)
        #expect(route.formatVersion == 1)
        #expect(!route.roads.isEmpty)
        #expect(route.roads.allSatisfy { $0.edges == nil && $0.pairedRoad == nil && $0.reservationWidthMetres == nil })
        #expect(route.junctions.allSatisfy { $0.surface == nil })
        #expect(route.structures.isEmpty && route.barriers.isEmpty && route.terrain == nil)
        // Without edge data the drivable edges are exactly the M1 rule.
        for road in route.roads.prefix(50) {
            let m1 = DrivableEdges(width: road.laneWidthMetres, taper: road.startTaper, atDistance: 1)
            #expect(road.drivableEdges(atDistance: 1) == m1)
        }
    }

    @Test func format1EncodingHasNoFormat2Keys() throws {
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Fixtures.minimalRouteData)
        let text = try json(route)
        for key in ["structures", "barriers", "terrain", "edges", "pairedRoad", "reservationWidthMetres", "surface"] {
            #expect(!text.contains("\"\(key)\""), "unexpected key \(key)")
        }
    }

    @Test func badFormat2DataIsRefused() {
        #expect((try? JSONDecoder().decode(RouteSectionData.self, from: Data(v2RouteJSON.utf8))) != nil)
        func decodes(_ from: String, _ to: String) -> Bool {
            let text = v2RouteJSON.replacingOccurrences(of: from, with: to)
            #expect(text != v2RouteJSON, "replacement did not apply: \(from)")
            return (try? JSONDecoder().decode(RouteSectionData.self, from: Data(text.utf8))) != nil
        }
        #expect(!decodes(#""heights": [0, 1, 2, 3, 4, 5]"#, #""heights": [0, 1, 2]"#))
        #expect(!decodes(#""kind": "verge", "widthMetres": 4"#, #""kind": "verge", "widthMetres": -4"#))
        #expect(!decodes(#""kind": "kerb", "widthMetres": 0.15, "heightMetres": 0.12"#,
                         #""kind": "kerb", "widthMetres": 0.15, "heightMetres": 2"#))
        #expect(!decodes(#""offsetMetres": 5.3"#, #""offsetMetres": -1"#))
        #expect(!decodes(#""reservationWidthMetres": 6.5"#, #""reservationWidthMetres": -6.5"#))
        #expect(!decodes(#""kerbHeightMetres": 0.12"#, #""kerbHeightMetres": -1"#))
        #expect(!decodes(#""outline": [[-20, 0, -1180], [20, 0, -1180], [20, 0, -1220], [-20, 0, -1220]]"#,
                         #""outline": [[-20, 0, -1180], [20, 0, -1180]]"#))
    }
}

// MARK: - C7 edge lines

@Suite struct EdgeLinesTests {
    private func road(edges: EdgeProfile?) -> RoadData {
        let lane = LaneData(kind: .general, widthMetres: 3.5, busHours: nil, rightLine: "dashed")
        return RoadData(id: "e1", roadClass: .trunk, role: .route, ref: "A406",
                        centreline: [Vec3(0, 0, 0), Vec3(0, 0, -200)], lanes: [lane, lane],
                        speedLimits: [LimitSpan(fromMetres: 0, toMetres: 200, mph: 50, verified: false)],
                        drivableLengthMetres: nil, blockKind: nil, isBusRoute: false, structure: .ground,
                        kerbs: RoadData.KerbSides(left: true, right: true), source: [], edges: edges)
    }

    private func band(_ kind: EdgeBand.Kind, _ width: Double, _ height: Double = 0) throws -> EdgeBand {
        try #require(EdgeBand(kind: kind, widthMetres: width, heightMetres: height))
    }

    @Test func withoutEdgesEverythingIsTheLaneEdge() {
        let lines = road(edges: nil).edgeLines(atDistance: 50)
        #expect(lines.laneLeft == -3.5 && lines.laneRight == 3.5)
        #expect(lines.drivable.left == -3.5 && lines.drivable.right == 3.5)
        #expect(lines.outerLeft == -3.5 && lines.outerRight == 3.5)
        #expect(lines.kerbLeft == nil && lines.kerbRight == nil && lines.barrierLeft == nil && lines.barrierRight == nil)
    }

    @Test func pavedBandsWidenTheDrivableEdgesOnly() throws {
        let left = EdgeSide(edgeLine: true, bands: [try band(.strip, 0.5), try band(.kerb, 0.15, 0.12), try band(.footway, 2, 0.12)],
                            barrier: nil)
        let right = EdgeSide(edgeLine: true, bands: [try band(.hardShoulder, 3.3), try band(.verge, 4)],
                             barrier: BarrierPlacement(kind: .concreteStep, offsetMetres: 5.3, heightMetres: 0.9))
        let r = road(edges: EdgeProfile(left: left, right: right))
        let lines = r.edgeLines(atDistance: 50)
        #expect(lines.laneLeft == -3.5 && lines.laneRight == 3.5)
        #expect(lines.drivable.left == -4.0)
        #expect(abs(lines.drivable.right - 6.8) < 1e-12)
        #expect(r.drivableEdges(atDistance: 50) == lines.drivable)
        #expect(lines.kerbLeft == -4.0)
        #expect(lines.kerbRight == nil)
        #expect(lines.barrierLeft == nil)
        #expect(abs((lines.barrierRight ?? 0) - 8.8) < 1e-12)
        #expect(abs(lines.outerLeft - -6.15) < 1e-12)
        #expect(abs(lines.outerRight - 10.8) < 1e-12)
        #expect(right.band(atOffset: 3.4)?.kind == .verge)
        #expect(right.band(atOffset: -0.1) == nil)
        #expect(right.band(atOffset: 7.3) == nil)
        #expect(left.bands[1].surfaceKind == .kerb)
    }

    @Test func invalidBandsAndPlacementsAreNil() {
        #expect(EdgeBand(kind: .verge, widthMetres: 0) == nil)
        #expect(EdgeBand(kind: .verge, widthMetres: .nan) == nil)
        #expect(EdgeBand(kind: .kerb, widthMetres: 0.2, heightMetres: 0.6) == nil)
        #expect(BarrierPlacement(kind: .wall, offsetMetres: 1, heightMetres: 0) == nil)
        #expect(TerrainData(origin: .zero, cellMetres: 10, columns: 1, rows: 2, heights: [0, 0]) == nil)
        #expect(JunctionSurface(outline: [Vec3(0, 0, 0), Vec3(1, 0, 0)], islands: [], kerbHeightMetres: 0) == nil)
    }
}

// MARK: - C2 vehicle dynamics

@Suite struct VehicleDynamicsContractTests {
    @Test func nilDynamicsIsNotEncoded() throws {
        let player = testPlayer()
        #expect(player.dynamics == nil)
        #expect(!(try json(player)).contains("dynamics"))
    }

    @Test func dynamicsRoundTrips() throws {
        var player = testPlayer(speedMps: 20)
        var d = VehicleDynamicsState.atRest
        d.forwardMps = 20; d.lateralMps = -1.5; d.yawRate = 0.3; d.slipAngleRear = 0.12; d.gear = 3; d.rpm = 4200
        d.surfaceRear = .verge; d.isDrifting = true
        player.dynamics = d
        let back = try JSONDecoder().decode(VehicleState.self, from: Data(try json(player).utf8))
        #expect(back == player)
    }
}

@Suite struct VehicleDynamicsAdditionsTests {
    private let keys = ["assistsActive", "handbrakeEngaged", "verticalMps", "kerbStrike", "wheelSurfaces"]

    @Test func defaultAdditionsAreNotEncoded() throws {
        let text = try json(VehicleDynamicsState.atRest)
        for key in keys { #expect(!text.contains(key)) }
        // A state written before the additions existed still decodes, with defaults.
        let back = try JSONDecoder().decode(VehicleDynamicsState.self, from: Data(text.utf8))
        #expect(back == .atRest)
    }

    @Test func additionsRoundTrip() throws {
        var d = VehicleDynamicsState.atRest
        d.assistsActive = [.abs, .stability]
        d.handbrakeEngaged = true
        d.verticalMps = 0.6
        d.kerbStrike = true
        d.surfaceFront = .verge
        d.wheelSurfaces = .init(frontLeft: .verge, frontRight: .asphalt, rearLeft: .verge, rearRight: .asphalt)
        let text = try json(d)
        for key in keys { #expect(text.contains(key)) }
        let back = try JSONDecoder().decode(VehicleDynamicsState.self, from: Data(text.utf8))
        #expect(back == d)
        #expect(back != .atRest)
        // One side on the verge is a different state from the whole axle on it.
        var whole = d
        whole.wheelSurfaces = nil
        #expect(whole != d)
    }
}

// MARK: - C3 held buttons

@Suite struct HeldButtonsTests {
    @Test func emptyHeldIsNotEncoded() throws {
        let input = PlayerInput(steer: 0.5, throttle: 1, brake: 0)
        #expect(input.held.isEmpty)
        #expect(try json(input) == #"{"brakeQ":0,"buttons":0,"steerQ":63,"throttleQ":255}"#)
    }

    @Test func handbrakeRoundTrips() throws {
        let input = PlayerInput(steer: -1, throttle: 0, brake: 0, held: .handbrake)
        let back = try JSONDecoder().decode(PlayerInput.self, from: Data(try json(input).utf8))
        #expect(back.held == .handbrake)
        #expect(back == input)
    }

    @Test func unknownHeldBitsAreRefused() {
        let text = #"{"brakeQ":0,"buttons":0,"steerQ":0,"throttleQ":0,"held":2}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(PlayerInput.self, from: Data(text.utf8)) }
        #expect(PlayerInput(steerQ: 0, throttleQ: 0, brakeQ: 0, buttons: [], held: .init(rawValue: 0xFF)).held == .handbrake)
    }

    @Test func inputLogKeepsHeldDistinct() {
        var log = InputLog(setup: RunSetup(mode: .freeRoam, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1,
                                           gameClock: GameClock(weekday: 1, secondsSinceMidnight: 0)),
                           tickRate: TickRate(hz: 60), dataFingerprint: 0)
        log.append(PlayerInput(steer: 0, throttle: 1, brake: 0))
        log.append(PlayerInput(steer: 0, throttle: 1, brake: 0, held: .handbrake))
        #expect(log.runs.count == 2)
    }
}

// MARK: - C4 assists

@Suite struct DrivingAssistsTests {
    private let clock = GameClock(weekday: 3, secondsSinceMidnight: 36_000)

    @Test func standardAssistsAreNotEncoded() throws {
        let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 7, gameClock: clock)
        #expect(setup.assists == .standard)
        #expect(!(try json(setup)).contains("assists"))
    }

    @Test func chosenAssistsRoundTrip() throws {
        let setup = RunSetup(mode: .freeRoam, sections: ["r1s1"], car: "nippy", ranked: false, seed: 7, gameClock: clock,
                             assists: .off)
        let back = try JSONDecoder().decode(RunSetup.self, from: Data(try json(setup).utf8))
        #expect(back.assists == .off)
        #expect(back.effectiveAssists == .off)
    }

    @Test func rankedAlwaysUsesTheRankedSet() throws {
        var setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: true, seed: 7, gameClock: clock,
                             assists: .off)
        #expect(setup.assists == .rankedDefault)
        setup.assists = .off
        #expect(setup.effectiveAssists == .rankedDefault)
        let text = try json(setup)
        let back = try JSONDecoder().decode(RunSetup.self, from: Data(text.utf8))
        #expect(back.assists == .rankedDefault)
    }

    @Test func mutatedRankedSetupEncodesAsUntouched() throws {
        let untouched = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: true, seed: 7, gameClock: clock)
        var mutated = untouched
        mutated.assists = .off
        #expect(try json(mutated) == (try json(untouched)))
        #expect(!(try json(mutated)).contains("assists"))
        #expect(Digest.of(mutated) == Digest.of(untouched))
        let back = try JSONDecoder().decode(RunSetup.self, from: Data(try json(mutated).utf8))
        #expect(back == untouched)
    }

    @Test func assistTuningDecodesPartialTables() throws {
        let text = #"{ "steering": { "high": 1 }, "abs": { "low": 0.5 } }"#
        let tuning = try JSONDecoder().decode(AssistTuning.self, from: Data(text.utf8))
        #expect(AssistTuning.strength(.high, in: tuning.steering) == 1)
        #expect(AssistTuning.strength(.low, in: tuning.steering) == AssistTuning.defaultStrengths[.low])
        #expect(AssistTuning.strength(.low, in: tuning.abs) == 0.5)
        #expect(AssistTuning.strength(.medium, in: tuning.counterSteer) == AssistTuning.defaultStrengths[.medium])
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(AssistTuning.self, from: Data(#"{ "steering": { "max": 1 } }"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(AssistTuning.self, from: Data(#"{ "steering": { "high": 2 } }"#.utf8))
        }
        #expect(DrivingAssists.Level.off < .high)
    }
}

// MARK: - C5 surface and barrier queries

@Suite struct SurfaceQueryContractTests {
    @Test func fallbackSurfaceIsAsphaltOnLanesOnly() throws {
        let road = StraightRoad()
        let onLane = try #require(road.surface(at: Vec3(road.laneCentreX(1), 0, -100)))
        #expect(onLane.kind == .asphalt)
        #expect(onLane.road == road.road)
        #expect(onLane.normal == Vec3(0, 1, 0))
        #expect(road.surface(at: Vec3(road.laneCentreX(2) + 3, 0, -100)) == nil)   // beyond the outer lane edge
        #expect(road.barrier(near: Vec3(0, 0, -100), maxDistance: 50) == nil)
    }

    @Test func surfaceTuningDefaultsAndOverrides() throws {
        let tuning = try JSONDecoder().decode(SurfaceTuning.self, from: Data(#"{ "entries": { "verge": { "grip": 0.4, "dragMps2": 3 } } }"#.utf8))
        #expect(tuning.entry(for: .verge).grip == 0.4)
        #expect(tuning.entry(for: .asphalt) == SurfaceTuning.defaults[.asphalt])
        #expect(tuning.kerbStrikeKickMps == SurfaceTuning.defaultKerbStrikeKickMps)
        #expect(RoadSurfaceKind.allCases.allSatisfy { SurfaceTuning.defaults[$0] != nil })
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(SurfaceTuning.self, from: Data(#"{ "entries": { "mud": { "grip": 0.4, "dragMps2": 3 } } }"#.utf8))
        }
    }
}

// MARK: - C9 simulation version

@Suite struct SimulationVersionTests {
    private let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 9,
                                 gameClock: GameClock(weekday: 1, secondsSinceMidnight: 0))

    @Test func m1LogsAndGhostsDecodeAsM1AndEncodeAsBefore() throws {
        let log = InputLog(setup: setup, tickRate: TickRate(hz: 60), dataFingerprint: 1, simulationVersion: SimulationVersion.m1)
        let logText = try json(log)
        #expect(!logText.contains("simulationVersion"))
        #expect(try JSONDecoder().decode(InputLog.self, from: Data(logText.utf8)).simulationVersion == SimulationVersion.m1)

        let ghost = GhostTrack(setup: setup, tickRate: TickRate(hz: 60), finalSeconds: 1, samples: [],
                               simulationVersion: SimulationVersion.m1)
        let ghostText = try json(ghost)
        #expect(!ghostText.contains("simulationVersion"))
        #expect(try JSONDecoder().decode(GhostTrack.self, from: Data(ghostText.utf8)).simulationVersion == SimulationVersion.m1)
    }

    @Test func otherVersionsRoundTripAndRefuseResimulation() throws {
        var log = InputLog(setup: setup, tickRate: TickRate(hz: 60), dataFingerprint: 1,
                           simulationVersion: SimulationVersion.current + 1)
        log.append(.neutral)
        #expect(!log.canResimulate)
        let back = try JSONDecoder().decode(InputLog.self, from: Data(try json(log).utf8))
        #expect(back == log)

        let ghost = GhostTrack(setup: setup, tickRate: TickRate(hz: 60), finalSeconds: 1, samples: [],
                               simulationVersion: SimulationVersion.current + 1)
        #expect(!ghost.isCurrentPhysics)
        #expect(try JSONDecoder().decode(GhostTrack.self, from: Data(try json(ghost).utf8)) == ghost)
        #expect(InputLog(setup: setup, tickRate: TickRate(hz: 60), dataFingerprint: 1).canResimulate)
    }

    @Test func thisBuildSimulatesM2AndStampsNewLogsAndGhosts() throws {
        #expect(SimulationVersion.current == SimulationVersion.m2)
        #expect(SimulationVersion.m2 == 2)
        var log = InputLog(setup: setup, tickRate: TickRate(hz: 60), dataFingerprint: 1)
        log.append(.neutral)
        #expect(log.simulationVersion == 2)
        #expect(try json(log).contains(#""simulationVersion":2"#))
        #expect(try log.inputsForResimulation() == [.neutral])
        let ghost = GhostTrack(setup: setup, tickRate: TickRate(hz: 60), finalSeconds: 1, samples: [])
        #expect(ghost.isCurrentPhysics)
        #expect(try json(ghost).contains(#""simulationVersion":2"#))
    }

    /// C9: a log and ghost saved by an M1 build (no `simulationVersion` key) still load, are refused for
    /// re-simulation with a typed reason, and re-save byte for byte, so no player data is lost.
    @Test func m1LogsAndGhostsAreRefusedForResimulationButKeptIntact() throws {
        var m1Log = InputLog(setup: setup, tickRate: TickRate(hz: 60), dataFingerprint: 7, simulationVersion: SimulationVersion.m1)
        for _ in 0..<30 { m1Log.append(PlayerInput(steer: 0, throttle: 1, brake: 0)) }
        m1Log.append(.neutral)
        let savedByM1 = try json(m1Log)
        #expect(!savedByM1.contains("simulationVersion"))

        let loaded = try JSONDecoder().decode(InputLog.self, from: Data(savedByM1.utf8))
        #expect(loaded.simulationVersion == SimulationVersion.m1)
        #expect(!loaded.canResimulate)
        #expect(throws: ResimulationRefusal.simulationVersion(recorded: 1, current: 2)) {
            try loaded.inputsForResimulation()
        }
        #expect(loaded.runs == m1Log.runs && loaded.tickCount == 31 && loaded.setup == setup)
        #expect(try json(loaded) == savedByM1)

        let samples = [GhostTrack.Sample(tick: 0, pose: Pose(position: Vec3(x: 1, y: 0, z: 2), yaw: 0.5)),
                       GhostTrack.Sample(tick: 6, pose: Pose(position: Vec3(x: 3, y: 0, z: 9), yaw: 0.25))]
        let m1Ghost = GhostTrack(setup: setup, tickRate: TickRate(hz: 60), finalSeconds: 42.5, samples: samples,
                                 simulationVersion: SimulationVersion.m1)
        let ghostSavedByM1 = try json(m1Ghost)
        let ghost = try JSONDecoder().decode(GhostTrack.self, from: Data(ghostSavedByM1.utf8))
        #expect(!ghost.isCurrentPhysics)                 // labelled "older physics", never used for plausibility
        #expect(ghost.samples == samples && ghost.finalSeconds == 42.5)   // still plays back
        #expect(try json(ghost) == ghostSavedByM1)
    }
}
