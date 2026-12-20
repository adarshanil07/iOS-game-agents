// Owner: gameplay-engineer. Internal per-vehicle simulation state for TrafficDirector.
import CoreContracts

/// One traffic vehicle: the public `VehicleState` plus the road-following state the model needs.
struct TrafficCar: Sendable {
    enum Phase: Sendable {
        case idle
        /// Indicator is on; the move starts when `secondsLeft` reaches 0 (R-TRF-5).
        case indicating(target: Int, secondsLeft: Double)
        /// Moving sideways; `progress` goes 0...1 over `laneChange.durationSeconds`.
        case changing(target: Int, progress: Double)
    }

    var state: VehicleState
    var road: RoadID
    /// Small integer standing for `road` (`TrafficDirector.slotOf`), so hot loops compare ints, not strings.
    var roadSlot: Int = 0
    var lane: Int
    /// Metres from the road start to the vehicle centre.
    var distance: Double
    /// Signed fraction of the limit speed, drawn once at spawn (`perVehicleSpeedJitterFraction`).
    var jitter: Double
    var phase: Phase = .idle
    /// Seconds of spin left after a hard contact (R-TRF-6); 0 = driving normally.
    var spinSecondsLeft: Double = 0
    /// Signal at the end of the car's lane and its stop line, looked up when the car joins a road or lane (R-TRF-4).
    var stopSignal: SignalID?
    var stopLineDistance: Double = 0
    /// Where `stopSignal` was last found in `WorldTick.signals`; checked before use, so a reordered list only costs a rescan.
    var signalIndex: Int = -1

    /// The car's lane stops at the end of its road because another lane takes the same successor (`TrafficDirector+Joints`).
    var laneEnds = false
    /// Neighbouring lane that carries on, to move into before the end when `laneEnds`.
    var escapeLane: Int?
    /// Seconds the car has stood still at the end of an ending lane waiting for room (`TrafficDirector+Joints`).
    var heldSeconds = 0.0
    /// Held for longer than a lane change takes: the car may now move over by the stopping-room rule, and traffic in the lane it wants makes room.
    var waitedLong = false
    /// Sideways distance (right of the lane centre, metres) left over from the last road joint, eased out as `joinProgress` goes 0...1
    /// over `joinSeconds`, so a joint never moves a car sideways in one step.
    var joinOffset = 0.0
    var joinProgress = 1.0
    var joinSeconds = 1.0

    /// The road ends in nothing: the car drives on in a straight line past the end until it is out of the player's view.
    var pastDeadEnd = false

    var isEasing: Bool { joinProgress < 1 }
    var length: Double { state.size.x }
    var isSpinning: Bool { spinSecondsLeft > 0 }

    /// The lane being moved into, once the move has started.
    var movingTarget: Int? {
        if case .changing(let target, _) = phase { return target }
        return nil
    }

    /// The lane a car that has waited long is asking for room in.
    var yieldTarget: Int? {
        if waitedLong, case .indicating(let target, _) = phase { return target }
        return nil
    }

    func occupies(_ laneIndex: Int) -> Bool { lane == laneIndex || movingTarget == laneIndex }
}

/// The player or a police car, as seen by traffic: where it is on the road and how much lane it takes.
struct TrafficObstacle: Sendable {
    var road: RoadID
    var roadSlot: Int
    var lane: Int
    /// Second lane covered when the body straddles a lane line.
    var otherLane: Int?
    var distance: Double
    var length: Double
    var speed: Double
    var isPlayer: Bool
    /// Metres right of the lane centre, and half the body width.
    var lateral = 0.0
    var halfWidth = 0.9

    func occupies(_ laneIndex: Int) -> Bool { lane == laneIndex || otherLane == laneIndex }
}

/// What `leader(of:in:)` needs to know about one potential leader, laid out flat for the per-tick loop.
struct TrafficFollowTarget: Sendable {
    var id: VehicleID
    var slot: Int
    /// Lane occupied now and lane being moved into (equal when not changing).
    var lanes: (Int, Int)
    var distance: Double
    var length: Double
    var speed: Double
    /// Where a free-steering vehicle lies on the next road if it keeps straight on (`TrafficDirector.projection`).
    var proj: (slot: Int, a: Int, b: Int)?
}
