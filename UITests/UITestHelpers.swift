// Owner: platform-ui-engineer (T-067, T-113, T-114). Helpers shared by every UI test.
//
// Launch arguments the tests use (DEBUG builds read them; Release ignores them):
//   -uiFreshSave YES   start from an empty save (first run, tutorial on)
//   -autopilot YES     the DEBUG autopilot drives the run (r1s1 finishes in about 285 simulated seconds)
//   -holdSplash YES    the credits splash stays until Continue is tapped: no 5 s auto-dismiss racing the test.
//                      `launchPastSplash` adds it; a test that taps Continue itself must pass it too.
//   -uiScenario <id>   scripted HUD/results scene (DeviceCheckQAUITests)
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

    /// Taps Pause and waits for the pause menu. A tap can land while the main thread is busy with the world load and
    /// the first frames; if Resume has not appeared after a few seconds the tap is repeated (only while the menu is
    /// still closed, so a second tap never lands on the menu). Fails after 3 tries; Resume must be hittable.
    @MainActor
    func openPauseMenu(file: StaticString = #filePath, line: UInt = #line) {
        let pause = buttons["Pause"], resume = buttons["Resume"]
        for _ in 1...3 {
            pause.waitUntilHittable("Pause button", file: file, line: line)
            pause.tap()
            if resume.waitForExistence(timeout: 10) { resume.waitUntilHittable("Resume", file: file, line: line); return }
        }
        XCTFail("pause menu did not open after 3 taps", file: file, line: line)
    }
}
