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

/// Colour-blind safe HUD colours. `hud.json` gives a blue/orange pair that works for the common red-green
/// types; for tritanopia (blue-yellow) the pair shifts to magenta/teal-safe alternatives. Every cue also has
/// an icon or pattern, so colour is never the only signal.
public struct HUDPalette: Hashable, Sendable {
    public var good: RGB
    public var warning: RGB
    public var neutral: RGB
    public var outline: RGB

    public init?(tuning: HUDTuning, mode: String) {
        guard let good = RGB(hex: tuning.palette.good), let warning = RGB(hex: tuning.palette.warning),
              let neutral = RGB(hex: tuning.palette.neutral), let outline = RGB(hex: tuning.palette.outline),
              tuning.colourBlindModes.contains(mode) else { return nil }
        self.neutral = neutral; self.outline = outline
        switch mode {
        // TODO(game-designer): move these palette literals into data/tuning/hud.json.
        case "tritanopia":
            // Blue/yellow confusion: use teal vs vermilion, which stay apart.
            self.good = RGB(r: 0.0, g: 0.62, b: 0.55)
            self.warning = RGB(r: 0.84, g: 0.20, b: 0.18)
        default:
            self.good = good; self.warning = warning
        }
    }
}
