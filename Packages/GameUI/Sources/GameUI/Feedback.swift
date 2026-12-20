// Owner: platform-ui-engineer (T-074). The HUD's single message slot: which event shows what, pure and unit-tested.
import CoreContracts
import Foundation

/// One line of feedback in the HUD message slot (GDD 8: near miss, crash, wreck, ticket).
public struct FeedbackMessage: Equatable, Sendable {
    /// Declaration order is the importance order: a lower case never replaces a higher one while it shows.
    public enum Kind: Int, Comparable, Sendable {
        case nearMiss, crash, ticket, wreck
        public static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
        /// Penalties are announced to VoiceOver; near misses are not (they would flood it).
        public var isPenalty: Bool { self != .nearMiss }
    }
    public var kind: Kind
    public var text: String
    public var seconds: Double
    /// Bumps for every new message so the view can animate a replacement by the same kind.
    public var serial: Int
}

public enum Feedback {
    /// "+2.0 s": a penalty adds time (same form as the timer and the results card). Nil when nothing was added.
    public static func timeAdded(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        return "+" + String(format: "%.1f", seconds) + " s"
    }

    /// VoiceOver wording of a message: "+2.0 s" is read as "2 seconds added", "−100 Coins" as "100 Coins lost".
    public static func spoken(_ m: FeedbackMessage) -> String {
        var t = m.text
        if let r = t.range(of: #"\+(\d+(?:\.\d)?) s"#, options: .regularExpression) {
            let n = t[r].dropFirst().dropLast(2)
            let value = Double(n) ?? 0
            let words = value == value.rounded() ? String(Int(value)) : String(n)
            t.replaceSubrange(r, with: "\(words) seconds added")
        }
        return t.replacingOccurrences(of: "\u{2212}", with: "minus ")
    }

    /// "+225 Near miss!"
    public static func nearMissText(points: Int) -> String { "+\(HUDFormatting.points(points)) Near miss!" }

    public static func penaltyText(_ title: String, seconds: Double, coins: Int = 0) -> String {
        var parts = [timeAdded(seconds)].compactMap { $0 }
        if coins > 0 { parts.append("\u{2212}\(HUDFormatting.points(coins)) Coins") }
        return parts.isEmpty ? title : title + " " + parts.joined(separator: " \u{00B7} ")
    }

    /// Every message a batch of events (one frame's, possibly several simulation ticks) produces, in event order,
    /// crash or wreck last. `penaltyDelta` is how much the HUD's penalty time rose in this batch: after the
    /// tickets' own time is taken off, the rest is the crash or wreck time (so the number comes from the
    /// simulation, never from the UI).
    public static func candidates(events: [GameEvent], penaltyDelta: Double) -> [(kind: FeedbackMessage.Kind, text: String)] {
        var out: [(kind: FeedbackMessage.Kind, text: String)] = []
        var ticketSeconds = 0.0
        var worstContact: GameEvent.Contact.Severity?
        for e in events {
            switch e {
            case .ticket(let p): ticketSeconds += p.timeSeconds
            case .contact(let c) where c.severity == .crash || c.severity == .wreck:
                if worstContact != .wreck { worstContact = c.severity }
            default: break
            }
        }
        for e in events {
            switch e {
            case .nearMiss(let n): out.append((.nearMiss, nearMissText(points: n.points)))
            case .ticket(let p): out.append((.ticket, penaltyText(HUDFormatting.penaltyName(p), seconds: p.timeSeconds, coins: p.coinFine)))
            default: break
            }
        }
        let contactSeconds = max(penaltyDelta - ticketSeconds, 0)
        if worstContact == .wreck { out.append((.wreck, penaltyText("Wreck", seconds: contactSeconds))) }
        else if worstContact == .crash { out.append((.crash, penaltyText("Crash", seconds: contactSeconds))) }
        return out
    }

    /// How long a message of `kind` stays, from feel.json (nil if the file lacks it, which loading rejects).
    public static func seconds(for kind: FeedbackMessage.Kind, popups: FeelPopupTuning) -> Double {
        switch kind {
        case .nearMiss: popups.popupSeconds("nearMiss")
        case .crash: popups.popupSeconds("crash")
        case .wreck: popups.popupSeconds("wreck")
        case .ticket: popups.popupSeconds("cameraFlash")
        }
    }

    /// The one message a batch should show, or nil. The most important kind wins; among equals the latest wins.
    public static func choose(events: [GameEvent], penaltyDelta: Double, popups: FeelPopupTuning, serial: Int) -> FeedbackMessage? {
        var best: (kind: FeedbackMessage.Kind, text: String)?
        for c in candidates(events: events, penaltyDelta: penaltyDelta) where best == nil || c.kind >= best!.kind { best = c }
        guard let best else { return nil }
        return FeedbackMessage(kind: best.kind, text: best.text, seconds: seconds(for: best.kind, popups: popups), serial: serial)
    }

    /// Whether `new` may take the slot from `current`: newer replaces older unless the old one is more important.
    public static func replaces(_ new: FeedbackMessage, _ current: FeedbackMessage?) -> Bool {
        guard let current else { return true }
        return new.kind >= current.kind
    }
}
