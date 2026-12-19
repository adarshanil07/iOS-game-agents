// Owner: map-data task (gameplay-engineer). Starter CLI from T-003; subcommands are wired, builder is TODO
// in the map pipeline task (see docs/ARCHITECTURE.md "Map pipeline").
import Foundation
import MapPipelineCore

let usage = """
usage: map-pipeline <command> [options]
  fetch  --section r1s1 [--tfl]        download OSM for the section bounds (data/levels) into build/map-cache/
  build  --section r1s1                build data/routes/r1s1.route.json from the cache + data/levels
  audit  --banned <file> <paths...>    fail if any banned real shop/brand name appears in the files
"""

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else { print(usage); exit(64) }

switch command {
case "audit":
    guard let i = args.firstIndex(of: "--banned"), i + 1 < args.count else { print(usage); exit(64) }
    let banned = (try? String(contentsOfFile: args[i + 1], encoding: .utf8))?
        .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("#") } ?? []
    var hits: [NameAudit.Hit] = []
    for path in args[(i + 2)...] {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
        hits += NameAudit.scan(text: text, file: path, banned: banned)
    }
    for hit in hits { print("BANNED NAME: \(hit.name) in \(hit.file)") }
    exit(hits.isEmpty ? 0 : 1)
case "fetch", "build":
    print("\(command): not implemented yet (map pipeline task)")
    exit(2)
default:
    print(usage); exit(64)
}
