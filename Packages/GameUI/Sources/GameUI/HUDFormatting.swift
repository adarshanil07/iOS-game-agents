// Owner: platform-ui-engineer. Pure HUD text and colour rules (no SwiftUI), unit-tested. UK English, mph.
import CoreContracts
import Foundation

public enum HUDFormatting {
    /// "1:05.3" for a run clock. Negative, NaN and infinite values show as zero.
    public static func clock(_ seconds: Double) -> String {
        let s = seconds.isFinite ? max(seconds, 0) : 0
        let tenths = Int((s * 10).rounded(.down))
        return "\(tenths / 600):" + String(format: "%02d", (tenths / 10) % 60) + ".\(tenths % 10)"
    }

    /// Result times keep hundredths: "2:11.46".
    public static func resultTime(_ seconds: Double) -> String {
        let s = seconds.isFinite ? max(seconds, 0) : 0
        let hundredths = Int((s * 100).rounded())
        return "\(hundredths / 6000):" + String(format: "%02d", (hundredths / 100) % 60) + String(format: ".%02d", hundredths % 100)
    }

    public static func speed(_ mph: Int) -> String { "\(max(mph, 0))" }
    public static let speedUnit = "mph"

    /// "+10.0 s" or nil when there are no penalties.
    public static func penalties(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        return "+" + String(format: "%.1f", seconds) + " s"
    }

    /// Built once: `IntegerFormatStyle` is a Sendable value, so this is safe to share and cheap per frame.
    private static let pointsStyle = IntegerFormatStyle<Int>.number.locale(Locale(identifier: "en_GB"))

    public static func points(_ n: Int) -> String {
        max(n, 0).formatted(pointsStyle)
    }

    /// "x1.5" multiplier text; nil when there is no chain.
    public static func chain(count: Int, multiplier: Double) -> String? {
        guard count > 0 else { return nil }
        let m = multiplier.isFinite ? multiplier : 1
        let text = m == m.rounded() ? String(Int(m)) : String(format: "%.1f", m)
        return "Chain \(count)  x\(text)"
    }

    /// Camera distance rounded to 10 m ("120 m"), never negative.
    public static func cameraDistance(_ metres: Double) -> String {
        let m = metres.isFinite ? max(metres, 0) : 0
        return "\(Int((m / 10).rounded()) * 10) m"
    }

    public static func cameraWarning(_ w: CameraWarning) -> String {
        "Speed camera \(cameraDistance(w.distanceMetres)) · \(w.limitMph) mph"
    }

    public static func medalName(_ medal: Medal?) -> String {
        switch medal { case .gold: "Gold"; case .silver: "Silver"; case .bronze: "Bronze"; case nil: "No medal" }
    }

    public static func outcomeTitle(_ outcome: RunOutcome) -> String {
        switch outcome {
        case .finished: "Finished"
        case .outOfTime: "Out of time"
        case .madeIt: "Made it!"
        case .caught: "Caught"
        case .offence: "Offence"
        case .quit: "Run abandoned"
        }
    }

    public static func penaltyName(_ p: Penalty) -> String {
        switch p.reason {
        case .crash: "Crash"
        case .wreck: "Wreck"
        case .reset: "Car reset"
        case .ticket(_, let offence):
            switch offence {
            case .speeding: "Speeding ticket"
            case .averageSpeed: "Average speed ticket"
            case .redLight: "Red light ticket"
            case .busLane: "Bus lane ticket"
            case .boxJunction: "Box junction ticket"
            case .policeSighting: "Police sighting"
            }
        }
    }

    // MARK: Gear, rev bar and drift (T-103b)

    /// Rev fraction at which the red zone starts.
    public static let redlineStart = 0.85

    /// "R", "N" or the forward gear number. Anything below reverse shows "R".
    public static func gear(_ gear: Int) -> String {
        switch gear { case ..<0: "R"; case 0: "N"; default: "\(gear)" }
    }

    public static func gearAccessibility(_ gear: Int) -> String {
        switch gear { case ..<0: "Reverse"; case 0: "Neutral"; default: "Gear \(gear)" }
    }

    /// Clamps to 0...1; NaN and infinity show as 0.
    public static func clampedRev(_ fraction: Double) -> Double {
        fraction.isFinite ? min(max(fraction, 0), 1) : 0
    }

    public static func isInRedZone(_ fraction: Double) -> Bool { clampedRev(fraction) >= redlineStart }

    public static func revAccessibility(_ fraction: Double) -> String {
        let pct = Int((clampedRev(fraction) * 100).rounded())
        return "Engine \(pct) percent" + (isInRedZone(fraction) ? ", at redline" : "")
    }

    /// Live drift score ("1,240"), never negative.
    public static func driftScore(_ points: Int) -> String { Self.points(points) }

    public static func driftBanked(_ points: Int) -> String { "+" + Self.points(points) }
    public static let driftLost = "Lost"

    /// How a finished drift ended, read from the HUD. `lastScore` is the final `driftScore` seen while drifting;
    /// `pointsBefore` and `pointsAfter` bracket the end. A banked drift adds its score to `points`; a lost one adds
    /// nothing. (Prefer `GameEvent.DriftEnd` when the view model forwards it.)
    public static func driftOutcome(lastScore: Int, pointsBefore: Int, pointsAfter: Int) -> GameEvent.DriftEnd.Outcome {
        lastScore > 0 && pointsAfter - pointsBefore >= lastScore ? .banked : .lost
    }

    public static func driftAccessibility(score: Int) -> String { "Drifting, \(Self.points(score)) points" }

    public static func driftEndAccessibility(_ outcome: GameEvent.DriftEnd.Outcome, points: Int) -> String {
        outcome == .banked ? "Drift banked, \(Self.points(points)) points" : "Drift lost"
    }

    /// Tutorial camera step while the car is at or under the limit: no instruction to slow down.
    public static let tutorialCameraNeutral = "Cameras check your speed"

    /// Spoken version of the speedometer, for VoiceOver.
    public static func speedAccessibility(speed: Int, limit: Int, over: Bool) -> String {
        "Speed \(speed) miles per hour, limit \(limit)" + (over ? ", over the limit" : "")
    }
}

/// An sRGB colour as plain numbers, so the palette logic is testable without SwiftUI.
public struct RGB: Hashable, Sendable {
    public var r: Double, g: Double, b: Double
    public init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    /// Parses "#RRGGBB". Nil for anything else (callers fail closed on bad tuning).
    public init?(hex: String) {
        var h = hex; if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        self.init(r: Double((v >> 16) & 0xFF) / 255, g: Double((v >> 8) & 0xFF) / 255, b: Double(v & 0xFF) / 255)
    }
}

/// Colour-blind safe HUD colours. The good/warning pair per mode comes from `hud.json`
/// (`statusColoursByColourBlindMode`); neutral and outline are shared. Every cue also has an icon or pattern,
/// so colour is never the only signal.
public struct HUDPalette: Hashable, Sendable {
    public var good: RGB
    public var warning: RGB
    public var neutral: RGB
    public var outline: RGB

    /// Nil for an unknown mode or any unparseable colour (callers fail closed on bad tuning).
    public init?(tuning: HUDTuning, mode: String) {
        guard tuning.colourBlindModes.contains(mode),
              let pair = tuning.statusColoursByColourBlindMode[mode],
              let good = RGB(hex: pair.okColour), let warning = RGB(hex: pair.warningColour),
              let neutral = RGB(hex: tuning.palette.neutral), let outline = RGB(hex: tuning.palette.outline)
        else { return nil }
        self.good = good; self.warning = warning; self.neutral = neutral; self.outline = outline
    }
}
