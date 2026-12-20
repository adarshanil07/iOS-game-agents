// Owner: technical-architect (T-093 C1, D-A22): no libm transcendentals on simulation paths.
import Foundation
import Testing

/// Scans every simulation module's sources for calls to Foundation/libm transcendental functions. Their results
/// may differ by one bit between devices and OS versions, which breaks cross-device replays and ghosts; use
/// `DMath` instead. Square root is allowed (IEEE 754 defines it exactly).
@Suite struct DeterminismLintTests {
    static let simulationModules = ["CoreContracts", "RoadNetwork", "TrafficAI", "PoliceAI", "Enforcement", "GameCore"]
    /// DMath itself implements the functions (its own `sin(` calls are `DMath.sin`).
    static let exempt: Set<String> = ["CoreContracts/DMath.swift"]
    static let banned = #"(?<![\w.])(sin|cos|tan|asin|acos|atan|atan2|sinh|cosh|tanh|exp|exp2|expm1|log|log2|log10|log1p|pow|hypot|cbrt)\s*\("#

    @Test func simulationSourcesUseDMathForTrigonometry() throws {
        var sources = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { sources.deleteLastPathComponent() }   // <GameCore>/Tests/CoreContractsTests/<file> -> <GameCore>
        sources.append(path: "Sources")
        let pattern = try NSRegularExpression(pattern: Self.banned)
        var scanned = 0
        var hits: [String] = []
        for module in Self.simulationModules {
            let dir = sources.appending(path: module)
            guard let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else {
                Issue.record("cannot read \(dir.path)")
                continue
            }
            for case let file as URL in walker where file.pathExtension == "swift" {
                let relative = "\(module)/" + file.path.replacingOccurrences(of: dir.path + "/", with: "")
                guard !Self.exempt.contains(relative) else { continue }
                scanned += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                for (number, line) in text.components(separatedBy: "\n").enumerated() {
                    let code = line.components(separatedBy: "//").first ?? ""
                    let range = NSRange(code.startIndex..., in: code)
                    if pattern.firstMatch(in: code, range: range) != nil {
                        hits.append("\(relative):\(number + 1): \(line.trimmingCharacters(in: .whitespaces))")
                    }
                }
            }
        }
        #expect(scanned > 20, "found only \(scanned) source files; is the path right?")
        #expect(hits.isEmpty, "use DMath, not libm, on simulation paths:\n\(hits.joined(separator: "\n"))")
    }
}
