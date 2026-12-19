// Owner: map-data task (gameplay-engineer). Deterministic JSON: sorted keys, compact, 1 cm numbers (ARCHITECTURE §7.2).
import CoreContracts
import Foundation

public enum RouteWriter {
    public static let maxBytes = 4 * 1024 * 1024

    public static func encode(_ route: RouteSectionData) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try enc.encode(route)
        guard data.count <= maxBytes else {
            throw PipelineError.build("route file is \(data.count / 1024) KiB, over the \(maxBytes / 1024) KiB limit; shrink the building corridor")
        }
        return data
    }

    public static func write(_ route: RouteSectionData, to url: URL) throws {
        let data = try encode(route)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
