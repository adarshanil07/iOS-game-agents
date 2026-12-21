// Owner: platform-ui-engineer (T-067). Pause and resume 20 times, and the wait every UI test uses before tapping Pause.
import XCTest

extension XCUIElement {
    /// Waits until the element exists and has a real hit point (not {-1, -1}), then fails with `message` if the time
    /// runs out. Under heavy CPU load the tree can list a button long before its frame is laid out.
    @MainActor
    func waitUntilHittable(timeout: TimeInterval = 30, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        // Own poll (0.1 s): XCTNSPredicateExpectation only re-checks about once a second, which made 20 rounds slow.
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if exists && isHittable { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("\(message) (not hittable after \(Int(timeout)) s)", file: file, line: line)
    }
}

extension XCUIApplication {
    /// Shared launch (T-113): holds the splash (debug flag, no 5 s auto-dismiss racing the tap), waits until
    /// Continue is hittable, taps it and waits for the splash to go. The button is outside the scroll view, so it
    /// is hittable as soon as the credits load.
    @MainActor
    func launchPastSplash(_ extraArguments: [String] = [], file: StaticString = #filePath, line: UInt = #line) {
        launchArguments = extraArguments + ["-holdSplash", "YES"]
        launch()
        let cont = buttons["creditsContinue"]
        XCTAssertTrue(cont.waitForExistence(timeout: 30), "splash Continue missing", file: file, line: line)
        cont.waitUntilHittable("creditsContinue")
        cont.tap()
        XCTAssertTrue(otherElements["creditsSplash"].waitForNonExistence(timeout: 10),
                      "splash did not close after Continue", file: file, line: line)
    }
}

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
