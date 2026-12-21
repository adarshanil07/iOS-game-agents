// Owner: gameplay-engineer. The merged one-draw vehicle must be the same shape as the USDZ it came from.
import CoreContracts
import Foundation
import RealityKit
import Testing
import WorldAssets
import simd
@testable import GameWorld

@MainActor
private func models(of entity: Entity) -> [ModelEntity] {
    var found: [ModelEntity] = []
    func walk(_ e: Entity) {
        if let m = e as? ModelEntity, m.model != nil { found.append(m) }
        for c in e.children { walk(c) }
    }
    walk(entity)
    return found
}

/// Triangles actually drawn, with instances counted (a model instanced twice draws twice).
@MainActor
private func drawnTriangles(_ entity: Entity) throws -> Int {
    try models(of: entity).reduce(0) { total, e in
        total + (try MaterialMerge.placedModels(e.model!.mesh.contents, name: "test")).reduce(0) { sum, placed in
            sum + placed.0.parts.reduce(0) { $0 + ($1.triangleIndices?.elements.count ?? 0) / 3 }
        }
    }
}

@MainActor
@Suite struct VehicleMergeTests {
    /// Fixed triangle counts per vehicle asset (instances counted); update deliberately when a model changes.
    static let expectedTriangles: [String: Int] = [
        "car_nippy": 3324, "car_saunter": 3420, "car_errand": 3122, "traffic_hatchback": 3420, "traffic_saloon": 3420,
        "traffic_estate": 3228, "traffic_van": 3266, "traffic_cab": 3363, "traffic_lorry": 2512, "traffic_bus": 2644,
    ]

