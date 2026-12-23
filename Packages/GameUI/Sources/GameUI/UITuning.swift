// Owner: platform-ui-engineer. Typed views of the tuning files GameUI reads (controls, hud, tutorial and the
// speed tolerance from enforcement). Field names match the JSON keys; `_` keys are ignored by Decodable.
import CoreContracts
import Foundation
import GameCore
import GameServices

public struct ControlsTuning: TuningFile {
    public static let fileName = "controls.json"
    public struct DragSteer: Decodable, Sendable {
        public var fullLockDragPoints: Double
        public var deadZonePoints: Double
        public var recentreOnRelease: Bool
        public var returnToCentreSeconds: Double
    }
    public struct ButtonSteer: Decodable, Sendable {
        public var rampToFullLockSeconds: Double
        public var releaseToCentreSeconds: Double
    }
    public struct Pedals: Decodable, Sendable {
        public var gasDiameterPoints: Double
        public var brakeDiameterPoints: Double
        public var minHitTargetPoints: Double
        public var sizeScaleOptions: [Double]
        public var defaultSizeScale: Double
        public var safeAreaInsetPoints: Double
    }
    /// `steeringM2`: only the safety range is read here (options live in `SteeringOptions`).
    public struct SteeringM2: Decodable, Sendable { public var sensitivityRange: SensitivityRange? }
    public struct AutoThrottle: Decodable, Sendable { public var defaultOn: Bool }
    public struct BoostButton: Decodable, Sendable { public var diameterPoints: Double }
    public var dragSteer: DragSteer
    /// Missing = the defaults in `InputProcessor.Config` (0.25 s to full lock, 0.12 s back to centre).
    public var buttonSteer: ButtonSteer?
    public var pedals: Pedals
    public var autoThrottle: AutoThrottle
    public var boostButton: BoostButton
    /// Missing = `SensitivityRange.fallback`.
    public var steeringM2: SteeringM2?
}

public struct HUDTuning: TuningFile {
    public static let fileName = "hud.json"
    public struct Palette: Decodable, Sendable {
        public var good: String
        public var warning: String
        public var neutral: String
        public var outline: String
    }
    public struct StatusColours: Decodable, Sendable {
        public var okColour: String
        public var warningColour: String
    }
    public var minTextPoints: Double
    public var speedReadoutPoints: Double
    public var palette: Palette
    public var colourBlindModes: [String]
    /// Good/warning colours per colour-blind mode; keys match `colourBlindModes` (hud.json `_statusColoursNote`).
    public var statusColoursByColourBlindMode: [String: StatusColours]
    public var pauseAutoOnBackground: Bool
}

public struct TutorialTuning: TuningFile {
    public static let fileName = "tutorial.json"
    public struct Step: Decodable, Sendable, Hashable {
        public var id: String
        public var prompt: String
        public var highlight: String
        public var triggerValue: Double?
        public var doneValue: Double
        public var doneValue2: Double?
        public var timeoutSeconds: Double
    }
    public var firstLaunchGoesStraightToRun: Bool
    public var skipButtonVisible: Bool
    public var steps: [Step]
    public var promptMaxWords: Int

    public func step(_ id: String) throws -> Step {
        guard let s = steps.first(where: { $0.id == id }) else {
            throw DataError.invalid(file: Self.fileName, reason: "no tutorial step \(id)")
        }
        return s
    }
}

/// `enforcement.json: speedTolerance`, needed only for the over-limit HUD cue (same rule GameCore enforces).
public struct SpeedToleranceTuning: TuningFile {
    public static let fileName = "enforcement.json"
    public struct Tolerance: Decodable, Sendable { public var percentOfLimit: Double; public var plusMph: Double }
    public var speedTolerance: Tolerance

    /// True when `speedMph` is above `limit * (1 + percent/100) + plus`.
    public func isOver(speedMph: Int, limitMph: Int) -> Bool {
        Double(speedMph) > Double(limitMph) * (1 + speedTolerance.percentOfLimit / 100) + speedTolerance.plusMph
    }
}

/// `feel.json: events`, only the on-screen durations GameUI needs (message slot, finish banner).
public struct FeelPopupTuning: TuningFile {
    public static let fileName = "feel.json"
    public struct Event: Decodable, Sendable {
        public var popupSeconds: Double?
        public var slowMoSeconds: Double?
        public init(popupSeconds: Double? = nil, slowMoSeconds: Double? = nil) {
            self.popupSeconds = popupSeconds; self.slowMoSeconds = slowMoSeconds
        }
    }
    public var events: [String: Event]
    /// Events whose `popupSeconds` the message slot needs; a file without them is rejected at load.
    static let requiredPopups = ["nearMiss", "crash", "wreck", "cameraFlash"]

    public init(events: [String: Event]) { self.events = events }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let events = try c.decode([String: Event].self, forKey: .events)
        for name in Self.requiredPopups {
            guard let s = events[name]?.popupSeconds, s.isFinite, s > 0 else {
                throw DecodingError.dataCorruptedError(forKey: .events, in: c,
                    debugDescription: "feel.json events.\(name).popupSeconds is missing or not positive")
            }
        }
        guard let s = events["finish"]?.slowMoSeconds, s.isFinite, s > 0 else {
            throw DecodingError.dataCorruptedError(forKey: .events, in: c,
                debugDescription: "feel.json events.finish.slowMoSeconds is missing or not positive")
        }
        self.events = events
    }
    private enum CodingKeys: String, CodingKey { case events }

    /// `events[event].popupSeconds`; validated at load, so 0 (shown for no time) only for hand-built values.
    public func popupSeconds(_ event: String) -> Double { events[event]?.popupSeconds ?? 0 }
    /// How long the chequered banner shows before the results card: the finish slow-mo length from feel.json.
    public var finishBannerSeconds: Double { events["finish"]?.slowMoSeconds ?? 0 }
}

/// Everything GameUI reads from `data/tuning`, loaded once at launch. Loading fails closed.
public struct UITuning: Sendable {
    public var controls: ControlsTuning
    public var hud: HUDTuning
    public var tutorial: TutorialTuning
    public var tolerance: SpeedToleranceTuning
    public var feel: FeelPopupTuning
    /// `world.json: mphToMps`, to turn the HUD's whole mph back into m/s for tutorial thresholds.
    public var mphToMps: Double
    public init(controls: ControlsTuning, hud: HUDTuning, tutorial: TutorialTuning, tolerance: SpeedToleranceTuning,
                mphToMps: Double, feel: FeelPopupTuning) {
        self.feel = feel
        self.controls = controls; self.hud = hud; self.tutorial = tutorial; self.tolerance = tolerance
        self.mphToMps = mphToMps
    }

    public static func load(_ loader: TuningLoader) throws -> UITuning {
        UITuning(controls: try loader.load(ControlsTuning.self), hud: try loader.load(HUDTuning.self),
                 tutorial: try loader.load(TutorialTuning.self), tolerance: try loader.load(SpeedToleranceTuning.self),
                 mphToMps: try loader.load(WorldTuning.self).mphToMps,
                 feel: try loader.load(FeelPopupTuning.self))
    }

    /// The app bundle's `tuning/` folder (ARCHITECTURE 7.1).
    public static func loadFromBundle(_ bundle: Bundle = .main) throws -> UITuning {
        guard let base = bundle.resourceURL else { throw DataError.missingFile("tuning folder") }
        return try load(TuningLoader(source: .directory(base.appending(path: "tuning"))))
    }
}
