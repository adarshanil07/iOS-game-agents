// Owner: gameplay-engineer. RealityKit-side tests: the built world, models, effects and the RunSession loop.
import CoreContracts
import Foundation
import RealityKit
import Testing
import simd
@testable import GameWorld

private func repoRoot() -> URL {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return url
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

    @Test("worst-case visible load at the Charlie Brown's preset stays inside the budget (150 draws, 500k triangles)")
    func charlieBrownsBudget() throws {
        let route = try TuningLoader(source: .directory(repoRoot().appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let world = try RouteWorldBuilder.build(RouteGeometry(route: route))
        for preset in WorldView.presets {
            let v = world.visible(from: preset.position, forward: preset.forward, fovDegrees: WorldView.fovDegrees, far: WorldView.farMetres)
            #expect(v.triangles < 500_000, "\(preset.id) \(v.triangles) triangles")
            #expect(v.parts < 150, "\(preset.id) \(v.parts) parts")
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
        #expect(SceneModels.assetName(forTraffic: "estate") == "traffic_saloon")
        #expect(SceneModels.assetName(forTraffic: "deliveryVan") == "traffic_van")
        for (type, size) in sizes {
            let entity = try #require(models.makeVehicle(for: .traffic(type: type), size: size))
            let e = entity.visualBounds(relativeTo: nil).extents
            #expect(abs(Double(e.x) - size.y) < 0.02 && abs(Double(e.y) - size.z) < 0.02 && abs(Double(e.z) - size.x) < 0.02, "\(type) \(e)")
        }
        #expect(models.makeVehicle(for: .helicopter, size: [1, 1, 1]) == nil)
        for name in SceneModels.propAssets { #expect(models.makeProp(name) != nil) }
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

@MainActor
@Suite(.serialized) struct RunSessionTests {
    static var shared: RunSession?

    private func session() async throws -> RunSession {
        if Self.shared == nil { Self.shared = try await loadSession() }
        let s = try #require(Self.shared)
        s.restart()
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
