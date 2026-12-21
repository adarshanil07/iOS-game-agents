// Owner: map-data task (gameplay-engineer). Reads the designer's level file for one section, and the
// tuning numbers the builder needs. Only the fields the pipeline uses are decoded.
import CoreContracts
import Foundation

public struct LevelFile: Decodable, Sendable {
    public var id: String
    public var osmRef: String
    public var sections: [LevelSection]

    public func section(_ id: String) throws -> LevelSection {
        guard let found = sections.first(where: { $0.id == id }) else { throw PipelineError.missing("section \(id) in level file") }
        return found
    }
}

public struct LevelSection: Decodable, Sendable {
    public struct Point: Decodable, Sendable {
        public var lat: Double
        public var lon: Double
        public var verified: Bool
        public var geo: GeoPoint { GeoPoint(lat: lat, lon: lon) }
    }
    public struct Bounds: Decodable, Sendable { public var south: Double; public var west: Double; public var north: Double; public var east: Double }
    public struct Camera: Decodable, Sendable {
        public var id: String
        public var type: String
        public var source: String
        public var illustrative: Bool
        public var scope: String
        public var osmNode: Int64?
        /// The OSM way the camera node sits on, and the carriageway it enforces (T-021 level data).
        public var osmWay: Int64?
        public var carriageway: String?
        /// False: the camera enforces another carriageway, never the player's route (rule 8, D-P08).
        public var enforcesPlayerRoute: Bool?
        public var lat: Double?
        public var lon: Double?
        public var limitMph: Int?
        public var facing: String?
        public var verified: Bool
    }
    /// A design spot for the parked mobile speed-camera van; runtime picks one per run (mobileVanRules).
    public struct VanCandidate: Decodable, Sendable {
        public var id: String
        public var runtimeCameraType: String
        public var source: String
        public var illustrative: Bool
        public var carriageway: String
        public var enforcesPlayerRoute: Bool
        public var atM: Double
        public var side: String
        public var limitMph: Int
    }
    public struct Shop: Decodable, Sendable {
        public var slotId: String
        public var spinOffId: String
        public var type: String
        public var lat: Double
        public var lon: Double
    }

    /// GDD 12.4 item 1: lane count of each stretch of the route (optional so older files and fixtures still decode).
    public struct Stretch: Decodable, Sendable { public var fromM: Double; public var toM: Double; public var osmWays: [Int64]; public var lanes: Int; public var layer: Int }
    /// Slips (merges and exits) with their OSM way.
    public struct SlipRef: Decodable, Sendable { public var atM: Double; public var osmWay: Int64? }
    public var lanesByStretch: [Stretch]?
    public var merges: [SlipRef]?
    public var exits: [SlipRef]?
    /// "layer0", "layer1", "layer2" -> free text lines naming OSM way ids.
    public var flyovers: [String: FlyoverEntry]?
    public enum FlyoverEntry: Decodable, Sendable {
        case lines([String]), other
        public init(from decoder: any Decoder) throws {
            if let c = try? decoder.singleValueContainer(), let l = try? c.decode([String].self) { self = .lines(l) } else { self = .other }
        }
        var ways: [Int64] {
            guard case .lines(let l) = self else { return [] }
            return l.flatMap { line in line.split { !$0.isNumber }.compactMap { Int64($0) }.filter { $0 > 999_999 } }
        }
    }
    public var id: String
    public var name: String
    public var scope: String
    public var start: Point
    public var finish: Point
    public var lanesVerified: Bool?
    public var trafficSeed: Int
    public var boundsLatLon: Bounds
    public var cameras: [Camera]
    /// Absent in older level files and test fixtures; the order is part of the contract (never reorder).
    public var mobileVanCandidates: [VanCandidate]?
    public var shops: [Shop]
}

/// Tuning numbers the pipeline reads straight from `data/tuning` (never typed into code).
public struct BuildTuning: Sendable {
    public var drivableLengthMetres: Double
    public var minDrivableLengthMetres: Double
    public var blockKinds: [String]
    public var sceneryBeyondBlockMetres: Double
    public var defaultLaneWidth: Double
    /// world.json laneDropTaperMetres: length of the start taper where a road has fewer lanes than the one before it.
    public var laneDropTaperMetres: Double
    public var defaultSlipLaneWidth: Double
    public var signalGreen: Double
    public var signalCycle: Double
    /// enforcement.json mobileVan.verge.lateralOffsetOutsideEdgeLineMetres: how far outside the road edge a van parks.
    public var vanVergeOffset: Double

