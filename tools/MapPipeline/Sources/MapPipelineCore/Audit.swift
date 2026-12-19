// Owner: technical-architect (contract with docs/SECURITY.md 11b); QA runs it in CI on the built app too.
import Foundation

/// Fails if any banned string (real shop/brand names from the internal list) appears in the given text.
/// Case-insensitive, whole-word. Run on every file in `data/routes` and on the built `.app` bundle.
public enum NameAudit {
    public struct Hit: Sendable, Hashable { public var name: String; public var file: String }

    public static func scan(text: String, file: String, banned: [String]) -> [Hit] {
        banned.compactMap { name in
            let escaped = NSRegularExpression.escapedPattern(for: name)
            guard let regex = try? NSRegularExpression(pattern: "(?i)\\b\(escaped)\\b") else { return nil }
            let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
            return found ? Hit(name: name, file: file) : nil
        }
    }
}
