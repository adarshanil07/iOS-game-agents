// Owner: gameplay-engineer. T-124: the new car models are wired, wheels spin and steer, lamps light, bodies tilt.
import CoreContracts
import Foundation
import RealityKit
import Testing
import simd
@testable import GameWorld

@MainActor
private func state(_ id: UInt32, kind: VehicleKind, at p: SIMD3<Double> = [0, 0, 0], speed: Double = 0, steer: Double = 0,
                   lights: VehicleState.VehicleLights = [], dynamics: VehicleDynamicsState? = nil) -> VehicleState {
    VehicleState(id: VehicleID(id), kind: kind, pose: Pose(position: p, yaw: 0), speedMps: speed, steerAngle: steer, lane: nil,
                 indicator: .none, lights: lights, spinning: false, size: Vec3(4.5, 1.8, 1.5), dynamics: dynamics)
}

@MainActor
private func tailIntensity(_ root: Entity) -> Float? {
    var found: Float?
    func walk(_ e: Entity) {
        if e.name == "lamp_tail", let m = (e as? ModelEntity)?.model?.materials.first as? PhysicallyBasedMaterial { found = m.emissiveIntensity }
        for c in e.children { walk(c) }
    }
    walk(root)
    return found
}

@MainActor
@Suite struct VehicleWiringTests {
    @Test("the new models are mapped: estate, black cab, and the Saunter and Errand player cars")
    func mapping() {
        #expect(SceneModels.assetName(forTraffic: "estate") == "traffic_estate")
        #expect(SceneModels.assetName(forTraffic: "blackCab") == "traffic_cab")
        #expect(SceneModels.assetName(forTraffic: "suv") == "traffic_saloon")
        #expect(SceneModels.assetName(for: .player(CarID("saunter"))) == "car_saunter")
        #expect(SceneModels.assetName(for: .player(CarID("errand"))) == "car_errand")
        #expect(SceneModels.assetName(for: .player(CarID("nippy"))) == "car_nippy")
        #expect(SceneModels.assetName(for: .player(CarID("zing"))) == "car_nippy")
    }

    @Test("every detailed model keeps four wheel nodes and a tail lamp, in at most 8 parts, with the merged model at 1")
    func detailedModels() async throws {
        let models = try await SceneModels.load()
        for name in SceneModels.vehicleAssets {
            #expect(models.parts(of: name) == 1, "\(name) merged")
            let parts = models.detailedPartCounts[name] ?? 0
            #expect(parts >= 6 && parts <= 8, "\(name) detailed parts \(parts)")
        }
        for id in ["nippy", "saunter", "errand"] {
            let car = try #require(models.makeVehicle(for: .player(CarID(id)), size: Vec3(4.5, 1.8, 1.5), detailed: true))
            let rig = try #require(VehicleRig(model: car.children[0]), Comment(rawValue: id))
            #expect(rig.wheels.count == 4 && rig.lampCount >= 1, Comment(rawValue: id))
            #expect(rig.wheels.allSatisfy { $0.radius > 0.2 && $0.radius < 0.5 }, Comment(rawValue: "\(id) wheel radius"))
        }
        // Merged vehicles have no wheel nodes.
        let far = try #require(models.makeVehicle(for: .traffic(type: "estate"), size: Vec3(4.9, 1.83, 1.5)))
        #expect(VehicleRig(model: far.children[0]) == nil)
    }

    @Test("wheels spin with speed, the front pair steers, and reversing spins the other way")
    func wheelsSpinAndSteer() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        let kind = VehicleKind.player(CarID("saunter"))
        for _ in 0..<30 { sync.record(player: state(0, kind: kind, speed: 12, steer: 0.3), vehicles: [], dt: 1.0 / 60) }
        sync.apply(alpha: 1)
        let car = try #require(sync.playerEntity)
        let front = try #require(car.findEntity(named: "wheel_fl")), rear = try #require(car.findEntity(named: "wheel_rl"))
        #expect(sync.playerWheelCount == 4)
        // Rear wheel: pure spin about x (no yaw), and it has turned.
        #expect(abs(rear.orientation.angle) > 0.05)
        #expect(abs(rear.orientation.axis.y) < 1e-3 && abs(abs(rear.orientation.axis.x) - 1) < 1e-3)
        // GameCore steer is right-positive. The axle of the front wheel (which spin does not move) turns with it.
        let axle = front.orientation.act([1, 0, 0])
        #expect(axle.z > 0.2, "front axle \(axle)")
        #expect(abs(rear.orientation.act([1, 0, 0]).z) < 1e-3)
        // Spin follows distance: the first record only places the car, then 29 ticks of 12 m/s.
        let r = Double(try #require(VehicleRig(model: car.children[0])).wheels[2].radius)
        let turns = (12.0 * 29 / 60 / r).truncatingRemainder(dividingBy: 2 * .pi)
        let top = simd_quatf(angle: Float(-turns), axis: [1, 0, 0]).act([0, 1, 0])
        #expect(simd_length(rear.orientation.act([0, 1, 0]) - top) < 0.05, "spin")
        // Reverse: the rear wheel ends up turning back the other way.
        let before = rear.orientation
        for _ in 0..<5 { sync.record(player: state(0, kind: kind, speed: -12), vehicles: [], dt: 1.0 / 60) }
        sync.apply(alpha: 1)
        #expect(rear.orientation != before)
    }

