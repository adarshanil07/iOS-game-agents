// Owner: platform-ui-engineer. Typed view of data/tuning/feel.json (game-designer owns the numbers).
import CoreContracts
import Foundation

public struct FeelTuning: TuningFile {
    public static let fileName = "feel.json"

    public struct HapticLevel: Decodable, Sendable, Equatable {
        public var intensity: Double
        public var sharpness: Double
    }

    public struct EventFeel: Decodable, Sendable, Equatable {
        /// "light", "medium", "heavy" or "none".
        public var haptic: String
        public var hapticSeconds: Double
        public var shake: Double
        public var shakeSeconds: Double
        public var fovKick: Double
        public var fovKickSeconds: Double
        public var popupSeconds: Double?
        public var screenFlashSeconds: Double?
        public var screenFlashAlpha: Double?
        public var slowMoSeconds: Double?
        public var slowMoTimeScale: Double?
    }

    public struct SpeedEffects: Decodable, Sendable, Equatable {
        public var speedLinesFromMps: Double
        public var motionBlurFromMps: Double
        public var maxMotionBlurAtMps: Double
    }

    public struct ReduceMotion: Decodable, Sendable, Equatable {
        public var shakeMultiplier: Double
        public var fovKickMultiplier: Double
        public var speedFovWidening: Bool
        public var speedLines: Bool
        public var motionBlur: Bool
        public var slowMo: Bool
        public var screenFlashAlpha: Double
        public var popupsAnimate: String
        public var crashSpinCameraFollows: Bool
    }

    /// Continuous engine and wind layers of the placeholder synth (`placeholderSynthMix`).
    public struct SynthMix: Decodable, Sendable, Equatable {
        public struct Engine: Decodable, Sendable, Equatable {
            public var pitchRangeCents: Double
            public var volumeAtRest: Double
            public var volumeGainAtFullSpeed: Double
        }
        public struct Wind: Decodable, Sendable, Equatable {
            public var volumeAtRest: Double
            public var volumeGainAtFullSpeed: Double
            public var onlyAtHighSpeed: Bool
        }
        public var engine: Engine
        public var wind: Wind
    }

    public var haptics: [String: HapticLevel]
    public var placeholderSynthMix: SynthMix
    public var events: [String: EventFeel]
    public var speedEffects: SpeedEffects
    public var reduceMotion: ReduceMotion
}

/// Everything the feel layer knows how to react to. Raw values are the keys of `feel.json: events`.
public enum FeelCue: String, Sendable, Hashable, CaseIterable {
    case countdownTick, go, nearMiss, chainUp, chainBreak, scrape, crash, wreck, cameraWarning, cameraFlash
    case cameraPassLegal, boostStart, sirenFirstHeard, heatUp, lineOfSightLost, escaped, caughtMeterTick
    case caught, offenceCleanLicence, finish, medal, uiTap
}

/// Visual side of a cue for GameWorld and GameUI (camera shake, FOV kick, flash, slow-mo, popup). Already
/// adjusted for Reduce Motion, so consumers apply it as given.
public struct FeelVisualEffect: Sendable, Equatable {
    public var cue: FeelCue
    public var shakeMetres: Double
    public var shakeSeconds: Double
    public var fovKickDegrees: Double
    public var fovKickSeconds: Double
    public var flashAlpha: Double
    public var flashSeconds: Double
    public var slowMoSeconds: Double
    public var slowMoTimeScale: Double
    public var popupSeconds: Double
    /// Reduce Motion: popups fade only, no pop or bump.
    public var popupFadeOnly: Bool
}

/// Speed layers (GDD section 8 "High speed"), switched off individually by Reduce Motion.
public struct FeelSpeedState: Sendable, Equatable {
    public var speedLines: Bool
    public var motionBlur: Bool
    /// 0...1 progress from `motionBlurFromMps` to `maxMotionBlurAtMps`.
    public var motionBlurAmount: Double
    public var fovWidening: Bool
}

// MARK: Pure mapping (unit-tested without devices)

public enum FeelPlanner {
    /// Maps one tick's events to cues, in order, without duplicates. Heat starts from zero.
    public static func cues(for events: [GameEvent]) -> [FeelCue] {
        var heat = 0
        return cues(for: events, lastHeat: &heat)
    }

