// Owner: map-data task (gameplay-engineer). Starter CLI from T-003; subcommands are wired, builder is TODO
// in the map pipeline task (see docs/ARCHITECTURE.md "Map pipeline").
import Foundation
import MapPipelineCore

let usage = """
usage: map-pipeline <command> [options]
  fetch  --section r1s1 [--tfl]        download OSM for the section bounds (data/levels) into build/map-cache/
  build  --section r1s1                build data/routes/r1s1.route.json from the cache + data/levels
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
    print("\(command): not implemented yet (map pipeline task)")
    exit(2)
default:
    print(usage); exit(64)
}
