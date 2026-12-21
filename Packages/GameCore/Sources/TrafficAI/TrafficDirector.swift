// Owner: gameplay-engineer. GDD 4.3 Traffic (R-TRF-1...7), data/tuning/traffic.json.
import CoreContracts

/// Traffic AI: spawns, drives, changes lanes, reacts to contact and despawns traffic.
///
/// Traffic lives on the road the player is on and the opposing carriageway beside it (no traffic on side roads, R-SIDE-3). All randomness comes from
/// the `rng` passed to `step`, drawn in a fixed order, so one seed always gives the same vehicle list.
///
/// Both carriageways (R-TRF-1...3 on the opposing road too) and signals (R-TRF-4) are modelled. Not modelled:
/// horns, pulling over for sirens, parked cars (`reactions`, `parkedCarsOnSideRoads` are not in GDD 4.3).
public struct TrafficDirector: TrafficModel {
    public internal(set) var vehicles: [VehicleState] = []

    struct Config: Sendable {
        var tuning: TrafficTuning
        var mphToMps: Double
        var tags: TrafficRoadTags
        var sizes: [String: Vec3]
        /// Mix entries sorted by name, so a draw means the same type on every run (dictionary order is not stable).
        var mix: [(type: String, weight: Double)]
    }

    var config: Config?
    var cars: [TrafficCar] = []
    var obstacles: [TrafficObstacle] = []
    var newSpeeds: [Double] = []
    var scratch: [TrafficFollowTarget] = []
    var roadSlots: [RoadID] = []
    /// Scratch indices sorted by distance, where each one sits in that order, and the longest half-length.
    var order: [Int] = []
    var rank: [Int] = []
    var maxHalfLength = 0.0
    /// Roads traffic lives on this tick, each with where the player is alongside (`TrafficDirector+Opposing`).
    var frames: [SpawnFrame] = []
    var opposingAnchors: [OpposingAnchor] = []
    /// Lane-width sum per road slot (nil = not measured yet).
    var laneWidthSums: [Double?] = []
    var tickCounter: UInt64 = 0
    /// Per road slot, per lane: where the lane carries on (`TrafficDirector+Perception`). Filled once per road.
    var joints: [[JointLink]] = []
    var jointsReady: [Bool] = []

    /// A director with no tuning: it never spawns. The simulation must use `init(tuning:...)`.
    public init() {}

    /// - Parameters:
    ///   - mphToMps: `world.json: mphToMps`.
    ///   - tags: road classes and bus routes of the loaded sections.
    /// - Throws: `DataError` if the tuning is unusable or a `mix` type has no size.
    public init(tuning: TrafficTuning, mphToMps: Double, tags: TrafficRoadTags = TrafficRoadTags()) throws {
        try tuning.validate()
        guard mphToMps > 0 else { throw DataError.invalid(file: TrafficTuning.fileName, reason: "mphToMps must be positive") }
        var sizes: [String: Vec3] = [:]
        for type in tuning.mix.keys {
            guard let box = tuning.sizesMetres?[type] else {
                throw DataError.invalid(file: TrafficTuning.fileName, reason: "no size for traffic type \(type)")
            }
            guard box.count == 3, box.allSatisfy({ $0 > 0 }) else {
                throw DataError.invalid(file: TrafficTuning.fileName, reason: "sizesMetres.\(type) must be 3 positive numbers")
            }
            sizes[type] = Vec3(box[0], box[1], box[2])
        }
        let mix = tuning.mix.sorted { $0.key < $1.key }.map { (type: $0.key, weight: $0.value) }
        config = Config(tuning: tuning, mphToMps: mphToMps, tags: tags, sizes: sizes, mix: mix)
        cars.reserveCapacity(tuning.maxActiveVehicles)
        vehicles.reserveCapacity(tuning.maxActiveVehicles)
        newSpeeds.reserveCapacity(tuning.maxActiveVehicles)
        scratch.reserveCapacity(tuning.maxActiveVehicles + 8)
    }

    public mutating func step(_ world: WorldTick, police: [VehicleState], ids: inout VehicleIDAllocator,
                              rng: inout SeededGenerator) -> [GameEvent] {
        guard let config else { return [] }
        var events: [GameEvent] = []
        let dt = world.dt
        gatherObstacles(world, police: police, config: config)
        ensureJoints(world)
        let player = obstacles.first(where: \.isPlayer)
        updateFrames(world, config: config, player: player)

        updateSpeeds(world, config: config, dt: dt)
        move(world, config: config, dt: dt)
        despawn(world, config: config, events: &events)
        ensureJoints(world)
        for k in frames.indices { spawn(world, config: config, frame: frames[k], ids: &ids, rng: &rng, events: &events) }
        ensureJoints(world)
        moveOutOfEndingLanes(world, config: config)
        decideLaneChanges(world, config: config, dt: dt, rng: &rng)
        publish(world, config: config)
        return events
    }

    public mutating func applyContact(vehicle: VehicleID, relativeSpeedMps: Double) {
        guard let config, let i = cars.firstIndex(where: { $0.state.id == vehicle }) else { return }
        guard relativeSpeedMps > config.tuning.afterContact.trafficSpinsOnContactAboveMps else { return }
        cars[i].spinSecondsLeft = config.tuning.afterContact.trafficRecoverSeconds
        cars[i].phase = .idle
        cars[i].state.indicator = .hazard
        cars[i].state.spinning = true
        vehicles = cars.map(\.state)
    }
}

extension TrafficDirector {
    /// A stable small integer for `road` (first seen = 0), so hot loops compare ints, not strings.
    mutating func slotOf(_ road: RoadID) -> Int {
        if let i = roadSlots.firstIndex(of: road) { return i }
        roadSlots.append(road)
        return roadSlots.count - 1
    }
}