    /// As `cues(for:)`, with the caller's last known heat level so `heatChanged` only sounds `heatUp` when heat
    /// rises (cooling down is silent). Not mapped on purpose: `caughtMeterTick` (no game event exists; the HUD meter
    /// drives it) and `uiTap` (menu code plays it directly, not a game event).
    public static func cues(for events: [GameEvent], lastHeat: inout Int) -> [FeelCue] {
        var out: [FeelCue] = []
        func add(_ cue: FeelCue) { if !out.contains(cue) { out.append(cue) } }
        for event in events {
            switch event {
            case .countdown: add(.countdownTick)
            case .go: add(.go)
            case .nearMiss(let miss):
                add(.nearMiss)
                if miss.chain >= 2 { add(.chainUp) }
            case .chainBroken: add(.chainBreak)
            case .contact(let contact):
                switch contact.severity {
                case .scrape: add(.scrape)
                case .crash: add(.crash)
                case .wreck: add(.wreck)
                }
            case .cameraWarning, .cameraBeep: add(.cameraWarning)
            case .cameraFlash: add(.cameraFlash)
            case .cameraPassedLegally: add(.cameraPassLegal)
            case .boostStarted: add(.boostStart)
            case .pursuitStarted(let heat): add(.sirenFirstHeard); lastHeat = heat
            case .heatChanged(let heat):
                if heat > lastHeat { add(.heatUp) }
                lastHeat = heat
            case .sightLost: add(.lineOfSightLost)
            case .escaped: add(.escaped)
            case .ended(let result):
                switch result.outcome {
                case .finished, .madeIt: add(.finish)
                case .outOfTime: break
                case .caught: add(.caught)
                case .offence: add(.offenceCleanLicence)
                case .quit: break
                }
                if result.outcome == .finished, result.medal != nil { add(.medal) }
            default: break
            }
        }
        return out
    }

    public static func visual(for cue: FeelCue, tuning: FeelTuning, reduceMotion: Bool) -> FeelVisualEffect? {
        guard let e = tuning.events[cue.rawValue] else { return nil }
        let rm = tuning.reduceMotion
        let shakeScale = reduceMotion ? rm.shakeMultiplier : 1
        let fovScale = reduceMotion ? rm.fovKickMultiplier : 1
        let slow = !reduceMotion || rm.slowMo
        let flashAlpha = e.screenFlashAlpha.map { reduceMotion ? min($0, rm.screenFlashAlpha) : $0 } ?? 0
        return FeelVisualEffect(
            cue: cue,
            shakeMetres: e.shake * shakeScale, shakeSeconds: e.shakeSeconds * shakeScale,
            fovKickDegrees: e.fovKick * fovScale, fovKickSeconds: e.fovKickSeconds * fovScale,
            flashAlpha: flashAlpha, flashSeconds: e.screenFlashSeconds ?? 0,
            slowMoSeconds: slow ? (e.slowMoSeconds ?? 0) : 0, slowMoTimeScale: slow ? (e.slowMoTimeScale ?? 1) : 1,
            popupSeconds: e.popupSeconds ?? 0, popupFadeOnly: reduceMotion && rm.popupsAnimate == "fadeOnly")
    }

    public static func speedState(speedMps: Double, tuning: FeelTuning, reduceMotion: Bool) -> FeelSpeedState {
        let s = tuning.speedEffects, rm = tuning.reduceMotion
        let span = max(s.maxMotionBlurAtMps - s.motionBlurFromMps, .leastNonzeroMagnitude)
        let blur = min(max((speedMps - s.motionBlurFromMps) / span, 0), 1)
        let lines = speedMps >= s.speedLinesFromMps && (!reduceMotion || rm.speedLines)
        let blurOn = speedMps >= s.motionBlurFromMps && (!reduceMotion || rm.motionBlur)
        return FeelSpeedState(speedLines: lines, motionBlur: blurOn, motionBlurAmount: blurOn ? blur : 0,
                              fovWidening: !reduceMotion || rm.speedFovWidening)
    }

    /// The single strongest haptic among the cues (several at once would blur into noise).
    public static func strongestHaptic(of cues: [FeelCue], tuning: FeelTuning)
        -> (level: FeelTuning.HapticLevel, seconds: Double)? {
        var best: (FeelTuning.HapticLevel, Double)?
        for cue in cues {
            guard let e = tuning.events[cue.rawValue], let level = tuning.haptics[e.haptic], e.hapticSeconds > 0 else { continue }
            if best == nil || level.intensity > best!.0.intensity { best = (level, e.hapticSeconds) }
        }
        return best.map { (level: $0.0, seconds: $0.1) }
    }
}
