// Owner: platform-ui-engineer (T-067). Pause and resume 20 times. Shared helpers live in UITestHelpers.swift.
import XCTest

final class PauseUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// 20 pause/resume taps on a live run. `PAUSE_TIMINGS` (env, optional) prints the slowest wait for the report.
    @MainActor
    func testPauseAndResumeTwentyTimes() throws {
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES", "-autopilot", "YES"])
        let pause = app.buttons["Pause"], resume = app.buttons["Resume"]
        XCTAssertTrue(pause.waitForExistence(timeout: 120), "first launch did not reach the run")
        var slowest = 0.0
        let started = Date()
        for i in 1...20 {
            let t0 = Date()
            pause.waitUntilHittable("Pause, round \(i)")
            pause.tap()
            resume.waitUntilHittable("Resume, round \(i)")
            resume.tap()
            slowest = max(slowest, Date().timeIntervalSince(t0))
        }
        print("PAUSE-UITEST 20 rounds \(String(format: "%.1f", Date().timeIntervalSince(started))) s, slowest round \(String(format: "%.2f", slowest)) s")
        pause.waitUntilHittable("Pause after the last resume")
    }
}
