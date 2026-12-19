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
    }

    public struct Following: Decodable, Sendable {
        public var timeHeadwaySeconds: Double
        public var minGapMetres: Double
        public var comfortableBrakeMps2: Double
        public var maxBrakeMps2: Double
    }

    public struct AfterContact: Decodable, Sendable {
        public var trafficSpinsOnContactAboveMps: Double
        public var trafficRecoverSeconds: Double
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
    /// Optional per-type bounding boxes `[length, width, height]` in metres. Types missing here fall back to
    /// `TrafficSizes.placeholder` until the designer adds them to `traffic.json`.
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
        guard laneChange.durationSeconds > 0 else { throw fail("laneChange.durationSeconds must be positive") }
        guard densityVehiclesPerLaneKm.values.allSatisfy({ $0 >= 0 }) else { throw fail("negative density") }
    }
}

/// What the road query cannot tell traffic: each road's class (for density) and which roads are bus routes
/// (`RoadData.isBusRoute`). The simulation builds this from the loaded route sections.
public struct TrafficRoadTags: Sendable {
    public var classByRoad: [RoadID: RoadClass]
    public var busRoutes: Set<RoadID>
    /// Used for roads missing from `classByRoad`.
    public var fallbackClass: RoadClass

    public init(classByRoad: [RoadID: RoadClass] = [:], busRoutes: Set<RoadID> = [], fallbackClass: RoadClass = .primary) {
        self.classByRoad = classByRoad; self.busRoutes = busRoutes; self.fallbackClass = fallbackClass
    }

    /// Tags built from the loaded route sections' roads.
    public init(roads: [RoadData], fallbackClass: RoadClass = .primary) {
        self.init(classByRoad: Dictionary(roads.map { ($0.id, $0.roadClass) }, uniquingKeysWith: { first, _ in first }),
                  busRoutes: Set(roads.filter(\.isBusRoute).map(\.id)), fallbackClass: fallbackClass)
    }

    func roadClass(_ road: RoadID) -> RoadClass { classByRoad[road] ?? fallbackClass }
}

/// Placeholder bounding boxes (length, width, height) for the nine `mix` types, used only when
/// `traffic.json: sizesMetres` does not give one. Real values belong in the tuning file (reported to producer).
enum TrafficSizes {
    static let placeholder: [String: Vec3] = [
        "hatchback": Vec3(4.0, 1.8, 1.5), "saloon": Vec3(4.7, 1.82, 1.45), "estate": Vec3(4.8, 1.83, 1.5),
        "suv": Vec3(4.5, 1.9, 1.7), "smallVan": Vec3(4.4, 1.8, 1.85), "deliveryVan": Vec3(5.9, 2.05, 2.5),
        "blackCab": Vec3(4.6, 1.95, 1.85), "bus": Vec3(11.2, 2.55, 4.4), "lorry": Vec3(10.0, 2.5, 3.5),
    ]
}
