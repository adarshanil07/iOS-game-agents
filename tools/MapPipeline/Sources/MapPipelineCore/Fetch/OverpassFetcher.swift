// Owner: map-data task (gameplay-engineer). Downloads OSM for one section into build/map-cache/<section>/osm.json.
// OSM only: no TfL call is made here (TfL layers are v1) and the TfL key is never read.
import Foundation

public enum OverpassFetcher {
    /// Public Overpass servers, tried in order. Some reject requests without a User-Agent.
    public static let endpoints = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter",
        "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    ]
    public static let userAgent = "map-pipeline/0.1 (offline map converter for a game)"
    /// Margin added around the section bounds (ARCHITECTURE §8).
    public static let marginMetres = 500.0

    public static func query(for b: LevelSection.Bounds) -> String {
        let midLat = (b.south + b.north) / 2 * .pi / 180
        let dLat = marginMetres / 111_132.0
        let dLon = marginMetres / (111_412.84 * cos(midLat))
        let box = "\(b.south - dLat),\(b.west - dLon),\(b.north + dLat),\(b.east + dLon)"
        return """
        [out:json][timeout:180];
        (
        way["highway"](\(box));
        way["building"](\(box));
        node["highway"~"traffic_signals|speed_camera"](\(box));
        node["enforcement"](\(box));
        );
        out geom;
        """
    }

    public static func cacheFile(repoRoot: URL, section: String) -> URL {
        repoRoot.appending(path: "build/map-cache/\(section)/osm.json")
    }

    /// Why an answer must not be cached, or nil if it is a real extract: it needs a dated `osm3s.timestamp_osm_base`,
    /// a non-empty `elements` list and no `remark` (Overpass answers HTTP 200 with an empty list and a remark on runtime errors).
    public static func rejection(_ data: Data) -> String? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return "answer is not a JSON object" }
        if let remark = object["remark"] as? String { return "server remark: \(remark.prefix(80))" }
        guard let elements = object["elements"] as? [Any], !elements.isEmpty else { return "answer has no elements" }
        guard let meta = object["osm3s"] as? [String: Any], let stamp = meta["timestamp_osm_base"] as? String, stamp.count >= 10 else {
            return "answer has no osm3s.timestamp_osm_base"
        }
        return nil
    }

    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// Fetches and writes the cache. Throws if no server returns a real extract; nothing is written then.
    public static func fetch(bounds: LevelSection.Bounds, to file: URL, endpoints: [String] = OverpassFetcher.endpoints,
                             transport: Transport = { try await URLSession.shared.data(for: $0) }, log: (String) -> Void) async throws {
        let body = "data=" + (query(for: bounds).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        var failures: [String] = []
        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            var request = URLRequest(url: url, timeoutInterval: 200)
            request.httpMethod = "POST"
            request.httpBody = Data(body.utf8)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("*/*", forHTTPHeaderField: "Accept")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            log("fetching from \(url.host ?? endpoint)")
            do {
                let (data, response) = try await transport(request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    failures.append("\(url.host ?? "?"): HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)"); continue
                }
                if let why = rejection(data) { failures.append("\(url.host ?? "?"): \(why)"); continue }
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
                log("cached \(data.count / 1024) KiB at \(file.path(percentEncoded: false))")
                return
            } catch {
                failures.append("\(url.host ?? "?"): \(error.localizedDescription)")
            }
        }
        throw PipelineError.fetchFailed(failures.joined(separator: "; "))
    }
}