    private struct World: Decodable {
        struct Side: Decodable { var drivableLengthMetres: Double; var minDrivableLengthMetres: Double; var blockKinds: [String]; var sceneryBeyondBlockMetres: Double }
        var defaultLaneWidthMetres: Double
        var laneDropTaperMetres: Double
        var defaultSlipLaneWidthMetres: Double
        var sideRoads: Side
    }
    private struct Enforcement: Decodable {
        struct Signals: Decodable { var greenSeconds: Double; var amberSeconds: Double; var redSeconds: Double; var redAmberSeconds: Double }
        struct Van: Decodable { struct Verge: Decodable { var lateralOffsetOutsideEdgeLineMetres: Double }; var verge: Verge }
        var signals: Signals
        var mobileVan: Van
    }

    public init(world: Data, enforcement: Data) throws {
        let w = try JSONDecoder().decode(World.self, from: world)
        let e = try JSONDecoder().decode(Enforcement.self, from: enforcement)
        drivableLengthMetres = w.sideRoads.drivableLengthMetres
        minDrivableLengthMetres = w.sideRoads.minDrivableLengthMetres
        blockKinds = w.sideRoads.blockKinds
        sceneryBeyondBlockMetres = w.sideRoads.sceneryBeyondBlockMetres
        defaultLaneWidth = w.defaultLaneWidthMetres
        laneDropTaperMetres = w.laneDropTaperMetres
        defaultSlipLaneWidth = w.defaultSlipLaneWidthMetres
        signalGreen = e.signals.greenSeconds
        signalCycle = e.signals.greenSeconds + e.signals.amberSeconds + e.signals.redSeconds + e.signals.redAmberSeconds
        vanVergeOffset = e.mobileVan.verge.lateralOffsetOutsideEdgeLineMetres
        guard !blockKinds.isEmpty else { throw PipelineError.missing("world.json sideRoads.blockKinds is empty") }
    }

    public static func load(tuningDirectory: URL) throws -> BuildTuning {
        try BuildTuning(world: Data(contentsOf: tuningDirectory.appending(path: "world.json")),
                        enforcement: Data(contentsOf: tuningDirectory.appending(path: "enforcement.json")))
    }
}

public enum PipelineError: Error, CustomStringConvertible, Equatable {
    case missing(String)
    case fetchFailed(String)
    case build(String)
    public var description: String {
        switch self {
        case .missing(let s): "missing: \(s)"
        case .fetchFailed(let s): "fetch failed: \(s)"
        case .build(let s): "build failed: \(s)"
        }
    }
}

/// Constants that are a modelling choice of the converter, not gameplay balance. Gameplay numbers (lane widths,
/// side-road lengths, signal plans) come from `BuildTuning`.
enum Defaults {
    static let storeyMetres = 3.2             // ARCHITECTURE §8: height = levels x 3.2 m
    static let defaultLevels = 2.0            // untagged building: two storeys
    static let layerHeightMetres = 7.0        // deck height per OSM layer for flyovers and sunken roads
    static let maxGrade = 0.08                // ramp slope into a flyover or underpass
    static let deckThicknessMetres = 1.5      // flyover deck thickness: under-side = deck height minus this
    static let underpassClearance = -1.5      // under-side of the road above a sunken road, relative to ground
    static let blockSetbackMetres = 6.0       // block placed this far before a junction on a cut side road
    static let minSideRoadMetres = 15.0       // shorter stubs are driveways, not roads
    static let buildingCorridorMetres = 150.0 // buildings kept this near the route and its junctions
    static let shopMaxFromRouteMetres = 450.0
    static let shopMatchMetres = 40.0
    static let cameraMatchMetres = 60.0
    static let vanHeadHeightMetres = 2.0      // roof of a parked delivery-van camera above the road
    static let coverCorridorMetres = 250.0    // flyovers and underpasses kept this near the route
    static let signalMatchMetres = 12.0
    static let opposingMatchMetres = 150.0
    static let finishClampToleranceMetres = 5.0   // a finish clamped to the route end and farther than this is an error
    static let pipelineVersion = "map-pipeline 0.1.0"
    static let attribution = "© OpenStreetMap contributors, ODbL"
}
