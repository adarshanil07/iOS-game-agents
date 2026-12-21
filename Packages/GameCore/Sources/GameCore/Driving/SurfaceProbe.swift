// Owner: gameplay-engineer (T-095). What each wheel is on: grip and drag from `SurfaceTuning`, kerb strikes.
import CoreContracts

/// Samples `RoadQuerying.surface(at:)` under the four wheels once per tick.
struct SurfaceProbe: Sendable {
    let tuning: SurfaceTuning
    private var wasOnKerb = false

    init(_ tuning: SurfaceTuning) { self.tuning = tuning }

    mutating func sample(_ car: VehicleState, handling p: HandlingParams, road: any RoadQuerying) -> WheelEnvironment {
        let f = DMath.forward(yaw: car.pose.yaw)
        let r = DMath.right(yaw: car.pose.yaw)
        let half = car.size.y * p.surfaceProbeHalfTrackFraction
        let c = car.pose.position
        func kind(_ along: Double, _ across: Double) -> RoadSurfaceKind {
            let point = Vec3(c.x + f.x * along + r.x * across, c.y, c.z + f.y * along + r.y * across)
            return road.surface(at: point)?.kind ?? .asphalt
        }
        let fl = kind(p.distFront, -half), fr = kind(p.distFront, half)
        let rl = kind(-p.distRear, -half), rr = kind(-p.distRear, half)
        func entry(_ k: RoadSurfaceKind) -> SurfaceTuning.Entry { tuning.entry(for: k) }
        func lower(_ a: RoadSurfaceKind, _ b: RoadSurfaceKind) -> RoadSurfaceKind {
            entry(a).grip <= entry(b).grip ? a : b
        }
        var env = WheelEnvironment()
        env.gripFront = (entry(fl).grip + entry(fr).grip) / 2
        env.gripRear = (entry(rl).grip + entry(rr).grip) / 2
        env.dragMps2 = (entry(fl).dragMps2 + entry(fr).dragMps2 + entry(rl).dragMps2 + entry(rr).dragMps2) / 4
        env.surfaceFront = lower(fl, fr)
        env.surfaceRear = lower(rl, rr)
        if fl != fr || rl != rr {
            env.wheels = .init(frontLeft: fl, frontRight: fr, rearLeft: rl, rearRight: rr)
        }
        let onKerb = fl == .kerb || fr == .kerb || rl == .kerb || rr == .kerb
        if onKerb, !wasOnKerb {
            env.kerbStrike = true
            env.kerbKickMps = tuning.kerbStrikeKickMps * min(1.5, max(0.3, abs(car.speedMps) / 20))
        }
        wasOnKerb = onKerb
        return env
    }

    mutating func reset() { wasOnKerb = false }
}
