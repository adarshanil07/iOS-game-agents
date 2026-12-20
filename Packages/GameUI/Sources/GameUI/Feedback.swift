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
    /// "-2.0 s" with a real minus sign. Nil when nothing was lost.
    public static func timeLost(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        return "\u{2212}" + String(format: "%.1f", seconds) + " s"
    }

    /// "+225 Near miss!"
    public static func nearMissText(points: Int) -> String { "+\(HUDFormatting.points(points)) Near miss!" }

    public static func penaltyText(_ title: String, seconds: Double, coins: Int = 0) -> String {
        var parts = [timeLost(seconds)].compactMap { $0 }
        if coins > 0 { parts.append("\u{2212}\(HUDFormatting.points(coins)) Coins") }
        return parts.isEmpty ? title : title + " " + parts.joined(separator: " \u{00B7} ")
    }

    /// The one message a batch of events (one frame's) should show, or nil. The most important kind wins; among
    /// equals the latest wins. `penaltyDelta` is how much the HUD's penalty time rose in this batch: after the
    /// tickets' own time is taken off, the rest is the crash or wreck time (so the number comes from the
    /// simulation, never from the UI).
    public static func choose(events: [GameEvent], penaltyDelta: Double, popups: FeelPopupTuning, serial: Int) -> FeedbackMessage? {
        var best: (kind: FeedbackMessage.Kind, text: String)?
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
        func offer(_ kind: FeedbackMessage.Kind, _ text: String) {
            if best == nil || kind >= best!.kind { best = (kind, text) }
        }
        for e in events {
            switch e {
            case .nearMiss(let n): offer(.nearMiss, nearMissText(points: n.points))
            case .ticket(let p): offer(.ticket, penaltyText(HUDFormatting.penaltyName(p), seconds: p.timeSeconds, coins: p.coinFine))
            default: break
            }
        }
        let contactSeconds = max(penaltyDelta - ticketSeconds, 0)
        if worstContact == .wreck { offer(.wreck, penaltyText("Wreck", seconds: contactSeconds)) }
        else if worstContact == .crash { offer(.crash, penaltyText("Crash", seconds: contactSeconds)) }
        guard let best else { return nil }
        let seconds: Double
        switch best.kind {
        case .nearMiss: seconds = popups.popupSeconds("nearMiss", fallback: 0.8)
        case .crash: seconds = popups.popupSeconds("crash", fallback: FeelPopupTuning.defaultPenaltySeconds)
        case .wreck: seconds = popups.popupSeconds("wreck", fallback: FeelPopupTuning.defaultPenaltySeconds)
        case .ticket: seconds = popups.popupSeconds("cameraFlash", fallback: FeelPopupTuning.defaultPenaltySeconds)
        }
        return FeedbackMessage(kind: best.kind, text: best.text, seconds: seconds, serial: serial)
    }

    /// Whether `new` may take the slot from `current`: newer replaces older unless the old one is more important.
    public static func replaces(_ new: FeedbackMessage, _ current: FeedbackMessage?) -> Bool {
        guard let current else { return true }
        return new.kind >= current.kind
    }
}
