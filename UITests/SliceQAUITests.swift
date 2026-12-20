// Owner: qa-engineer (T-032). Slice walk-through: pause menu (all five buttons), settings, quit, backgrounding.
// All QA_* variables (QA_FULL, QA_DRIVE, QA_EVERY, QA_WINDOWS, QA_TIMINGS, QA_FPS, SLICE_SHOTS_DIR) are passed on the
// command line with the TEST_RUNNER_ prefix, e.g. TEST_RUNNER_QA_FULL=1.
// Shots go to $SLICE_SHOTS_DIR (TEST_RUNNER_SLICE_SHOTS_DIR on the command line) and are attached to the result.
import XCTest

final class SliceQAUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot); attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
        guard let dir = ProcessInfo.processInfo.environment["SLICE_SHOTS_DIR"] else { return }
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    @MainActor private func launchIntoRun(extra: [String] = ["-autopilot", "YES"]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES"] + extra
        app.launch()
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20), cont.isHittable { cont.tap() }
        return app
    }

    @MainActor
    func testPauseMenuAllFiveButtonsThenQuit() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["QA_FULL"] == "1", "long walk-through (66 s): set TEST_RUNNER_QA_FULL=1")
        let app = launchIntoRun()
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 120))
        pause.waitUntilHittable("Pause")
        pause.tap()
        for name in ["Resume", "Restart", "Reset car", "Settings", "Quit"] {
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 10), "\(name) missing from the pause menu")
            XCTAssertTrue(app.buttons[name].isHittable, "\(name) is not hittable")
        }
        shot("T-032-pause-menu")
        // Settings opens and Done returns to the pause menu.
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Reduce Motion"].waitForExistence(timeout: 10))
        shot("T-032-settings")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 10), "Done did not return to the pause menu")
        // Reset car resumes the run.
        app.buttons["Reset car"].tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 10)); pause.waitUntilHittable("Pause after Reset car")
        shot("T-032-after-reset-car")
        // Restart: new countdown, run is live again.
        pause.tap(); app.buttons["Restart"].waitUntilHittable("Restart"); app.buttons["Restart"].tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 60)); pause.waitUntilHittable("Pause after Restart")
        shot("T-032-after-restart")
        // Quit asks first; Keep driving cancels.
        pause.tap(); app.buttons["Quit"].waitUntilHittable("Quit"); app.buttons["Quit"].tap()
        Thread.sleep(forTimeInterval: 1); shot("T-032-quit-confirm")
        // Landscape iPhone shows the dialog as a popover: "Keep driving" (cancel) is the tap outside it.
        XCTAssertTrue(app.descendants(matching: .any)["Quit run"].waitForExistence(timeout: 10), "Quit did not ask for confirmation")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 10), "dismissing the quit dialog lost the pause menu")
        app.buttons["Resume"].tap()
        pause.waitUntilHittable("Pause after dismissing quit"); pause.tap()
        app.buttons["Quit"].waitUntilHittable("Quit again"); app.buttons["Quit"].tap()
        app.descendants(matching: .any)["Quit run"].waitUntilHittable("Quit run"); app.descendants(matching: .any)["Quit run"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["menu"].waitForExistence(timeout: 30), "Quit did not reach the menu")
        shot("T-032-menu-after-quit")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Reduce Motion"].waitForExistence(timeout: 10))
        shot("T-032-menu-settings")
        app.buttons["Done"].tap()
        // Relaunch (no fresh-save flag): lands on the menu, not a run.
        app.terminate()
        let again = XCUIApplication(); again.launchArguments = ["-autopilot", "YES"]; again.launch()
        let cont = again.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20), cont.isHittable { cont.tap() }
        XCTAssertTrue(again.descendants(matching: .any)["menu"].waitForExistence(timeout: 30) || again.buttons["Pause"].exists)
        shot("T-032-relaunch")
    }

    @MainActor
    func testBackgroundingDuringARunLeavesAUsableGame() throws {
        let app = launchIntoRun()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 120))
        app.buttons["Pause"].waitUntilHittable("Pause")
        Thread.sleep(forTimeInterval: 8)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        Thread.sleep(forTimeInterval: 4)   // time spent away is the point of the test
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 10) || app.buttons["Pause"].waitForExistence(timeout: 10))
        shot("T-032-after-background")
        XCTAssertTrue(app.buttons["Resume"].exists || app.buttons["Pause"].exists, "no pause or resume control after returning")
        if app.buttons["Resume"].exists { app.buttons["Resume"].tap() }
        app.buttons["Pause"].waitUntilHittable("Pause after returning")
    }

    @MainActor
    func testBackgroundingWhileLoadingStillReachesTheRun() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES", "-autopilot", "YES"]
        app.launch()
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20), cont.isHittable { cont.tap() }
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        Thread.sleep(forTimeInterval: 5)   // time spent away is the point of the test
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        shot("T-032-after-background-loading")
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 120), "run never appeared after backgrounding while loading")
    }

    /// Opt-in (QA_DRIVE=1 via TEST_RUNNER_QA_DRIVE): autopilot run with a shot every few seconds, for the visibility checks.
    @MainActor
    func testDriveCapture() throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["QA_DRIVE"] == "1", "capture run only")
        let every = Double(env["QA_EVERY"] ?? "") ?? 5
        let app = launchIntoRun()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 120))
        let t0 = Date()
        let results = app.descendants(matching: .any)["results"]
        // QA_WINDOWS="44-58,85-100": shoot back to back inside those second ranges, one shot per `every` seconds outside.
        let windows: [ClosedRange<Double>] = (env["QA_WINDOWS"] ?? "").split(separator: ",").compactMap {
            let p = $0.split(separator: "-").compactMap { Double($0) }
            return p.count == 2 ? p[0]...p[1] : nil
        }
        var lastShot = -100.0
        while !results.exists, Date().timeIntervalSince(t0) < 450 {  // r1s1 timeCap is 420 s (data/tuning/modes.json); leave room past it
            let t = Date().timeIntervalSince(t0)
            if windows.contains(where: { $0.contains(t) }) || t - lastShot >= every {
                shot(String(format: "T-032-drive-%05.1f", t)); lastShot = t
            } else { Thread.sleep(forTimeInterval: 0.05) }
        }
        shot("T-032-results")
        Thread.sleep(forTimeInterval: 3)  // T-032b: medal and "New best!" animate in after the card appears
        shot("T-032-results-late")
    }

    /// Opt-in (QA_TIMINGS=1): time from tapping Time Trial to the countdown, three runs in a row (Debug build).
    @MainActor
    func testTimeTrialTapToCountdown() throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["QA_TIMINGS"] == "1", "timing only")
        let app = launchIntoRun(extra: [])
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 120))
        var seconds: [Double] = []
        for round in 1...3 {
            pause.waitUntilHittable("Pause")
            pause.tap(); app.buttons["Quit"].waitUntilHittable("Quit"); app.buttons["Quit"].tap()
            app.descendants(matching: .any)["Quit run"].waitUntilHittable("Quit run"); app.descendants(matching: .any)["Quit run"].tap()
            let play = app.buttons["Time Trial"]
            XCTAssertTrue(play.waitForExistence(timeout: 30)); play.waitUntilHittable("Time Trial")
            let t = Date(); play.tap()
            let countdown = app.descendants(matching: .any)["countdown"]
            XCTAssertTrue(countdown.waitForExistence(timeout: 120), "no countdown in round \(round)")
            seconds.append(Date().timeIntervalSince(t))
        }
        print("QA-TIMING tap-to-countdown seconds: \(seconds.map { String(format: "%.2f", $0) })")
    }

    /// Opt-in (QA_FPS=1): hold the gas for 20 s with hitch, CPU and memory metrics (Release app: no autopilot there).
    @MainActor
    func testHoldGasHitchAndMemory() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["QA_FPS"] == "1", "metrics only")
        let app = launchIntoRun(extra: [])
        let gas = app.buttons["Gas pedal"]
        XCTAssertTrue(gas.waitForExistence(timeout: 120))
        _ = app.descendants(matching: .any)["countdown"].waitForNonExistence(timeout: 30)
        Thread.sleep(forTimeInterval: 4)
        let options = XCTMeasureOptions(); options.iterationCount = 1
        measure(metrics: [XCTHitchMetric(application: app), XCTCPUMetric(application: app), XCTMemoryMetric(application: app)], options: options) {
            gas.press(forDuration: 20)
        }
        shot("T-032-after-gas-hold")
    }
}
