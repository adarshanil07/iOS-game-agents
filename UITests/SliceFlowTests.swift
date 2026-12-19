// Owner: platform-ui-engineer (T-031; qa-engineer may adopt). The whole slice on the simulator:
// first launch -> tutorial run (autopilot) -> results -> menu, then a relaunch that keeps Coins and the best time.
import XCTest

final class SliceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Holds the screen still so an outside `simctl io screenshot` can capture it. Only when the runner is started
    /// with TEST_RUNNER_SLICE_HOLD=1, so the normal gate run does not pause.
    private func hold() {
        if ProcessInfo.processInfo.environment["SLICE_HOLD"] == "1" { Thread.sleep(forTimeInterval: 6) }
    }

    @MainActor
    func testFirstRunToResultsThenRelaunchKeepsProgress() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES", "-autopilot", "YES"]
        app.launch()
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20), cont.isHittable { cont.tap() }
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 120), "first launch did not reach the run")

        if app.descendants(matching: .any)["tutorialPrompt"].waitForExistence(timeout: 60) { hold() }
        // Pause and resume work mid-run.
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 30), "pause menu did not open")
        hold()
        app.buttons["Resume"].tap()

        // The DEBUG autopilot cannot pass roadworks, so the real RunSession ends at the time cap (still a real .ended).
        XCTAssertTrue(app.descendants(matching: .any)["results"].waitForExistence(timeout: 480), "run never reached results")
        hold()
        app.buttons["Next"].tap()
        let coins = app.descendants(matching: .any)["menuCoins"]
        XCTAssertTrue(coins.waitForExistence(timeout: 20))
        let coinsLabel = coins.label
        let bestLabel = app.descendants(matching: .any)["menuBest"].label
        XCTAssertNotEqual(coinsLabel, "Coins 0", "the run's Coins were not saved")
        hold()

        app.terminate()
        let again = XCUIApplication()
        again.launchArguments = []
        again.launch()
        let c2 = again.buttons["creditsContinue"]
        if c2.waitForExistence(timeout: 20), c2.isHittable { c2.tap() }
        // Later launches go to the menu, with the saved progress.
        XCTAssertTrue(again.descendants(matching: .any)["menuCoins"].waitForExistence(timeout: 30))
        XCTAssertEqual(again.descendants(matching: .any)["menuCoins"].label, coinsLabel)
        XCTAssertEqual(again.descendants(matching: .any)["menuBest"].label, bestLabel)
        XCTAssertFalse(again.buttons["pauseButton"].exists, "second launch must not start a run")
    }
}
