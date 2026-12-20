// Owner: gameplay-engineer. Starter from T-003: only the fields the stub Simulation reads.
// Add each file's fields here as tasks need them (names match the JSON keys).
import CoreContracts
import Enforcement
import TrafficAI

/// `data/tuning/world.json`.
public struct WorldTuning: TuningFile {
    public static let fileName = "world.json"
    public struct SimulationBlock: Decodable, Sendable { public var fixedTickHz: Int }
    public struct GameClockBlock: Decodable, Sendable { public var weekday: String; public var time: String }
    public var mapScale: Double
    public var mphToMps: Double
    public var simulation: SimulationBlock
    public var gameClock: GameClockBlock
    public var wrongWay: WrongWay
    public var stuck: Stuck
    public var kerbs: Kerbs
    public var sideRoads: SideRoads
    /// `surfaces`: grip and drag per surface kind (T-093 C5). Missing = `SurfaceTuning()` defaults.
    public var surfaces: SurfaceTuning?

    public struct WrongWay: Decodable, Sendable {
        public var headingErrorDegrees: Double
        public var promptAfterSeconds: Double
        public var autoResetAfterSeconds: Double
    }
    public struct Stuck: Decodable, Sendable {
        public var maxSpeedMps: Double
        public var secondsBeforeResetOffer: Double
    }
    public struct Kerbs: Decodable, Sendable { public var pavementDrivable: Bool }
    public struct SideRoads: Decodable, Sendable {
        public var drivableLengthMetres: Double
        public var minDrivableLengthMetres: Double
    }
}

/// `data/tuning/modes.json`.
public struct ModesTuning: TuningFile {
    public static let fileName = "modes.json"
    public struct Countdown: Decodable, Sendable { public var seconds: Double }
    public var countdown: Countdown
}

/// `data/tuning/cars.json` (only the fields GameCore reads so far).
public struct CarsTuning: TuningFile {
    public static let fileName = "cars.json"
    public struct Car: Decodable, Sendable {
        public var id: CarID
        public var lengthM: Double
        public var widthM: Double
        public var heightM: Double
        public var topSpeedMps: Double
        public var accelMps2: Double
        public var brakeMps2: Double
        public var gripG: Double
        public var steerMaxDegLow: Double
        public var rankedAllowed: Bool
        /// Optional engine braking when no pedal is held. Not in `cars.json` yet: 0 means the car keeps its
        /// speed until braked (producer note in docs/reports/T-023-gameplay-engineer.md).
        public var coastDecelMps2: Double?
        /// Kerb weight (M2 dynamics). Missing = 1400.
        public var massKg: Double?
        /// Body class: a key of `cars.json: handling.classDefaults`. Missing = hatchback.
        public var bodyClass: String?
        /// Bounding box in the `VehicleState.size` order: length, width, height.
        public var size: Vec3 { Vec3(lengthM, widthM, heightM) }

        private enum CodingKeys: String, CodingKey {
            case id, lengthM, widthM, heightM, topSpeedMps, accelMps2, brakeMps2, gripG, steerMaxDegLow, rankedAllowed
            case coastDecelMps2, massKg
            case bodyClass = "class"
        }
    }
    public var cars: [Car]
    /// `cars.json: handling` (T-095). Every key is optional; defaults live in `HandlingTuning`.
    public var handling: HandlingTuning?
    public var contact: Contact
    public var rankedTuning: RankedTuning

    /// `cars.json: contact` (R-DRV-2...4).
    public struct Contact: Decodable, Sendable {
        public var scrapeMaxRelativeSpeedMps: Double
        public var wreckMinRelativeSpeedMps: Double
        public var crashSpeedRetainedFraction: Double
        public var crashSpinSeconds: Double
        public var wreckRespawnDelaySeconds: Double
        public var wreckRespawnSpeedFraction: Double
        /// `impulseM2` (T-095). Missing = `ImpulseTuning()` defaults.
        public var impulseM2: ImpulseTuning?
    }
    /// `cars.json: rankedTuning`: replaces the car's stats in ranked runs.
    public struct RankedTuning: Decodable, Sendable {
        public var topSpeedMps: Double
        public var accelMps2: Double
        public var brakeMps2: Double
        public var gripG: Double
        public var steerMaxDegLow: Double
    }

    public func car(_ id: CarID) throws -> Car {
        guard let car = cars.first(where: { $0.id == id }) else {
            throw DataError.invalid(file: Self.fileName, reason: "no car with id \(id)")
        }
        return car
    }
}

/// `data/tuning/controls.json` (driving physics only; GameUI reads the input parts).
public struct ControlsTuning: TuningFile {
    public static let fileName = "controls.json"
    public struct Reverse: Decodable, Sendable {
        public var holdBrakeWhenStoppedSeconds: Double
        public var maxReverseSpeedMps: Double
    }
    public struct Steering: Decodable, Sendable {
        public var maxSteerDegreesAtStandstill: Double
        public var maxSteerDegreesAtTopSpeed: Double
        public var steerRateDegreesPerSecond: Double
    }
    public var reverse: Reverse
    public var steering: Steering
    /// `steeringM2` (T-095). Missing = `SteeringM2Tuning()` defaults.
    public var steeringM2: SteeringM2Tuning?
    /// `assists`: strength per level (T-093 C4). Missing = `AssistTuning()` defaults.
    public var assists: AssistTuning?
}

/// `data/tuning/scoring.json: penalties` (time penalties for contact and resets).
public struct ScoringTuning: TuningFile {
    public static let fileName = "scoring.json"
    public struct Penalties: Decodable, Sendable {
        public var crashTimePenaltySeconds: Double
        public var wreckTimePenaltySeconds: Double
        public var resetTimePenaltySeconds: Double
    }
    public var penalties: Penalties
}

