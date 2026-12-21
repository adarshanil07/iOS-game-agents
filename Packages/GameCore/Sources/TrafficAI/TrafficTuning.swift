// Owner: gameplay-engineer. GDD 4.3 (R-TRF-1...7).
import CoreContracts

/// `data/tuning/traffic.json`. Field names match the JSON keys; unknown keys (designer notes, `reactions`,
/// `parkedCarsOnSideRoads`) are ignored until a task needs them.
public struct TrafficTuning: TuningFile {
    public static let fileName = "traffic.json"

    public struct LaneChange: Decodable, Sendable {
        public var chancePer10Seconds: Double
        public var indicatorBeforeSeconds: Double
        public var durationSeconds: Double
        public var minGapAheadMetres: Double
        public var minGapBehindMetres: Double
        public var neverIntoPlayerWithinMetres: Double
        /// 0...1 progress at which the reported lane switches to the target lane (R-TRF-10).
        public var laneOwnershipThreshold: Double
    }

    public struct Following: Decodable, Sendable {
        public var timeHeadwaySeconds: Double
        public var minGapMetres: Double
        /// Largest speed-up towards the desired speed, m/s^2 (R-TRF-9).
        public var accelMps2: Double
        public var comfortableBrakeMps2: Double
        public var maxBrakeMps2: Double
        /// Seconds a human takes to start braking when a car pulls out in front; traffic leaves room for it (player only).
        public var playerReactionSeconds: Double
    }

    public struct AfterContact: Decodable, Sendable {
        public var trafficSpinsOnContactAboveMps: Double
        public var trafficRecoverSeconds: Double
    }

    /// The `flowM2` block; only the keys traffic reads are decoded.
    public struct FlowM2: Decodable, Sendable {
        /// 0...1 share of an ending lane's drop zone (measured back from the lane end) in which a new car is placed in the continuing lane.
        public var deadLaneSpawnFraction: Double
    }

    /// Vehicles per lane-km, keyed by `RoadClass` raw value (motorway, trunk, primary, slip).
    public var densityVehiclesPerLaneKm: [String: Double]
    public var maxActiveVehicles: Int
    public var spawnAheadMinMetres: Double
    public var spawnAheadMaxMetres: Double
    public var spawnBehindMetres: Double
    public var despawnBehindMetres: Double
    public var spawnOutOfPlayerViewOnly: Bool
    public var mix: [String: Double]
    public var busOnlyOnBusRoutes: Bool
    public var laneSpeedFactorOfLimit: [Double]
    public var perVehicleSpeedJitterFraction: Double
    public var laneChange: LaneChange
    public var following: Following
    public var afterContact: AfterContact
    public var flowM2: FlowM2
    /// Bounding box `[length, width, height]` in metres per `mix` type (R-TRF-8). Every mix type needs one.
    public var sizesMetres: [String: [Double]]?

    /// Fails closed on values that would make the model silently do nothing or divide by zero.
    func validate() throws {
        func fail(_ reason: String) -> DataError { .invalid(file: Self.fileName, reason: reason) }
        guard maxActiveVehicles >= 0 else { throw fail("maxActiveVehicles < 0") }
        guard spawnAheadMinMetres >= 0, spawnAheadMaxMetres >= spawnAheadMinMetres else { throw fail("bad spawnAhead range") }
        guard spawnBehindMetres >= 0, despawnBehindMetres >= spawnBehindMetres else { throw fail("despawnBehindMetres < spawnBehindMetres") }
        guard !laneSpeedFactorOfLimit.isEmpty else { throw fail("laneSpeedFactorOfLimit is empty") }
        guard !mix.isEmpty, mix.values.allSatisfy({ $0 >= 0 }), mix.values.reduce(0, +) > 0 else { throw fail("mix has no weight") }
        guard following.timeHeadwaySeconds > 0, following.comfortableBrakeMps2 > 0, following.maxBrakeMps2 > 0 else {
            throw fail("following values must be positive")
        }
        guard following.playerReactionSeconds >= 0 else { throw fail("following.playerReactionSeconds must not be negative") }
        guard following.accelMps2 > 0 else { throw fail("following.accelMps2 must be positive") }
        guard (0...1).contains(laneChange.laneOwnershipThreshold) else { throw fail("laneChange.laneOwnershipThreshold must be 0...1") }
        guard laneChange.durationSeconds > 0 else { throw fail("laneChange.durationSeconds must be positive") }
        guard (0...1).contains(flowM2.deadLaneSpawnFraction) else { throw fail("flowM2.deadLaneSpawnFraction must be 0...1") }
        guard densityVehiclesPerLaneKm.values.allSatisfy({ $0 >= 0 }) else { throw fail("negative density") }
    }
}

/// What the road query cannot tell traffic: each road's class (for density) and which roads are bus routes
/// (`RoadData.isBusRoute`). The simulation builds this from the loaded route sections.
public struct TrafficRoadTags: Sendable {
    public var classByRoad: [RoadID: RoadClass]
    public var busRoutes: Set<RoadID>
    /// Opposite-carriageway roads beside each route road (`RoadGraph.opposingRoads(of:)`); the simulation passes it in.
    /// Empty = traffic only on the player's carriageway.
    public var opposing: [RoadID: [RoadID]]
    /// Used for roads missing from `classByRoad`.
    public var fallbackClass: RoadClass

    public init(classByRoad: [RoadID: RoadClass] = [:], busRoutes: Set<RoadID> = [],
                opposing: [RoadID: [RoadID]] = [:], fallbackClass: RoadClass = .primary) {
        self.classByRoad = classByRoad; self.busRoutes = busRoutes; self.opposing = opposing; self.fallbackClass = fallbackClass
    }

    /// Tags built from the loaded route sections' roads.
    public init(roads: [RoadData], opposing: [RoadID: [RoadID]] = [:], fallbackClass: RoadClass = .primary) {
        self.init(classByRoad: Dictionary(roads.map { ($0.id, $0.roadClass) }, uniquingKeysWith: { first, _ in first }),
                  busRoutes: Set(roads.filter(\.isBusRoute).map(\.id)), opposing: opposing, fallbackClass: fallbackClass)
    }

    func roadClass(_ road: RoadID) -> RoadClass { classByRoad[road] ?? fallbackClass }
}
