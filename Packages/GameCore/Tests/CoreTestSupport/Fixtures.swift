// Owner: qa-engineer (starter written by technical-architect in T-003).
import Foundation
import CoreContracts

/// Hand-written data in the exact on-disk format, so tests prove the Codable shape (plain-string ids,
/// `[x, y, z]` vectors) instead of only round-tripping what Swift itself wrote.
public enum Fixtures {
    /// A minimal one-road route section, written by hand the way `tools/MapPipeline` writes it.
    public static let minimalRouteJSON = #"""
    {
      "formatVersion": 1,
      "section": "t1s1",
      "route": "t1",
      "name": "Test Lane to Fixture Road",
      "origin": { "lat": 51.6, "lon": -0.03 },
      "originOffset": [0, 0, 0],
      "provenance": {
        "attributions": ["\#(Provenance.osmAttribution)"],
        "osmExtractDate": "2026-12-01",
        "pipelineVersion": "test",
        "verified": false
      },
      "roads": [
        {
          "id": "t1s1_r0",
          "roadClass": "trunk",
          "role": "route",
          "ref": "A406",
          "centreline": [[0, 0, 0], [0, 0, -1200]],
          "lanes": [
            { "kind": "general", "widthMetres": 3.65, "rightLine": "dashed" },
            { "kind": "bus", "widthMetres": 3.2, "busHours": "Mo-Sa 07:00-19:00", "rightLine": "solid" }
          ],
          "speedLimits": [{ "fromMetres": 0, "toMetres": 1200, "mph": 40, "verified": true }],
          "isBusRoute": true,
          "structure": "ground",
          "kerbs": { "left": true, "right": false },
          "source": [{ "kind": "osmWay", "id": "123" }]
        }
      ],
      "junctions": [],
      "routePath": {
        "roads": ["t1s1_r0"],
        "start": { "position": [1.8, 0, -5], "yaw": 0 },
        "startLine": { "a": [0, 0, -5], "b": [7, 0, -5] },
        "finishLine": { "a": [0, 0, -1190], "b": [7, 0, -1190] },
        "checkpointsMetres": [600],
        "lengthMetres": 1185
      },
      "signals": [],
      "cameras": [
        {
          "id": "t1s1_cam1",
          "type": "fixedSpeed",
          "origin": "osm",
          "illustrative": false,
          "position": [8, 4, -400],
          "enforcesRoad": "t1s1_r0",
          "facingVerified": true,
          "triggerLine": { "a": [0, 0, -400], "b": [7, 0, -400] },
          "triggerDistance": 400,
          "limitMph": 40,
          "source": [{ "kind": "osmNode", "id": "456" }]
        }
      ],
      "signs": [],
      "markings": [],
      "buildings": [],
      "shopSlots": [
        {
          "id": "t1s1_shop01",
          "spinOff": "so_c01",
          "category": "supermarket",
          "frontage": { "a": [20, 0, -300], "b": [40, 0, -300] }
        }
      ],
      "coverZones": [],
      "props": [],
      "areas": [],
      "bounds": { "min": [-50, -1250], "max": [60, 10] }
    }
    """#

    public static var minimalRouteData: Data { Data(minimalRouteJSON.utf8) }
}
