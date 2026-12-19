// Owner: gameplay-engineer (T-022). Line of sight and cover (R-POL-6).
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadGraphSightTests {
    let graph: RoadGraph

    init() throws { graph = try RoadGraph(sections: [SyntheticRoute.section()]) }

    @Test func buildingBlocksGroundLineOfSight() {
        #expect(!graph.lineOfSight(from: Vec3(220, 0, -600), to: Vec3(220, 0, -480)))
        #expect(graph.lineOfSight(from: Vec3(150, 0, -600), to: Vec3(150, 0, -480)))
    }

    @Test func lookingOverTheBuildingFromTheAirIsClear() {
        #expect(graph.lineOfSight(from: Vec3(220, 40, -600), to: Vec3(220, 40, -480)))
        // Descending steeply inside the roof line is still blocked; coming down past the far wall is not.
        #expect(!graph.lineOfSight(from: Vec3(220, 14, -600), to: Vec3(220, 0, -480)))
    }

    @Test func flyoverDeckBlocksAViewFromAboveAndBelow() {
        let underDeck = Vec3(300, 0, -500)
        #expect(!graph.lineOfSight(from: Vec3(300, 60, -500), to: underDeck))
        #expect(graph.lineOfSight(from: Vec3(300, 0, -600), to: underDeck))
    }

    @Test func aCarOnTheDeckIsNotBlockedByItsOwnDeck() {
        #expect(graph.lineOfSight(from: Vec3(300, 60, -500), to: Vec3(300, 7, -500)))
    }

    @Test func coverIsUnderTheFlyoverOnly() {
        #expect(graph.isUnderCover(Vec3(300, 0, -500)))
        #expect(!graph.isUnderCover(Vec3(300, 7, -500)))     // on the deck
        #expect(!graph.isUnderCover(Vec3(200, 0, -500)))     // beside it
        #expect(!graph.isUnderCover(Vec3(1000, 0, 1000)))    // far outside the grid
    }
}
