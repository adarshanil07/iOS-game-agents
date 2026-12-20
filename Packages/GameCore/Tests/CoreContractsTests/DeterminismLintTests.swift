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
    /// Bare or module-qualified (`Foundation.sin(`, `Darwin.pow(`, `Glibc.exp(`) calls, double and float (`sinf`) forms.
    /// A call through another type (`DMath.sin(`, `x.squareRoot()`) is not a libm call and is allowed.
    static let functions = ["sin", "cos", "tan", "asin", "acos", "atan", "atan2", "sinh", "cosh", "tanh", "asinh",
                            "acosh", "atanh", "exp", "exp2", "expm1", "log", "log2", "log10", "log1p", "pow", "hypot",
                            "cbrt", "fmod", "remainder", "erf", "erfc", "tgamma", "lgamma"]
    static let libmModules = ["Foundation", "Darwin", "Glibc", "CoreFoundation", "simd"]
    static let banned: String = {
        let names = functions.map { "\($0)f?" }.joined(separator: "|")
        let modules = libmModules.joined(separator: "|")
        return #"(?:(?<![\w.])|(?<![\w.])(?:"# + modules + #")\.)(?:"# + names + #")\s*\("#
    }()

    /// Removes `//` and (nested) `/* */` comments and the contents of string literals, keeping newlines so line
    /// numbers stay right.
    static func stripCommentsAndStrings(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        let chars = Array(text)
        var i = 0
        var blockDepth = 0
        var inLineComment = false
        var inString = false
        while i < chars.count {
            let c = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if c == "\n" {
                inLineComment = false
                out.append(c); i += 1; continue
            }
            if inLineComment { i += 1; continue }
            if blockDepth > 0 {
                if c == "/" && next == "*" { blockDepth += 1; i += 2; continue }
                if c == "*" && next == "/" { blockDepth -= 1; i += 2; continue }
                i += 1; continue
            }
            if inString {
                if c == "\\" { i += 2; continue }
                if c == "\"" { inString = false; out.append(c) }
                i += 1; continue
            }
            if c == "/" && next == "/" { inLineComment = true; i += 2; continue }
            if c == "/" && next == "*" { blockDepth = 1; i += 2; continue }
            if c == "\"" { inString = true; out.append(c); i += 1; continue }
            out.append(c); i += 1
        }
        return out
    }

    static func violations(in text: String) throws -> [Int] {
        let pattern = try NSRegularExpression(pattern: banned)
        var lines: [Int] = []
        for (number, code) in stripCommentsAndStrings(text).components(separatedBy: "\n").enumerated() {
            if pattern.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil { lines.append(number + 1) }
        }
        return lines
    }

    @Test func lintCatchesQualifiedFloatAndHiddenCalls() throws {
        let bad = """
        let a = Foundation.sin(x)
        let b = Darwin.pow(x, 2)
        let c = sinf(Float(x))
        let d = fmod(x, 2)
        let e = asinh(x) + atanh(y)
        """
        #expect(try Self.violations(in: bad) == [1, 2, 3, 4, 5])
        let fine = """
        let a = DMath.sin(x) // sin(x) in a comment
        /* pow(x, 2)
           /* nested exp(1) */ still a comment cos(y) */
        let b = "log(10)" + x.squareRoot().description
        let c = cosine(x) + mySin(y) + v.cos(z)
        """
        #expect(try Self.violations(in: fine).isEmpty)
    }

    @Test func simulationSourcesUseDMathForTrigonometry() throws {
        var sources = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { sources.deleteLastPathComponent() }   // <GameCore>/Tests/CoreContractsTests/<file> -> <GameCore>
        sources.append(path: "Sources")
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
                let lines = text.components(separatedBy: "\n")
                for number in try Self.violations(in: text) {
                    hits.append("\(relative):\(number): \(lines[number - 1].trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        #expect(scanned > 20, "found only \(scanned) source files; is the path right?")
        #expect(hits.isEmpty, "use DMath, not libm, on simulation paths:\n\(hits.joined(separator: "\n"))")
    }
}
