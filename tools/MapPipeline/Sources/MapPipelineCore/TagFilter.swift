// Owner: technical-architect (sanitiser rules are a contract with docs/SECURITY.md rules 10-11b).
// Change only with the architect and security-compliance.

/// Allow-list filter for OSM tags. Anything not listed is dropped before data reaches the builder, so real
/// shop, brand and operator names (and phone numbers, websites, opening hours of businesses) can never
/// reach `data/routes` or the app bundle. Allow-list, not deny-list: a new OSM tag is dropped by default.
public enum TagFilter {
    /// Road classes whose `name` may be kept (street names appear on direction signs).
    public static let namedHighwayClasses: Set<String> = [
        "motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential",
        "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link",
    ]

    /// Tags kept on highway ways (roads). `name` only for `namedHighwayClasses`.
    public static let highwayKeys: Set<String> = [
        "highway", "ref", "lanes", "lanes:forward", "lanes:backward", "oneway", "maxspeed", "maxspeed:type",
        "junction", "layer", "bridge", "tunnel", "covered", "turn:lanes", "turn:lanes:forward", "turn:lanes:backward",
        "bus:lanes", "bus:lanes:forward", "bus:lanes:backward", "bus:lanes:conditional", "busway", "busway:left",
        "busway:right", "width", "surface", "lit", "destination", "destination:ref", "destination:lanes",
        "placement", "sidewalk", "access", "motor_vehicle", "incline", "level",
    ]

    /// Tags kept on point features (signals, cameras, crossings, give-way).
    public static let nodeKeys: Set<String> = [
        "highway", "crossing", "direction", "maxspeed", "traffic_signals", "traffic_signals:direction",
        "enforcement", "barrier", "railway", "public_transport", "bus", "natural", "height",
    ]

    /// Tags kept on enforcement / turn-restriction relations.
    public static let relationKeys: Set<String> = ["type", "enforcement", "restriction", "maxspeed", "highway"]

    /// Tags kept on buildings and shops. `shop`/`amenity` keep only their category value.
    public static let buildingKeys: Set<String> = [
        "building", "building:levels", "building:min_level", "height", "min_height", "roof:shape",
        "roof:levels", "roof:height", "building:colour", "roof:colour", "building:material", "roof:material",
        "shop", "amenity", "layer",
    ]

    /// Tags kept on areas (land use, parks, water, rail).
    public static let areaKeys: Set<String> = [
        "landuse", "leisure", "natural", "waterway", "water", "railway", "amenity", "parking", "surface", "layer",
    ]

    /// Never kept anywhere, even if a future edit adds them to a list above. Checked last.
    public static let forbiddenKeyPrefixes: [String] = [
        "brand", "operator", "name:", "alt_name", "old_name", "official_name", "short_name", "loc_name",
        "website", "contact:", "phone", "email", "url", "opening_hours", "wikidata", "wikipedia",
        "fhrs:", "addr:", "ref:", "network", "owner", "fax", "facebook", "instagram", "twitter",
    ]

    public enum Kind: Sendable { case highway, node, relation, building, area }
    public enum Element: Sendable { case node, way, relation }

    /// Tags that make an element a business or point of interest. Such an element is never a `.highway`,
    /// so a street-name rule can never keep its `name` (security review T-003 M3).
    public static let poiKeys: [String] = ["shop", "amenity", "craft", "office", "tourism"]

    /// Road-sign destination tags. Values can carry real store names (UK signs point to big-box stores):
    /// see `sanitiseDestination`.
    public static let destinationKeys: Set<String> = ["destination", "destination:ref", "destination:lanes"]

    /// The kind the builder must filter an element as, or nil to drop it. Businesses and POIs (any of
    /// `poiKeys`) become `.building` (if tagged `building`) or `.area`, never `.highway`; nodes are `.node`.
    public static func classify(_ tags: [String: String], element: Element) -> Kind? {
        if element == .node { return .node }
        if isPOI(tags) { return tags["building"] != nil ? .building : .area }
        if element == .relation, let type = tags["type"], type == "restriction" || type == "enforcement" {
            return .relation
        }
        if element == .way, tags["highway"] != nil { return .highway }
        if tags["building"] != nil { return .building }
        if areaKeys.contains(where: { tags[$0] != nil }) { return .area }
        return nil
    }

    public static func isPOI(_ tags: [String: String]) -> Bool { poiKeys.contains { tags[$0] != nil } }

    /// Returns only the allowed tags for an element of `kind`.
    ///
    /// Destination tags are kept only when `banned` is given, and then only with real names replaced by
    /// their spin-off or removed (`sanitiseDestination`); without the list they are dropped (fail closed).
    /// A POI passed as `.highway` by mistake is filtered as `.area`.
    public static func filter(_ tags: [String: String], kind: Kind, banned: BannedNames? = nil) -> [String: String] {
        if kind == .highway, isPOI(tags) { return filter(tags, kind: .area, banned: banned) }
        let allowed: Set<String> = switch kind {
        case .highway: highwayKeys
        case .node: nodeKeys
        case .relation: relationKeys
        case .building: buildingKeys
        case .area: areaKeys
        }
        var out: [String: String] = [:]
        for (key, value) in tags where allowed.contains(key) && !isForbidden(key) {
            if destinationKeys.contains(key) {
                guard let banned, let clean = sanitiseDestination(value, lanes: key == "destination:lanes", banned: banned)
                else { continue }
                out[key] = clean
            } else {
                out[key] = value
            }
        }
        if kind == .highway, let highway = tags["highway"], namedHighwayClasses.contains(highway),
           let name = tags["name"] {
            out["name"] = name
        }
        return out
    }

    /// Rewrites a destination value (`;`-separated entries; `|`-separated lanes for `destination:lanes`).
    /// An entry naming a banned real name becomes the mapped spin-off name, or is removed if the list has no
    /// mapping for it. Lanes keep their positions (empty lane = no text). Returns nil if nothing is left.
    public static func sanitiseDestination(_ value: String, lanes: Bool, banned: BannedNames) -> String? {
        func entries(_ text: String) -> String {
            text.split(separator: ";", omittingEmptySubsequences: true).compactMap { raw -> String? in
                let entry = raw.trimmingCharacters(in: .whitespaces)
                let hits = banned.matches(in: entry)
                guard !hits.isEmpty else { return entry }
                let spinOffs = hits.compactMap(banned.spinOff(for:))
                return spinOffs.count == hits.count && hits.count == 1 ? spinOffs[0] : nil
            }.joined(separator: ";")
        }
        let result = lanes
            ? value.split(separator: "|", omittingEmptySubsequences: false).map { entries(String($0)) }.joined(separator: "|")
            : entries(value)
        return result.contains(where: { $0 != "|" && $0 != ";" }) ? result : nil
    }

    static func isForbidden(_ key: String) -> Bool {
        forbiddenKeyPrefixes.contains { key == $0 || key.hasPrefix($0) }
    }
}