/// `data/tuning/tutorial.json: firstRun` (the first-launch run).
public struct TutorialTuning: TuningFile {
    public static let fileName = "tutorial.json"
    public struct FirstRun: Decodable, Sendable {
        public var ticketsFineCoins: Bool
        public var trafficDensityFactor: Double
        public var mobileVanCandidateId: String
    }
    public var firstRun: FirstRun
}

/// `data/tuning/view_camera.json` (only what the simulation needs to keep traffic out of view).
public struct ViewTuning: TuningFile {
    public static let fileName = "view_camera.json"
    public struct Chase: Decodable, Sendable { public var verticalFovDegreesAtTopSpeed: Double }
    public var chase: Chase
}

/// Every tuning file GameCore reads, loaded once per run.
public struct CoreTuning: Sendable {
    public var world: WorldTuning
    public var modes: ModesTuning
    public var cars: CarsTuning
    public var controls: ControlsTuning
    public var scoring: ScoringTuning
    public var traffic: TrafficTuning
    public var enforcement: EnforcementTuning
    public var tutorial: TutorialTuning
    public var view: ViewTuning
    /// T-026: full scoring, medal and payout rules (same files as `scoring` and `modes`, more keys).
    public var scoringRules: ScoringRules
    public var modeRules: ModeRules
    public var economy: EconomyTuning
    public var progression: ProgressionTuning

    public init(world: WorldTuning, modes: ModesTuning, cars: CarsTuning, controls: ControlsTuning, scoring: ScoringTuning,
                traffic: TrafficTuning, enforcement: EnforcementTuning, tutorial: TutorialTuning, view: ViewTuning,
                scoringRules: ScoringRules, modeRules: ModeRules, economy: EconomyTuning, progression: ProgressionTuning) {
        self.world = world; self.modes = modes; self.cars = cars; self.controls = controls; self.scoring = scoring
        self.traffic = traffic; self.enforcement = enforcement; self.tutorial = tutorial; self.view = view
        self.scoringRules = scoringRules; self.modeRules = modeRules; self.economy = economy; self.progression = progression
    }

    public static func load(_ loader: TuningLoader) throws -> CoreTuning {
        let tuning = CoreTuning(world: try loader.load(WorldTuning.self), modes: try loader.load(ModesTuning.self),
                   cars: try loader.load(CarsTuning.self), controls: try loader.load(ControlsTuning.self),
                   scoring: try loader.load(ScoringTuning.self), traffic: try loader.load(TrafficTuning.self),
                   enforcement: try loader.load(EnforcementTuning.self), tutorial: try loader.load(TutorialTuning.self),
                   view: try loader.load(ViewTuning.self),
                   scoringRules: try loader.load(ScoringRules.self), modeRules: try loader.load(ModeRules.self),
                   economy: try loader.load(EconomyTuning.self), progression: try loader.load(ProgressionTuning.self))
        try tuning.validatePayoutAndScoring()
        return tuning
    }

    /// Payout and scoring rates must be finite and >= 0, and every physical minimum finite and > 0
    /// (T-026 security S3): a bad number fails the load, never a trap or a free payout later.
    func validatePayoutAndScoring() throws {
        func check(_ file: String, _ values: [(String, Double)], positive: Bool = false) throws {
            for (name, v) in values where !(v.isFinite && (positive ? v > 0 : v >= 0)) {
                throw DataError.invalid(file: file, reason: "\(name) must be finite and \(positive ? "> 0" : ">= 0")")
            }
        }
        let s = scoringRules
        try check(ScoringRules.fileName, [
            ("distancePointsPerMetre", s.distancePointsPerMetre), ("nearMiss.basePoints", s.nearMiss.basePoints),
            ("speedBonus.pointsPerSecond", s.speedBonus.pointsPerSecond),
            ("cleanLicence.distancePointsPerMetre", s.cleanLicence.distancePointsPerMetre),
            ("nearMiss.policeCarMultiplier", s.nearMiss.policeCarMultiplier),
            ("nearMiss.busOrLorryMultiplier", s.nearMiss.busOrLorryMultiplier),
            ("chain.multiplierStep", s.chain.multiplierStep), ("chain.multiplierMax", s.chain.multiplierMax)])
        try check(EconomyTuning.fileName, [("runPayout.coinsPerPoint", economy.runPayout.coinsPerPoint)])
        try check(ProgressionTuning.fileName, [("xp.xpPerPoint", progression.xp.xpPerPoint)])
        try check(ModeRules.fileName, modeRules.saveLimits.minPhysicalSeconds.map { ("minPhysicalSeconds.\($0.key)", $0.value) },
                  positive: true)
        for section in modeRules.medals.timeTrial.keys where modeRules.saveLimits.minPhysicalSeconds[section] == nil {
            throw DataError.invalid(file: ModeRules.fileName, reason: "minPhysicalSeconds is missing section \(section)")
        }
        // T-046: every Time Trial section needs a fixed traffic seed (>= 0); there is no fallback in code.
        for section in modeRules.medals.timeTrial.keys {
            guard let seed = modeRules.seeds?.trafficSeedBySection?[section] else {
                throw DataError.invalid(file: ModeRules.fileName, reason: "seeds.trafficSeedBySection is missing section \(section)")
            }
            guard seed >= 0 else {
                throw DataError.invalid(file: ModeRules.fileName, reason: "seeds.trafficSeedBySection.\(section) must be >= 0")
            }
        }
    }

    public var tickRate: TickRate { TickRate(hz: world.simulation.fixedTickHz) }
}
