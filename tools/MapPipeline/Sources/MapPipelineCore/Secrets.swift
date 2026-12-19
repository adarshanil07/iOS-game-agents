// Owner: technical-architect. TfL key handling (docs/SECURITY.md §6, R-13; decision D-P02).
import Foundation
import Security

/// Reads the TfL app key from the macOS Keychain (generic password, service `tfl-app-key`) or the
/// `TFL_APP_KEY` environment variable. The value is never printed, logged, written to disk or put in
/// an error message. Agents never call this; only the map-data task's fetch step does.
public enum TflKey {
    public static let keychainService = "tfl-app-key"

    public static func load() -> String? {
        if let env = ProcessInfo.processInfo.environment["TFL_APP_KEY"], !env.isEmpty { return env }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }
}

/// Removes secrets from anything that might be printed or saved (URLs, logs, cached responses).
public enum Redact {
    /// Replaces the value of `app_key`, `app_id`, `key` and `token` query items with `REDACTED`.
    public static func url(_ text: String) -> String {
        let pattern = #"(?i)\b(app_key|app_id|api_key|key|token)=([^&\s"']+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "$1=REDACTED")
    }
}
