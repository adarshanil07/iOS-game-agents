// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
@testable import WorldAssets

@Suite struct ManifestTests {
    @Test func manifestLoads() throws {
        let manifest = try WorldAssets.manifest()
        #expect(manifest.assets.allSatisfy { !$0.licence.isEmpty && !$0.source.isEmpty })
    }
}
