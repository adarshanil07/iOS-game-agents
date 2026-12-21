// Owner: gameplay-engineer. RealityKit-side tests: the built world, models, effects and the RunSession loop.
import CoreContracts
import Foundation
import GameCore
import RoadNetwork
import RealityKit
import Testing
import WorldAssets
import simd
@testable import GameWorld

func repoRoot() -> URL {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return url
}

/// The worst-case draw estimate at each preset with every vehicle merged; the same inputs as `charlieBrownsBudget`.
@MainActor
func presetDrawEstimates(models: SceneModels) throws -> [Int] {
    let root = repoRoot()
    let route = try TuningLoader(source: .directory(root.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
    let geometry = RouteGeometry(route: route)
    let world = try RouteWorldBuilder.build(geometry)
    let tuning = try CoreTuning.load(TuningLoader(source: .directory(root.appending(path: "data/tuning"))))
    let vehicleParts = SceneModels.vehicleAssets.map { models.parts(of: $0) }.max() ?? 0
    let propParts = SceneModels.propAssets.map { models.parts(of: $0) }.max() ?? 0
    return WorldView.presets.map { preset in
        let v = world.visible(from: preset.position, forward: preset.forward, fovDegrees: WorldView.fovDegrees, far: WorldView.farMetres)
        let here = SIMD3<Float>(preset.position.x, 0, preset.position.z)
        let nearProps = geometry.placements.filter {
            simd_length(RenderSpace.position($0.position) * SIMD3<Float>(1, 0, 1) - here) <= WorldView.propActivateMetres
        }.count
        return DrawEstimate.total(tileParts: v.parts, vehicles: tuning.traffic.maxActiveVehicles, partsPerVehicle: vehicleParts,
                                  propParts: nearProps * propParts)
    }
}

private let setup = RunSetup(mode: .freeRoam, sections: [SectionID("r1s1")], car: CarID("nippy"), ranked: false, seed: 1_406_001,
                             gameClock: GameClock(weekday: 2, secondsSinceMidnight: 12 * 3600))

@MainActor
private func loadSession() async throws -> RunSession {
    let root = repoRoot()
    return try await RunSession.load(setup: setup, tuningSource: .directory(root.appending(path: "data/tuning")),
                                     routeSource: .directory(root.appending(path: "data/routes")))
}

@MainActor
@Suite struct WorldBuildTests {
    @Test("the RealityKit build makes one entity per tile with every part and triangle, and textures load")
    func buildsEntities() async throws {
        let route = try TuningLoader(source: .directory(repoRoot().appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let geo = RouteGeometry(route: route)
        let world = try RouteWorldBuilder.build(geo, materials: try await SurfaceMaterials.textured())
        #expect(world.root.children.count == world.tiles.count)
        #expect(world.tiles.count == geo.sink.tiles.count)
        #expect(world.totalTriangles == geo.sink.totalTriangles)
        let parts = geo.sink.tiles.values.reduce(0) { total, batches in total + batches.values.filter { !$0.isEmpty }.count }
        #expect(world.totalParts == parts)
    }

    @Test("worst-case draw estimate at every preset (tiles + a full set of vehicles + props in range + effects) stays inside 150 draws and 500k triangles")
    func charlieBrownsBudget() async throws {
        let root = repoRoot()
        let route = try TuningLoader(source: .directory(root.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let geometry = RouteGeometry(route: route)
        let world = try RouteWorldBuilder.build(geometry)
        let models = try await SceneModels.load()
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(root.appending(path: "data/tuning"))))
        // Counted: the player plus `maxActiveVehicles` traffic cars (the cap the TrafficDirector enforces).
        // NOT counted: police cars (PoliceDirector spawns them outside that cap, each one is a saloon model =
        // 1 draw) and the helicopter (no model, so no draw). Follow-up: add a police allowance once police.json
        // fixes a maximum; until then the 150-draw margin at the busiest preset has to cover them.
        let maxVehicles = tuning.traffic.maxActiveVehicles
        let vehicleParts = SceneModels.vehicleAssets.map { models.parts(of: $0) }.max() ?? 0
        let propParts = SceneModels.propAssets.map { models.parts(of: $0) }.max() ?? 0
        #expect(maxVehicles > 0 && vehicleParts >= 1)
        for preset in WorldView.presets {
            let v = world.visible(from: preset.position, forward: preset.forward, fovDegrees: WorldView.fovDegrees, far: WorldView.farMetres)
            let here = SIMD3<Float>(preset.position.x, 0, preset.position.z)
            let nearProps = geometry.placements.filter {
                simd_length(RenderSpace.position($0.position) * SIMD3<Float>(1, 0, 1) - here) <= WorldView.propActivateMetres
            }.count
            let draws = DrawEstimate.total(tileParts: v.parts, vehicles: maxVehicles, partsPerVehicle: vehicleParts,
                                           propParts: nearProps * propParts)
            let before = DrawEstimate.total(tileParts: v.parts, vehicles: maxVehicles, partsPerVehicle: 5, propParts: geometry.placements.count * propParts)
            print("DRAWS \(preset.id): after \(draws) (tiles \(v.parts), vehicles \(maxVehicles + 1) x \(vehicleParts), props \(nearProps) x \(propParts)) before-fix \(before)")
            #expect(v.triangles < 500_000, "\(preset.id) \(v.triangles) triangles")
            #expect(draws < 150, "\(preset.id) \(draws) draws")
        }
        // And the whole scene in one view (nothing culled) is still inside the triangle budget.
        #expect(world.totalTriangles < 500_000)
    }
}

@MainActor
@Suite struct ModelTests {
    @Test("traffic types map to models and every vehicle fits its traffic.json box")
    func trafficModels() async throws {
        let models = try await SceneModels.load()
        let sizes: [String: Vec3] = ["hatchback": [4.05, 1.78, 1.48], "saloon": [4.75, 1.83, 1.45], "smallVan": [4.40, 1.80, 1.85],
                                     "bus": [10.9, 2.55, 4.4], "lorry": [10.0, 2.55, 3.8], "blackCab": [4.85, 1.94, 1.85]]
        #expect(SceneModels.assetName(forTraffic: "estate") == "traffic_estate")
        #expect(SceneModels.assetName(forTraffic: "blackCab") == "traffic_cab")
        #expect(SceneModels.assetName(forTraffic: "deliveryVan") == "traffic_van")
        for (type, size) in sizes {
            let entity = try #require(models.makeVehicle(for: .traffic(type: type), size: size))
            let e = entity.visualBounds(relativeTo: nil).extents
            #expect(abs(Double(e.x) - size.y) < 0.02 && abs(Double(e.y) - size.z) < 0.02 && abs(Double(e.z) - size.x) < 0.02, "\(type) \(e)")
        }
        #expect(models.makeVehicle(for: .helicopter, size: [1, 1, 1]) == nil)
        for name in SceneModels.propAssets { #expect(models.makeProp(name) != nil) }
    }

    @Test("each vehicle model is one mesh part with one material, and keeps the colours of the original parts")
    func vehiclesAreOneDraw() async throws {
        let models = try await SceneModels.load()
        for name in SceneModels.vehicleAssets { #expect(models.parts(of: name) == 1, "\(name)") }
        let original = try await Entity(named: "traffic_saloon", in: WorldAssets.bundle)
        let merged = try await MaterialMerge.merge(original, name: "traffic_saloon")
        #expect(merged.colourCount >= 4)                          // body, glass, tyres, lamps, tail lamps
        #expect(merged.entity.model?.materials.count == 1)
        let a = original.visualBounds(relativeTo: nil).extents, b = merged.entity.visualBounds(relativeTo: nil).extents
        #expect(simd_length(a - b) < 0.001)
    }

    @Test("the new prop kinds each get their own surface, not the generic orange box")
    func propLooks() throws {
        let route = try TuningLoader(source: .directory(repoRoot().appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let geometry = RouteGeometry(route: route)
        let kinds = Set(geometry.sink.tiles.values.flatMap { $0.filter { !$0.value.isEmpty }.keys })
        #expect(kinds.isSuperset(of: [.propBollard, .propBarrier, .propRoadworks]))
        #expect(!kinds.contains(.prop))                           // every kind in r1s1 has its own look
    }
}

@MainActor
@Suite struct EffectTests {
    @Test("speed lines switch on above 60% of top speed and never under Reduce Motion")
    func speedLines() {
        let lines = SpeedLines()
        lines.update(dt: 0.016, speedFraction: 0.5, boosting: false, metresPerSecond: 20, reduceMotion: false)
        #expect(!lines.root.isEnabled)
        lines.update(dt: 0.016, speedFraction: 0.9, boosting: false, metresPerSecond: 40, reduceMotion: false)
        #expect(lines.root.isEnabled)
        lines.update(dt: 0.016, speedFraction: 1, boosting: true, metresPerSecond: 44, reduceMotion: true)
        #expect(!lines.root.isEnabled)
    }

    @Test("flash peaks then fades out; Reduce Motion is dimmer and slower")
    func flash() {
        let f = CameraFlash()
        f.trigger(reduceMotion: false)
        f.update(dt: 0.01)
        #expect(f.entity.isEnabled)
        for _ in 0..<40 { f.update(dt: 0.01) }
        #expect(!f.entity.isEnabled)
        f.trigger(reduceMotion: true)
        for _ in 0..<40 { f.update(dt: 0.01) }
        #expect(f.entity.isEnabled)        // 0.4 s into a 0.7 s fade
        #expect(CameraFlash.reducedPeakOpacity < CameraFlash.peakOpacity && CameraFlash.reducedSeconds > CameraFlash.seconds)
    }
}

private struct TestFailure: Error {}

@MainActor
@Suite struct RunSessionTests {
    /// A fresh session per test (nothing is shared between tests).
    private func session() async throws -> RunSession {
        let s = try await loadSession()
        s.autopilot = false
        return s
    }

    @Test("a frame runs the fixed ticks the accumulator allows and logs every input")
    func fixedStep() async throws {
        let s = try await session()
        s.input = PlayerInput(steer: 0, throttle: 1, brake: 0)
        s.frame(deltaTime: 0.1)           // 6 ticks at 60 Hz
        #expect(s.inputLog.tickCount == 6)
        #expect(s.state.tick == 6)
        s.frame(deltaTime: 1.0 / 240)     // a quarter tick: nothing runs yet
        #expect(s.inputLog.tickCount == 6)
        s.frame(deltaTime: 100)           // clamped to maxFrameSeconds: no death spiral
        #expect(s.inputLog.tickCount <= 6 + 15)
        #expect(s.inputLog.expanded().allSatisfy { $0 == s.input })
    }

    @Test("pausing freezes ticks and resuming does not burst")
    func pause() async throws {
        let s = try await session()
        s.frame(deltaTime: 1.0 / 60)
        let before = s.state.tick
        s.isPaused = true
        s.frame(deltaTime: 0.2)
        #expect(s.state.tick == before)
        s.isPaused = false
        s.frame(deltaTime: 1.0 / 60)
        #expect(s.state.tick <= before + 2)
    }

    @Test("restart gives a fresh simulation with the same setup and an empty log")
    func restart() async throws {
        let s = try await session()
        s.frame(deltaTime: 0.2)
        #expect(s.state.tick > 0)
        s.restart()
        #expect(s.state.tick == 0)
        #expect(s.inputLog.tickCount == 0)
        #expect(s.result == nil)
        #expect(s.inputLog.setup == setup)
    }

    @Test("a restart that cannot build a simulation fails visibly: error published, run frozen, old run kept")
    func restartFailure() async throws {
        let s = try await session()
        s.frame(deltaTime: 0.2)
        let tick = s.state.tick
        s.simulationFactory = { _, _, _, _ in throw TestFailure() }
        s.restart()
        #expect(s.restartError is TestFailure)
        #expect(s.isPaused)
        #expect(s.state.tick == tick)
        s.simulationFactory = { try Simulation(setup: $0, tuning: $1, road: $2, firstRun: $3) }
        s.restart()
        #expect(s.restartError == nil)
        #expect(!s.isPaused && s.state.tick == 0)
    }

    @Test("a van pick that fails is an error, not an empty list")
    func vanErrorsPropagate() throws {
        let root = repoRoot()
        let route = try TuningLoader(source: .directory(root.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let graph = try RoadGraph(sections: [route])
        var tuning = try CoreTuning.load(TuningLoader(source: .directory(root.appending(path: "data/tuning"))))
        let timeTrial = RunSetup(mode: .timeTrial, sections: [SectionID("r1s1")], car: CarID("nippy"), ranked: false, seed: 1,
                                 gameClock: GameClock(weekday: 2, secondsSinceMidnight: 12 * 3600))
        let van = try RunSession.activeVans(setup: timeTrial, tuning: tuning, road: graph, firstRun: true)
        #expect(van == [CameraID("r1s1_van1")])
        tuning.tutorial.firstRun.mobileVanCandidateId = "no_such_van"
        #expect(throws: (any Error).self) {
            try RunSession.activeVans(setup: timeTrial, tuning: tuning, road: graph, firstRun: true)
        }
    }

    @Test("props exist only near the player: the far ones are not built, and they follow the car")
    func propsByDistance() async throws {
        let s = try await session()
        let props = s.props
        #expect(props.totalCount > 0 && props.liveCount < props.totalCount)
        func allLiveNear() -> Bool {
            let p = RenderSpace.position(s.state.player.pose.position)
            return props.slots.allSatisfy { slot in
                guard slot.entity != nil else { return true }
                let d = slot.position - p
                return (d.x * d.x + d.z * d.z).squareRoot() <= props.dropMetres
            }
        }
        #expect(allLiveNear())
        s.autopilot = true
        let before = props.slots.map { $0.entity == nil }
        for _ in 0..<(60 * 25) { s.frame(deltaTime: 1.0 / 60) }
        #expect(allLiveNear())
        #expect(props.slots.map { $0.entity == nil } != before)   // some props came in, some went out
    }

    @Test("T-052: the autopilot drives the real r1s1 route to .finished within the cap, for two van seeds, with no penalties")
    func autopilotFinishes() async throws {
        for van in [UInt64(11), 987_654] {
            let root = repoRoot()
            var run = setup
            run.mode = .timeTrial
            run.vanSeed = van
            let s = try await RunSession.load(setup: run, tuningSource: .directory(root.appending(path: "data/tuning")),
                                              routeSource: .directory(root.appending(path: "data/routes")))
            s.autopilot = true
            let cap = 600.0
            var seconds = 0.0
            while s.result == nil, seconds < cap { s.frame(deltaTime: 1.0 / 20); seconds += 1.0 / 20 }
            print("T-052 vanSeed \(van) finished at \(seconds) s, outcome \(String(describing: s.result?.outcome)) penalties \(s.state.penalties)")
            #expect(s.result?.outcome == .finished)
            #expect(s.state.penalties.isEmpty)
        }
    }

    @Test("a load that is cancelled throws CancellationError and builds nothing")
    func loadCancellation() async throws {
        let root = repoRoot()
        let task = Task { @MainActor in
            try await RunSession.load(setup: setup, tuningSource: .directory(root.appending(path: "data/tuning")),
                                      routeSource: .directory(root.appending(path: "data/routes")))
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test("observers hear the events once per frame, and a quit ends the run")
    func observersAndQuit() async throws {
        final class Spy: GameEventObserver {
            var events: [GameEvent] = []
            var calls = 0
            func handle(_ events: [GameEvent], hud: HUDSnapshot) { self.events += events; calls += 1 }
        }
        let s = try await session()
        let spy = Spy()
        s.addObserver(spy)
        for _ in 0..<60 { s.frame(deltaTime: 1.0 / 30) }       // 2 s of play: the countdown beeps
        #expect(spy.events.contains { if case .countdown = $0 { true } else { false } })
        #expect(spy.calls <= 60)
        s.quit()
        #expect(s.result?.outcome == .quit)
        #expect(spy.events.contains { if case .ended = $0 { true } else { false } })
        let tick = s.state.tick
        s.frame(deltaTime: 0.5)
        #expect(s.state.tick == tick)         // an ended run stops ticking
    }

    @Test("entities follow the simulation: the player moves, and every traffic vehicle has one entity")
    func entitiesFollowState() async throws {
        let s = try await session()
        s.autopilot = true
        let start = s.state.player.pose.position
        for _ in 0..<(60 * 25) { s.frame(deltaTime: 1.0 / 60) }   // 25 s: past the countdown, into traffic
        #expect(s.hud.speedMph > 0)
        #expect(s.hud.routeFraction > 0)
        let drawn = s.state.vehicles.filter { if case .helicopter = $0.kind { false } else { true } }.count
        #expect(s.vehicleEntityCount == drawn)
        #expect(simd_length(s.state.player.pose.position - start) > 50)
        print("TRAFFIC entities=\(s.vehicleEntityCount)")
    }

    @Test("the HUD publishes only when a value changes")
    func hudPublishes() async throws {
        let s = try await session()
        let first = s.hud
        s.frame(deltaTime: 1.0 / 240)
        #expect(s.hud == first)
    }

    @Test("data fingerprint is stable and changes with the route data")
    func fingerprint() throws {
        let root = repoRoot()
        let a = try RunSession.fingerprint(.directory(root.appending(path: "data/tuning")), .directory(root.appending(path: "data/routes")), SectionID("r1s1"))
        let b = try RunSession.fingerprint(.directory(root.appending(path: "data/tuning")), .directory(root.appending(path: "data/routes")), SectionID("r1s1"))
        #expect(a == b && a != 0)
        #expect(throws: (any Error).self) {
            try RunSession.fingerprint(.directory(root.appending(path: "data/tuning")), .directory(root.appending(path: "data/routes")), SectionID("nope"))
        }
    }
}

@MainActor
@Suite struct PropStreamerTests {
    @Test("a prop is built inside the activate radius, kept inside the drop radius, and removed beyond it")
    func hysteresis() async throws {
        let models = try await SceneModels.load()
        let slots = [0, 100, 1000].map { PropStreamer.Slot(asset: "sign_speed_30", position: [Float($0), 0, 0], orientation: .init(), entity: nil) }
        let streamer = PropStreamer(models: models, slots: slots, activateMetres: 200, dropMetres: 300)
        streamer.update(player: .zero)
        #expect(streamer.liveCount == 2 && streamer.root.children.count == 2)
        streamer.update(player: [250, 0, 0])       // 100 m prop is 150 away (keep), 0 m prop is 250 away (inside drop: keep)
        #expect(streamer.liveCount == 2)
        streamer.update(player: [1000, 0, 0])
        #expect(streamer.liveCount == 1 && streamer.root.children.count == 1 && streamer.slots[2].entity != nil)
        #expect(streamer.liveParts == models.parts(of: "sign_speed_30"))
    }

    @Test("a spawned prop and the extra receivers get the sky light, and are relinked when it is swapped")
    func propsReceiveSkyLight() async throws {
        let models = try await SceneModels.load()
        let slots = [PropStreamer.Slot(asset: "sign_speed_30", position: .zero, orientation: .init(), entity: nil)]
        let streamer = PropStreamer(models: models, slots: slots, activateMetres: 200, dropMetres: 300)
        let tile = Entity()
        streamer.extraReceivers = [tile]
        let session = Entity()
        session.addChild(streamer.root)
        let ibl = Entity()
        ibl.name = PropStreamer.iblName
        session.addChild(ibl)
        streamer.update(player: .zero)
        let prop = try #require(streamer.slots[0].entity)
        #expect(prop.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === ibl)
        #expect(tile.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === ibl)
        ibl.removeFromParent()
        let swapped = Entity()
        swapped.name = PropStreamer.iblName
        session.addChild(swapped)
        streamer.update(player: .zero)
        #expect(prop.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === swapped)
        #expect(tile.components[ImageBasedLightReceiverComponent.self]?.imageBasedLight === swapped)
        swapped.removeFromParent()
        streamer.update(player: .zero)
        #expect(prop.components[ImageBasedLightReceiverComponent.self] == nil)
        #expect(tile.components[ImageBasedLightReceiverComponent.self] == nil)
    }
}

#if DEBUG
@MainActor
@Suite struct PreviewCancellationTests {
    @Test("a cancelled preview load leaves no world and no error")
    func previewLoadCancelled() async {
        let model = WorldPreviewModel()
        let source = DataSource.directory(repoRoot().appending(path: "data/routes"))
        let task = Task { @MainActor in await model.load(routeSource: source) }
        task.cancel()
        await task.value
        #expect(model.world == nil && !model.status.hasPrefix("Failed"))
    }
}
#endif
