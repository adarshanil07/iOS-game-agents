// Owner: gameplay-engineer (T-103). Kerb strikes and verge or gravel use cost points and the clean stretch (GDD 12.1.2
// R-DRV-M2-11, 4.4). Grip and drag themselves are physics (`cars.json: handling.surfaces`).
import CoreContracts

/// Penalty numbers. Proposed for `scoring.json: surfacePenaltiesM2`; `.standard` is used until the designer adds them.
public struct SurfacePenaltyRules: Decodable, Sendable, Equatable {
    /// Points lost per wheel that strikes a kerb.
    public var kerbStrikePoints: Double
    /// Points lost per second while any wheel is on a verge or gravel.
    public var offRoadPointsPerSecond: Double

    public static let standard = SurfacePenaltyRules(kerbStrikePoints: 20, offRoadPointsPerSecond: 10)
}

extension Simulation {
    /// Emits `kerbStrike` per wheel that reached a kerb this tick and applies the penalties. Returns true when the car
    /// struck a kerb or is off the road, which the clean stretch treats like a contact.
    mutating func stepSurfaces(events: inout [GameEvent]) -> Bool {
        guard let dyn = state.player.dynamics else { return false }
        let rules = tuning.scoringRules.surfacePenalties
        let fl = dyn.wheelSurfaces?.frontLeft ?? dyn.surfaceFront, fr = dyn.wheelSurfaces?.frontRight ?? dyn.surfaceFront
        let rl = dyn.wheelSurfaces?.rearLeft ?? dyn.surfaceRear, rr = dyn.wheelSurfaces?.rearRight ?? dyn.surfaceRear
        let wheels: [(GameEvent.KerbStrike.Wheel, RoadSurfaceKind, Double, Double)] = [
            (.frontLeft, fl, 0.3, -0.42), (.frontRight, fr, 0.3, 0.42), (.rearLeft, rl, -0.3, -0.42), (.rearRight, rr, -0.3, 0.42)]
        var mask: UInt8 = 0
        var struck = 0
        let car = state.player
        let f = DMath.forward(yaw: car.pose.yaw), r = DMath.right(yaw: car.pose.yaw)
        for (index, wheel) in wheels.enumerated() where wheel.1 == .kerb {
            mask |= 1 << UInt8(index)
            guard scorer.kerbWheelMask & (1 << UInt8(index)) == 0 else { continue }
            struck += 1
            let along = car.size.x * wheel.2, across = car.size.y * wheel.3
            let at = Vec3(car.pose.position.x + f.x * along + r.x * across, car.pose.position.y,
                          car.pose.position.z + f.y * along + r.y * across)
            events.append(.kerbStrike(.init(wheel: wheel.0, speedMps: abs(car.speedMps), verticalKickMps: max(0, dyn.verticalMps),
                                            position: at)))
        }
        scorer.kerbWheelMask = mask
        let offRoad = wheels.contains { $0.1 == .verge || $0.1 == .gravel }
        var loss = Double(struck) * rules.kerbStrikePoints
        if offRoad { loss += rules.offRoadPointsPerSecond * tickRate.dt }
        if loss > 0 { scorer.total = max(0, scorer.total - loss) }
        return struck > 0 || offRoad
    }
}
