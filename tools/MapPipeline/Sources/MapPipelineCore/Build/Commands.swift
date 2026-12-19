// Owner: map-data task (gameplay-engineer). The `fetch` and `build` commands, callable from the CLI and tests.
import CoreContracts
import Foundation

public enum Commands {
    /// Finds the route id and section record for `section` among `data/levels/*.json`.
    public static func loadLevel(repoRoot: URL, section: String) throws -> (routeID: String, osmRef: String, section: LevelSection) {
        let dir = repoRoot.appending(path: "data/levels")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "routes.json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for f in files {
            let level = try JSONDecoder().decode(LevelFile.self, from: Data(contentsOf: f))
            if let s = level.sections.first(where: { $0.id == section }) { return (level.id, level.osmRef, s) }
        }
        throw PipelineError.missing("section \(section) in data/levels")
    }

    public static func fetch(repoRoot: URL, section: String, log: (String) -> Void) async throws {
        let (_, _, level) = try loadLevel(repoRoot: repoRoot, section: section)
        try await OverpassFetcher.fetch(bounds: level.boundsLatLon, to: OverpassFetcher.cacheFile(repoRoot: repoRoot, section: section), log: log)
    }

    /// Builds `data/routes/<section>.route.json` from the cache. Fails if the banned-name list cannot be loaded.
    public static func build(repoRoot: URL, section: String, bannedPath: String, log: (String) -> Void) throws {
        let banned = try BannedNames.load(path: bannedPath)
        let (routeID, osmRef, level) = try loadLevel(repoRoot: repoRoot, section: section)
        let cache = OverpassFetcher.cacheFile(repoRoot: repoRoot, section: section)
        guard FileManager.default.fileExists(atPath: cache.path(percentEncoded: false)) else {
            throw PipelineError.missing("OSM cache \(cache.path(percentEncoded: false)); run `map-pipeline fetch --section \(section)` first")
        }
        let osm = try OSMData(json: Data(contentsOf: cache))
        let tuning = try BuildTuning.load(tuningDirectory: repoRoot.appending(path: "data/tuning"))
        let result = try RouteBuilder.build(BuildInputs(routeID: routeID, roadRef: osmRef, level: level, osm: osm, tuning: tuning, banned: banned))
        let out = repoRoot.appending(path: "data/routes/\(section).route.json")
        // Write to a temp file, audit it (road names and the level's text flow into it, R-07), and only then move it into
        // place: a hit never overwrites the committed route file.
        let tmp = FileManager.default.temporaryDirectory.appending(path: "map-pipeline-\(UUID().uuidString).route.json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try RouteWriter.write(result.route, to: tmp)
        let audit = try NameAudit.run(banned: banned, paths: [tmp.path(percentEncoded: false)])
        if !audit.hits.isEmpty {
            // Entry numbers only: the list itself is never printed.
            let entries = Set(audit.hits.map { hit in banned.names.firstIndex(of: hit.name).map { "#\($0 + 1)" } ?? "(case variant)" }).sorted()
            throw PipelineError.build("banned name hit in the route output (list entries \(entries.joined(separator: ", "))); output not written")
        }
        try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contentsOf: tmp).write(to: out, options: .atomic)
        let r = result.report
        log("start snapped \(Int(r.startSnapMetres)) m, finish snapped \(Int(r.finishSnapMetres)) m, route \(Int(r.routeLengthMetres)) m")
        log("\(result.route.roads.count) roads (\(r.sideRoads) side roads), \(result.route.buildings.count) buildings, \(result.route.shopSlots.count) shop slots, \(result.route.cameras.count) cameras, \(result.route.coverZones.count) cover zones")
        if !r.droppedShops.isEmpty { log("shop slots too far from the route (dropped): \(r.droppedShops.joined(separator: ", "))") }
        for n in r.notes { log("note: \(n)") }
        log("audit: 0 banned-name hits")
        log("wrote \(out.path(percentEncoded: false)) (\(try Data(contentsOf: out).count / 1024) KiB)")
    }
}
