// Owner: qa-engineer (T-032 part C). Layout and timing checks per device. Opt-in: TEST_RUNNER_QA_C=1.
// Shots go to $SLICE_SHOTS_DIR (TEST_RUNNER_SLICE_SHOTS_DIR). Debug build only (uses -uiScenario).
import XCTest

final class DeviceCheckQAUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private var enabled: Bool { ProcessInfo.processInfo.environment["QA_C"] == "1" }

    @MainActor private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: screenshot); a.name = name; a.lifetime = .keepAlways; add(a)
        guard let dir = ProcessInfo.processInfo.environment["SLICE_SHOTS_DIR"] else { return }
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    @MainActor private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES", "-holdSplash", "YES"] + extra
        if ProcessInfo.processInfo.environment["QA_PORTRAIT"] != "1" { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()
        return app
    }

    @MainActor private func toMenu(_ app: XCUIApplication, shotName: String? = nil) {
        if let n = shotName { Thread.sleep(forTimeInterval: 1.5); shot(n) }
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20) { cont.waitUntilHittable("creditsContinue"); cont.tap() }
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor func testC1_menuSettingsRunPauseQuit() throws {
        try XCTSkipUnless(enabled, "QA_C=1")
        let app = launch(["-autopilot", "YES"])
        toMenu(app, shotName: "c1-splash")
        _ = app.descendants(matching: .any)["loadingRun"].waitForExistence(timeout: 5); shot("c1-loading")
        _ = app.descendants(matching: .any)["countdown"].waitForExistence(timeout: 120); shot("c1-countdown")
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 60)); pause.waitUntilHittable("Pause")
        Thread.sleep(forTimeInterval: 4); shot("c1-hud")
        pause.tap()
        for n in ["Resume", "Restart", "Reset car", "Settings", "Quit"] {
            XCTAssertTrue(app.buttons[n].waitForExistence(timeout: 10), "\(n) missing")
            XCTAssertTrue(app.buttons[n].isHittable, "\(n) not hittable")
            let f = app.buttons[n].frame; print("QA-C button \(n) frame \(f)")
        }
        shot("c1-pause")
        app.buttons["Settings"].tap(); _ = app.switches["Reduce Motion"].waitForExistence(timeout: 10); shot("c1-pause-settings")
        app.buttons["Done"].tap()
        app.buttons["Quit"].waitUntilHittable("Quit"); app.buttons["Quit"].tap()
        Thread.sleep(forTimeInterval: 1); shot("c1-quit-confirm")
        let q = app.descendants(matching: .any)["Quit run"]; q.waitUntilHittable("Quit run"); q.tap()
        XCTAssertTrue(app.descendants(matching: .any)["menu"].waitForExistence(timeout: 30), "no menu after quit")
        shot("c1-menu")
        app.buttons["Settings"].tap(); _ = app.switches["Reduce Motion"].waitForExistence(timeout: 10); shot("c1-settings")
        app.buttons["Done"].tap()
        let play = app.buttons["Time Trial"]; XCTAssertTrue(play.waitForExistence(timeout: 20)); play.tap()
        _ = app.descendants(matching: .any)["countdown"].waitForExistence(timeout: 120)
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 60)); shot("c1-second-run-hud")
    }

    @MainActor func testC2_scenarios() throws {
        try XCTSkipUnless(enabled, "QA_C=1")
        for s in ["msgNearMiss", "msgCrash", "msgTicket", "msgWreck", "finishBanner", "results"] {
            let app = launch(["-uiScenario", s, "-uiHoldMessage", "YES"])
            toMenu(app)
            _ = app.buttons["Pause"].waitForExistence(timeout: 60)
            Thread.sleep(forTimeInterval: 1.0); shot("c2-\(s)")
            if s == "finishBanner" {
                _ = app.descendants(matching: .any)["results"].waitForExistence(timeout: 15); Thread.sleep(forTimeInterval: 1.5); shot("c2-finishBanner-results")
            }
            app.terminate()
        }
    }

    /// Item 7: banner length without captures (polling only), then with a capture every 0.1 s.
    @MainActor func testC3_bannerTiming() throws {
        try XCTSkipUnless(enabled, "QA_C=1")
        for withShots in [false, true, false] {
            let app = launch(["-uiScenario", "finishBanner"])
            let cont = app.buttons["creditsContinue"]
            if cont.waitForExistence(timeout: 20) { cont.waitUntilHittable("creditsContinue"); cont.tap() }
            let banner = app.descendants(matching: .any)["finishBanner"]
            var tShown: Date?; var tGone: Date?
            let end = Date().addingTimeInterval(60)
            while Date() < end {
                if banner.exists { if tShown == nil { tShown = Date() } }
                else if tShown != nil { tGone = Date(); break }
                if withShots && tShown != nil { _ = XCUIScreen.main.screenshot() }
                else { Thread.sleep(forTimeInterval: 0.05) }
            }
            if let a = tShown, let b = tGone { print("QA-C banner shots=\(withShots) seconds \(String(format: "%.2f", b.timeIntervalSince(a)))") }
            else { print("QA-C banner shots=\(withShots) not seen shown=\(tShown != nil)") }
            app.terminate()
        }
    }

    /// Item 3: drives whatever build is installed under the app's bundle id (Release or 9+), passing the Debug launch
    /// arguments, which must change nothing. Install the build first (simctl install), run with QA_C=1.
    @MainActor func testC4_installedBuildStartsARun() throws {
        try XCTSkipUnless(enabled, "QA_C=1")
        let app = XCUIApplication(bundleIdentifier: "com.adarshanil.londondrive")
        app.launchArguments = ["-uiFreshSave", "YES", "-autopilot", "YES", "-uiScenario", "results", "-uiHoldMessage", "YES", "-holdSplash", "YES"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        shot("c4-launch")
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 20) { cont.waitUntilHittable("creditsContinue"); cont.tap() }
        _ = app.descendants(matching: .any)["countdown"].waitForExistence(timeout: 120); shot("c4-countdown")
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 60), "no run HUD")
        Thread.sleep(forTimeInterval: 6); shot("c4-hud-6s")
        XCTAssertFalse(app.descendants(matching: .any)["results"].exists, "scenario argument changed the Release build")
        pause.waitUntilHittable("Pause"); pause.tap()
        for n in ["Resume", "Restart", "Reset car", "Settings", "Quit"] { XCTAssertTrue(app.buttons[n].waitForExistence(timeout: 10), "\(n) missing") }
        app.buttons["Quit"].tap(); let q = app.descendants(matching: .any)["Quit run"]; q.waitUntilHittable("Quit run"); q.tap()
        XCTAssertTrue(app.descendants(matching: .any)["menu"].waitForExistence(timeout: 30), "no menu")
        shot("c4-menu")
        let play = app.buttons["Time Trial"]; XCTAssertTrue(play.waitForExistence(timeout: 20)); play.tap()
        XCTAssertTrue(app.descendants(matching: .any)["countdown"].waitForExistence(timeout: 120), "second run did not start")
        shot("c4-second-run")
        XCTAssertTrue(pause.waitForExistence(timeout: 60))
    }

    /// Item 6: start a run from the menu, drive 10 s, quit, idle 6 s at the menu; QA_ROUNDS times. Memory is sampled
    /// from the shell (footprint on the app pid), the markers are printed with the wall clock.
    @MainActor func testC5_memoryRounds() throws {
        try XCTSkipUnless(enabled, "QA_C=1")
        let rounds = Int(ProcessInfo.processInfo.environment["QA_ROUNDS"] ?? "") ?? 3
        let app = launch(["-autopilot", "YES"])
        toMenu(app)
        let pause = app.buttons["Pause"]
        for r in 1...rounds {
            print("QA-C mem round \(r) start \(Int(Date().timeIntervalSince1970))")
            if r > 1 { let play = app.buttons["Time Trial"]; XCTAssertTrue(play.waitForExistence(timeout: 30)); play.tap() }
            XCTAssertTrue(pause.waitForExistence(timeout: 120)); Thread.sleep(forTimeInterval: 10)
            print("QA-C mem round \(r) in-run \(Int(Date().timeIntervalSince1970))")
            pause.waitUntilHittable("Pause"); pause.tap()
            app.buttons["Quit"].waitUntilHittable("Quit"); app.buttons["Quit"].tap()
            let q = app.descendants(matching: .any)["Quit run"]; q.waitUntilHittable("Quit run"); q.tap()
            XCTAssertTrue(app.descendants(matching: .any)["menu"].waitForExistence(timeout: 30))
            Thread.sleep(forTimeInterval: 6)
            print("QA-C mem round \(r) menu \(Int(Date().timeIntervalSince1970))")
        }
        Thread.sleep(forTimeInterval: Double(ProcessInfo.processInfo.environment["QA_TAIL"] ?? "") ?? 0)  // keeps the app alive for `leaks`
    }
}
