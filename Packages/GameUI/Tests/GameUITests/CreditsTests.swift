import CoreContracts
import Foundation
import Testing
@testable import GameUI

@Suite struct CreditsTests {
    @Test func staticLinesAlwaysPresentAndDeduped() {
        let c = CreditsContent(routeAttributions: [Provenance.osmAttribution, "Extra CC BY credit"])
        #expect(c.dataLines.first == Provenance.osmAttribution)
        #expect(c.dataLines.filter { $0 == Provenance.osmAttribution }.count == 1)
        #expect(c.dataLines.contains(CreditsContent.ogl))
        #expect(c.dataLines.contains("Extra CC BY credit"))
    }

    @Test func missingFolderFailsClosed() {
        #expect(throws: (any Error).self) {
            try CreditsContent.load(routesFolder: URL(filePath: "/nonexistent/routes"))
        }
    }

    @Test func readsProvenanceFromRouteFile() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let json = #"{"provenance":{"attributions":["Test credit"],"osmExtractDate":"2026-01-01","pipelineVersion":"1","verified":false},"other":1}"#
        try json.write(to: dir.appending(path: "x.route.json"), atomically: true, encoding: .utf8)
        let c = try CreditsContent.load(routesFolder: dir)
        #expect(c.dataLines.contains("Test credit"))
    }
}
