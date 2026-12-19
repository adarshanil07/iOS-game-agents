// Owner: map-data task (gameplay-engineer). Starter CLI from T-003; subcommands are wired, builder is TODO
// in the map pipeline task (see docs/ARCHITECTURE.md "Map pipeline").
import CoreContracts
import Foundation
import MapPipelineCore

let usage = """
usage: map-pipeline <command> [options]
  fetch  --section r1s1 [--repo <root>]   download OSM for the section bounds (data/levels) into build/map-cache/
  build  --section r1s1 [--banned <file>] [--repo <root>]
                                       build data/routes/r1s1.route.json from the cache + data/levels
  smooth-heights --section r1s1 [--repo <root>]
                                       level linked road ends in data/routes/<section>.route.json (heights only)
  fix-bridges --section r1s1 [--repo <root>]
                                       cut side roads whose bridge deck crosses a carriageway 0.3 to 5 m up (T-051)
  audit  [--banned <file>] <paths...> fail if any banned real shop/brand name appears in the files or
                                       folders (recursive). Default list: secrets/banned-names.txt (git-ignored;
                                       run from the repo root). Exit 0 clean, 1 names found, 2 cannot audit.
"""

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else { print(usage); exit(64) }

switch command {
case "audit":
    var rest = Array(args.dropFirst())
    var listPath = BannedNames.defaultPath
    if let i = rest.firstIndex(of: "--banned") {
        guard i + 1 < rest.count else { print(usage); exit(64) }
        listPath = rest[i + 1]
        rest.removeSubrange(i...(i + 1))
    }
    do {
        let banned = try BannedNames.load(path: listPath)
        let report = try NameAudit.run(banned: banned, paths: rest)
        // Print the entry number, not the name: CI logs of a public repo must not publish the list (R-07).
        for hit in report.hits {
            let entry = banned.names.firstIndex(of: hit.name).map { "#\($0 + 1)" } ?? "(case variant)"
            print("BANNED NAME entry \(entry) in \(hit.file)")
        }
        print("audit: \(report.filesScanned) files scanned against \(banned.names.count) names, \(report.hits.count) hits")
        exit(report.hits.isEmpty ? 0 : 1)
    } catch {
        // Fail closed: an audit that could not scan everything is not a pass.
        print("audit FAILED: \(error)")
        exit(2)
    }
case "fetch", "build":
    var opts = Array(args.dropFirst())
    func option(_ name: String) -> String? {
        guard let i = opts.firstIndex(of: name), i + 1 < opts.count else { return nil }
        let v = opts[i + 1]
        opts.removeSubrange(i...(i + 1))
        return v
    }
    guard let section = option("--section") else { print(usage); exit(64) }
    let banned = option("--banned") ?? BannedNames.defaultPath
    let root = URL(filePath: option("--repo") ?? FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
    if opts.contains("--tfl") { print("--tfl is not available in the slice (TfL layers are v1)"); exit(64) }
    do {
        if command == "fetch" {
            try await Commands.fetch(repoRoot: root, section: section) { print($0) }
        } else {
            try Commands.build(repoRoot: root, section: section, bannedPath: banned) { print($0) }
        }
        exit(0)
    } catch {
        print("\(command) FAILED: \(error)")
        exit(2)
    }
case "smooth-heights":
    var opts = Array(args.dropFirst())
    func option(_ name: String) -> String? {
        guard let i = opts.firstIndex(of: name), i + 1 < opts.count else { return nil }
        let v = opts[i + 1]
        opts.removeSubrange(i...(i + 1))
        return v
    }
    guard let section = option("--section") else { print(usage); exit(64) }
    let root = URL(filePath: option("--repo") ?? FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
    do {
        let file = root.appending(path: "data/routes/\(section).route.json")
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Data(contentsOf: file))
        for s in try HeightSmoother.steps(in: route) { print("step \(s.from) -> \(s.to): \(s.metres) m") }
        try RouteWriter.write(HeightSmoother.smooth(route), to: file)
        print("steps left: \(try HeightSmoother.steps(in: try JSONDecoder().decode(RouteSectionData.self, from: Data(contentsOf: file))).count)")
        exit(0)
    } catch {
        print("smooth-heights FAILED: \(error)")
        exit(2)
    }
case "fix-bridges":
    var opts = Array(args.dropFirst())
    func option(_ name: String) -> String? {
        guard let i = opts.firstIndex(of: name), i + 1 < opts.count else { return nil }
        let v = opts[i + 1]
        opts.removeSubrange(i...(i + 1))
        return v
    }
    guard let section = option("--section") else { print(usage); exit(64) }
    let root = URL(filePath: option("--repo") ?? FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
    do {
        let file = root.appending(path: "data/routes/\(section).route.json")
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Data(contentsOf: file))
        for c in try BridgeClearance.crossings(in: route) { print("crossing \(c.road) over/under \(c.other): gap \(c.gapMetres) m at x \(c.x) z \(c.z)") }
        try RouteWriter.write(BridgeClearance.apply(route), to: file)
        print("crossings left: \(try BridgeClearance.crossings(in: try JSONDecoder().decode(RouteSectionData.self, from: Data(contentsOf: file))).count)")
        exit(0)
    } catch {
        print("fix-bridges FAILED: \(error)")
        exit(2)
    }
default:
    print(usage); exit(64)
}