    @Test("brake lights glow while braking and dim again afterwards")
    func brakeLights() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        let kind = VehicleKind.player(CarID("nippy"))
        sync.record(player: state(0, kind: kind, speed: 10), vehicles: [], dt: 1.0 / 60)
        let car = try #require(sync.playerEntity)
        let idle = try #require(tailIntensity(car))
        sync.record(player: state(0, kind: kind, speed: 10, lights: .brake), vehicles: [], dt: 1.0 / 60)
        let lit = try #require(tailIntensity(car))
        #expect(lit > idle * 2)
        sync.record(player: state(0, kind: kind, speed: 10), vehicles: [], dt: 1.0 / 60)
        #expect(tailIntensity(car) == idle)
    }

    @Test("the body pitches nose-down under braking and rolls with lateral load, within limits")
    func bodyAttitude() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        let kind = VehicleKind.player(CarID("nippy"))
        var d = VehicleDynamicsState.atRest
        sync.record(player: state(0, kind: kind, dynamics: d), vehicles: [], dt: 1.0 / 60)
        sync.apply(alpha: 1)
        let car = try #require(sync.playerEntity)
        #expect(abs(car.orientation.angle) < 1e-4)
        d.loadTransferLongitudinal = 0.4      // braking: weight to the front
        sync.record(player: state(0, kind: kind, dynamics: d), vehicles: [], dt: 1.0 / 60)
        sync.apply(alpha: 1)
        let nose = car.orientation.act([0, 0, -1]).y
        #expect(nose < -0.01, "nose y \(nose)")
        #expect(abs(car.orientation.angle) <= Float(VehicleLook.maxAttitudePitch) + 1e-4)
        d.loadTransferLongitudinal = 0
        d.loadTransferLateral = 0.5           // turning left: weight to the right, body rolls onto its right side
        sync.record(player: state(0, kind: kind, dynamics: d), vehicles: [], dt: 1.0 / 60)
        sync.apply(alpha: 1)
        let up = car.orientation.act([1, 0, 0]).y
        #expect(up < -0.01, "right side y \(up)")
    }

    @Test("only the nearest two traffic cars get the detailed model, and they hand over as others come closer")
    func nearTrafficDetail() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        let me = state(0, kind: .player(CarID("nippy")))
        func car(_ id: UInt32, _ z: Double) -> VehicleState { state(id, kind: .traffic(type: "estate"), at: [0, 0, z]) }
        sync.record(player: me, vehicles: [car(1, -10), car(2, -20), car(3, -30), car(4, -200)], dt: 1.0 / 60)
        #expect(sync.isDetailed(VehicleID(1)) == true && sync.isDetailed(VehicleID(2)) == true)
        #expect(sync.isDetailed(VehicleID(3)) == false && sync.isDetailed(VehicleID(4)) == false)
        #expect(sync.detailedTrafficCount == VehicleLook.maxDetailedTraffic)
        // Car 3 only a little closer than car 2 (inside the evict margin): the slot is sticky, no handover.
        sync.record(player: me, vehicles: [car(1, -10), car(2, -20), car(3, -15), car(4, -200)], dt: 1.0 / 60)
        #expect(sync.isDetailed(VehicleID(3)) == false && sync.isDetailed(VehicleID(2)) == true)
        // Car 3 comes clearly past the margin: it takes the slot, car 2 drops back to the merged model.
        sync.record(player: me, vehicles: [car(1, -10), car(2, -20), car(3, -5), car(4, -200)], dt: 1.0 / 60)
        #expect(sync.isDetailed(VehicleID(3)) == true && sync.isDetailed(VehicleID(2)) == false)
        #expect(sync.detailedTrafficCount == VehicleLook.maxDetailedTraffic)
        // Far cars never go detailed even with no one else near.
        sync.record(player: me, vehicles: [car(4, -200)], dt: 1.0 / 60)
        #expect(sync.isDetailed(VehicleID(4)) == false)
    }

    @Test("two cars that alternate nearest every tick do not swap models back and forth")
    func noThrashing() async throws {
        let sync = VehicleSync(models: try await SceneModels.load())
        let me = state(0, kind: .player(CarID("nippy")))
        func car(_ id: UInt32, _ z: Double) -> VehicleState { state(id, kind: .traffic(type: "estate"), at: [0, 0, z]) }
        // Three cars: 1 and 2 take the two slots; 3 sits at 20 m and its distance crosses theirs, then stays far enough
        // not to win a slot by a clear margin. Cars 1 and 2 alternate nearest every tick.
        var swaps = 0
        var last: [UInt32: Bool] = [:]
        for tick in 0..<120 {
            let a = tick % 2 == 0 ? -10.0 : -12.0
            let b = tick % 2 == 0 ? -12.0 : -10.0
            sync.record(player: me, vehicles: [car(1, a), car(2, b), car(3, -15)], dt: 1.0 / 60)
            for id in [UInt32(1), 2, 3] {
                let now = sync.isDetailed(VehicleID(id)) ?? false
                if let before = last[id], before != now { swaps += 1 }
                last[id] = now
            }
        }
        #expect(swaps <= 1, "swaps \(swaps)")
        #expect(sync.detailedTrafficCount == VehicleLook.maxDetailedTraffic)
    }

    @Test("the worst-case draw estimate stays under 150 with the detailed player and nearest traffic")
    func drawBudget() async throws {
        let models = try await SceneModels.load()
        // The busiest preset with every vehicle merged, from the same estimate as RunSessionTests.charlieBrownsBudget.
        let busiestMerged = try presetDrawEstimates(models: models).max() ?? 0
        #expect(busiestMerged > 0)
        let worstDetailed = SceneModels.vehicleAssets.map { models.detailedPartCounts[$0] ?? 0 }.max() ?? 0
        let extra = (1 + VehicleLook.maxDetailedTraffic) * (worstDetailed - 1)
        #expect(busiestMerged + extra < 150, "\(busiestMerged) + \(extra)")
    }
}
