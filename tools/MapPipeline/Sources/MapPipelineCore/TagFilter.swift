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

    /// Returns only the allowed tags for an element of `kind`.
    public static func filter(_ tags: [String: String], kind: Kind) -> [String: String] {
        let allowed: Set<String> = switch kind {
        case .highway: highwayKeys
        case .node: nodeKeys
        case .relation: relationKeys
        case .building: buildingKeys
        case .area: areaKeys
        }
        var out: [String: String] = [:]
        for (key, value) in tags where allowed.contains(key) && !isForbidden(key) {
            out[key] = value
        }
        if kind == .highway, let highway = tags["highway"], namedHighwayClasses.contains(highway),
           let name = tags["name"] {
            out["name"] = name
        }
        return out
    }

    static func isForbidden(_ key: String) -> Bool {
        forbiddenKeyPrefixes.contains { key == $0 || key.hasPrefix($0) }
    }
}
