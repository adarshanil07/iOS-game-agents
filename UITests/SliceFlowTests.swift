// Owner: platform-ui-engineer (T-031; qa-engineer may adopt). The whole slice on the simulator:
// first launch -> tutorial run (autopilot) -> results -> menu, then a relaunch that keeps Coins and the best time.
import XCTest

final class SliceFlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Saves a screenshot to $SLICE_SHOTS_DIR/<name>.png when that variable is set (TEST_RUNNER_SLICE_SHOTS_DIR on the
    /// command line); a no-op in the normal gate run.
    @MainActor private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SLICE_SHOTS_DIR"] else { return }
        let png = XCUIScreen.main.screenshot().pngRepresentation   // raw portrait pixels; rotate afterwards with sips -r 270
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    @MainActor
    func testFirstRunToResultsThenRelaunchKeepsProgress() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES", "-autopilot", "YES"]
        app.launch()
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20), cont.isHittable { cont.tap() }
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 120), "first launch did not reach the run")

        // Found by label: the container's "controls" identifier overrides the pedals' own identifiers.
        XCTAssertTrue(app.buttons["Gas pedal"].waitForExistence(timeout: 30), "gas pedal is not an accessible button")
        XCTAssertTrue(app.buttons["Brake pedal"].exists, "brake pedal is not an accessible button")
        // The first prompt shows with the countdown; let it settle for the screenshot.
        _ = app.staticTexts["Hold to drive"].waitForExistence(timeout: 10)
        shot("T-031-tutorial")
        // Pause and resume work mid-run.
        if ProcessInfo.processInfo.environment["SLICE_SHOTS_DIR"] != nil { Thread.sleep(forTimeInterval: 25) }
        shot("T-031-driving")
        app.buttons["Pause"].waitUntilHittable("Pause button")
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 30), "pause menu did not open")
        XCTAssertTrue(app.buttons["Resume"].isHittable, "Resume is clipped off screen")
        XCTAssertTrue(app.buttons["Quit"].exists)
        shot("T-031-pause")
        app.buttons["Resume"].tap()

        // The DEBUG autopilot drives r1s1 to a real finish (about 285 simulated seconds, no penalties).
        let results = app.descendants(matching: .any)["results"]
        XCTAssertTrue(results.waitForExistence(timeout: 450), "run never reached results")
        XCTAssertFalse(app.staticTexts["Out of time"].exists, "the autopilot ran out of time instead of finishing")
        XCTAssertTrue(app.staticTexts["Finished"].waitForExistence(timeout: 10), "results do not show a finished run")
        shot("T-031-results")
        app.buttons["Next"].tap()
        let coins = app.descendants(matching: .any)["menuCoins"]
        XCTAssertTrue(coins.waitForExistence(timeout: 20))
        let coinsLabel = coins.label
        let bestLabel = app.descendants(matching: .any)["menuBest"].label
        XCTAssertNotEqual(coinsLabel, "Coins 0", "the run's Coins were not saved")
        XCTAssertTrue(bestLabel.hasPrefix("Best time "),
                       "a finished run must leave a best time: \(bestLabel)")
        shot("T-031-menu")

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