    @Test("a dangling mesh instance throws badMesh instead of being dropped")
    func danglingInstanceThrows() throws {
        #expect(throws: MaterialMergeError.self) {
            _ = try MaterialMerge.resolve([0, 1, 2], name: "x") { $0 == 1 ? nil : $0 }
        }
        #expect(try MaterialMerge.resolve([0, 1], name: "x") { $0 + 1 } == [1, 2])
    }

    @Test("every vehicle model keeps its bounds and triangle count (instances counted) when merged to one draw")
    func mergedMatchesOriginal() async throws {
        for name in SceneModels.vehicleAssets {
            let original = try await Entity(named: name, in: WorldAssets.bundle)
            let merged = try await MaterialMerge.merge(original, name: name).entity
            let a = original.visualBounds(relativeTo: nil), b = merged.visualBounds(relativeTo: nil)
            #expect(simd_length(a.min - b.min) < 0.01 && simd_length(a.max - b.max) < 0.01, "\(name) bounds")
            let count = try drawnTriangles(merged)
            #expect(try drawnTriangles(original) == count, "\(name) triangles")
            #expect(count == Self.expectedTriangles[name], "\(name) triangles \(count) vs pinned")
            #expect(Self.expectedTriangles.keys.contains(name), "\(name) has no pinned count")
        }
    }

    @Test("car_nippy has tyre-coloured geometry at all four wheel corners")
    func nippyWheelsAtCorners() async throws {
        let original = try await Entity(named: "car_nippy", in: WorldAssets.bundle)
        let merged = try await MaterialMerge.merge(original, name: "car_nippy").entity
        let part = try #require(merged.model?.mesh.contents.models.first?.parts.first)
        let positions = part.positions.elements
        let uvs = try #require(part.textureCoordinates?.elements)
        // Palette slots are in first-seen order, so the tyre pixel is the one whose original colour is near-black
        // and whose vertices reach the ground. Find the slot with the lowest vertices.
        var lowest: [Float: Float] = [:]
        for (p, uv) in zip(positions, uvs) { lowest[uv.x] = min(lowest[uv.x] ?? .infinity, p.y) }
        let tyreSlot = try #require(lowest.min { $0.value < $1.value }?.key)
        let tyre = zip(positions, uvs).filter { $0.1.x == tyreSlot }.map(\.0)
        let box = original.visualBounds(relativeTo: nil)
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                let corner = SIMD3<Float>(sx * (box.extents.x / 2 - 0.1), 0.2, sz * (box.extents.z / 2 - 0.5))
                let near = tyre.contains { abs($0.x - corner.x) < 0.25 && abs($0.y - corner.y) < 0.35 && abs($0.z - corner.z) < 0.5 }
                #expect(near, "no tyre geometry near corner \(sx) \(sz)")
            }
        }
    }

    private func settle(_ pitch: Double, _ a: Pose, _ b: Pose, ticks: Int = 120) -> Double {
        var p = pitch
        for _ in 0..<ticks { p = VehicleSync.nextPitch(p, from: a, to: b, dt: 1.0 / 60) }
        return p
    }

    @Test("a vehicle on a ramp settles to the gradient, flat road gives zero")
    func pitchFollowsRamp() {
        let o = Pose(position: [0, 0, 0], yaw: 0)
        #expect(abs(settle(0, o, Pose(position: [0, 0, -1], yaw: 0))) < 1e-9)
        let up = settle(0, o, Pose(position: [0, 0.1, -1], yaw: 0))
        #expect(abs(up - atan(0.1)) < 1e-3)
    }

    @Test("stopped on a ramp keeps its tilt")
    func stoppedHolds() {
        let o = Pose(position: [0, 3, 0], yaw: 0)
        #expect(VehicleSync.nextPitch(0.12, from: o, to: o, dt: 1.0 / 60) == 0.12)
        #expect(VehicleSync.nextPitch(0.12, from: o, to: Pose(position: [0, 3.05, 0.0005], yaw: 0), dt: 1.0 / 60) == 0.12)
    }

    @Test("reversing up a ramp tilts nose-up like driving up it")
    func reverseSameSign() {
        // Heading north (-Z), road rises to the north. Forward: climbs; reverse: slides back down.
        let fwd = settle(0, Pose(position: [0, 0, 0], yaw: 0), Pose(position: [0, 0.1, -1], yaw: 0))
        let rev = settle(0, Pose(position: [0, 0.1, -1], yaw: 0), Pose(position: [0, 0, 0], yaw: 0))
        #expect(fwd > 0.09 && abs(fwd - rev) < 1e-9)
        // Rotated heading (east, yaw -90 degrees): same result.
        let yaw = -Double.pi / 2
        let up = settle(0, Pose(position: [0, 0, 0], yaw: yaw), Pose(position: [1, 0.1, 0], yaw: yaw))
        let back = settle(0, Pose(position: [1, 0.1, 0], yaw: yaw), Pose(position: [0, 0, 0], yaw: yaw))
        #expect(up > 0.09 && abs(up - back) < 1e-9)
    }

    @Test("one height step in the road does not snap the tilt")
    func stepDoesNotSnap() {
        let p = VehicleSync.nextPitch(0, from: Pose(position: [0, 0, 0], yaw: 0), to: Pose(position: [0, 0.8, -1.4], yaw: 0), dt: 1.0 / 60)
        #expect(p > 0 && p <= VehicleSync.maxPitchRate / 60 + 1e-9)
        #expect(settle(0, Pose(position: [0, 0, 0], yaw: 0), Pose(position: [0, 0.8, -1.4], yaw: 0)) <= VehicleSync.maxPitch)
    }

    @Test("the ease does not depend on frame rate")
    func rateIndependent() {
        let a = Pose(position: [0, 0, 0], yaw: 0), b = Pose(position: [0, 0.1, -1], yaw: 0)
        var p60 = 0.0, p120 = 0.0
        for _ in 0..<30 { p60 = VehicleSync.nextPitch(p60, from: a, to: b, dt: 1.0 / 60) }
        for _ in 0..<60 { p120 = VehicleSync.nextPitch(p120, from: a, to: b, dt: 1.0 / 120) }
        #expect(abs(p60 - p120) < 1e-9)
    }

    @MainActor
    @Test("tilt state is dropped on despawn and reset on teleport or id reuse")
    func stateCleanup() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        func car(_ id: UInt32, _ pose: Pose) -> VehicleState {
            VehicleState(id: VehicleID(id), kind: .traffic(type: "hatchback"), pose: pose, speedMps: 5, steerAngle: 0,
                         lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
        }
        let player = car(0, Pose(position: [100, 0, 100], yaw: 0))
        for i in 0..<30 {
            sync.record(player: player, vehicles: [car(7, Pose(position: [0, 0.1 * Double(i), -Double(i)], yaw: 0))], dt: 1.0 / 60)
        }
        #expect((sync.pitch(of: VehicleID(7)) ?? 0) > 0.05)
        // Teleport (more than 8 m in one tick) resets the tilt.
        sync.record(player: player, vehicles: [car(7, Pose(position: [500, 50, 500], yaw: 0))], dt: 1.0 / 60)
        #expect(sync.pitch(of: VehicleID(7)) == 0)
        for i in 0..<30 {
            sync.record(player: player, vehicles: [car(7, Pose(position: [500, 50 + 0.1 * Double(i), 500 - Double(i)], yaw: 0))], dt: 1.0 / 60)
        }
        #expect((sync.pitch(of: VehicleID(7)) ?? 0) > 0.05)
        // Despawn drops the state; a reused id starts from zero.
        sync.record(player: player, vehicles: [], dt: 1.0 / 60)
        #expect(sync.pitch(of: VehicleID(7)) == nil && sync.vehicleCount == 0)
        sync.record(player: player, vehicles: [car(7, Pose(position: [0, 0, 0], yaw: 0))], dt: 1.0 / 60)
        #expect(sync.pitch(of: VehicleID(7)) == 0)
    }

    @Test("the player's tilt resets on teleport and on removeAll")
    func playerTiltResets() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        func me(_ pose: Pose) -> VehicleState {
            VehicleState(id: VehicleID(0), kind: .player(CarID("nippy")), pose: pose, speedMps: 5, steerAngle: 0,
                         lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
        }
        for i in 0..<30 { sync.record(player: me(Pose(position: [0, 0.1 * Double(i), -Double(i)], yaw: 0)), vehicles: [], dt: 1.0 / 60) }
        #expect(sync.playerPitchNow > 0.05)
        sync.record(player: me(Pose(position: [500, 50, 500], yaw: 0)), vehicles: [], dt: 1.0 / 60)
        #expect(sync.playerPitchNow == 0)
        for i in 0..<30 { sync.record(player: me(Pose(position: [500, 50 + 0.1 * Double(i), 500 - Double(i)], yaw: 0)), vehicles: [], dt: 1.0 / 60) }
        #expect(sync.playerPitchNow > 0.05)
        sync.removeAll()
        #expect(sync.playerPitchNow == 0)
    }
}
