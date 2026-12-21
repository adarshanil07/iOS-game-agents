// Owner: gameplay-engineer (T-103). Kerb strikes and verge or gravel use cost points and the clean stretch (GDD 12.1.2
// R-DRV-M2-11, 4.4). Grip and drag themselves are physics (`cars.json: handling.surfaces`).
import CoreContracts

/// Penalty numbers from `scoring.json: surfacePenaltiesM2` (GDD 12.5.1).
public struct SurfacePenaltyRules: Decodable, Sendable, Equatable {
    /// Points lost per wheel that strikes a kerb.
    public var kerbStrikePoints: Double
    /// Points lost per second while any wheel is on a verge or gravel.
    public var offRoadPointsPerSecond: Double
}

extension Simulation {
    /// Emits `kerbStrike` per wheel that reached a kerb this tick and applies the penalties. Returns true when the car
    /// struck a kerb or is off the road, which the clean stretch treats like a contact.
    mutating func stepSurfaces(events: inout [GameEvent]) -> Bool {
        guard let dyn = state.player.dynamics else { return false }
        let rules = tuning.scoringRules.surfacePenalties
        // Wheel positions as the physics probes them (`SurfaceProbe`): axle distances and half track from the car's handling.
        let handling = driver.stats.handling
        let car = state.player
        let half = car.size.y * handling.surfaceProbeHalfTrackFraction
        let f = DMath.forward(yaw: car.pose.yaw), r = DMath.right(yaw: car.pose.yaw)
        var mask: UInt8 = 0
        var struck = 0
        var offRoad = false
        for index in 0..<4 {                                // FL FR RL RR
            let front = index < 2, left = index % 2 == 0
            let kind = wheelSurface(index, dyn)
            if kind == .verge || kind == .gravel { offRoad = true }
            guard kind == .kerb else { continue }
            mask |= 1 << UInt8(index)
            guard scorer.kerbWheelMask & (1 << UInt8(index)) == 0 else { continue }
            struck += 1
            let along = front ? handling.distFront : -handling.distRear, across = left ? -half : half
            let at = Vec3(car.pose.position.x + f.x * along + r.x * across, car.pose.position.y,
                          car.pose.position.z + f.y * along + r.y * across)
            let wheel: GameEvent.KerbStrike.Wheel = switch index { case 0: .frontLeft; case 1: .frontRight; case 2: .rearLeft; default: .rearRight }
            events.append(.kerbStrike(.init(wheel: wheel, speedMps: abs(car.speedMps), verticalKickMps: max(0, dyn.verticalMps),
                                            position: at)))
        }
        scorer.kerbWheelMask = mask
        var loss = Double(struck) * rules.kerbStrikePoints
        if offRoad { loss += rules.offRoadPointsPerSecond * tickRate.dt }
        if loss > 0 { scorer.total = max(0, scorer.total - loss) }
        return struck > 0 || offRoad
    }

    private func wheelSurface(_ index: Int, _ dyn: VehicleDynamicsState) -> RoadSurfaceKind {
        switch index {
        case 0: dyn.wheelSurfaces?.frontLeft ?? dyn.surfaceFront
        case 1: dyn.wheelSurfaces?.frontRight ?? dyn.surfaceFront
        case 2: dyn.wheelSurfaces?.rearLeft ?? dyn.surfaceRear
        default: dyn.wheelSurfaces?.rearRight ?? dyn.surfaceRear
        }
    }
}
