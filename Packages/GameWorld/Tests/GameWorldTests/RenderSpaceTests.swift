// Owner: qa-engineer (starter test written by technical-architect in T-003).
import CoreContracts
import Testing
import simd
@testable import GameWorld

@Suite struct RenderSpaceTests {
    /// Yaw 0 faces north (-Z); +π/2 faces west (-X): the convention in CoreContracts/Geometry.swift.
    @Test func yawMatchesWorldConvention() {
        let forward = SIMD3<Float>(0, 0, -1)
        let north = RenderSpace.orientation(yaw: 0).act(forward)
        let west = RenderSpace.orientation(yaw: .pi / 2).act(forward)
        #expect(simd_distance(north, [0, 0, -1]) < 1e-5)
        #expect(simd_distance(west, [-1, 0, 0]) < 1e-5)
    }
}
