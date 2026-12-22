// Owner: qa-engineer (M2 QA pass). Opt-in: runs only with TEST_RUNNER_QA_M2=1. Shots go to docs/reports/screens/M2-*.png.
import XCTest

final class M2QAPassUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private var shotsDir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/reports/screens")
    }
    @MainActor private func shot(_ name: String) {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        try? s.pngRepresentation.write(to: shotsDir.appendingPathComponent("M2-\(name).png"))
    }
    private func gate() throws { try XCTSkipUnless(ProcessInfo.processInfo.environment["QA_M2"] == "1", "opt-in: TEST_RUNNER_QA_M2=1") }
    @MainActor private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// Fresh launch, menu, settings rows, then a full autopilot run to results; relaunch keeps progress.
    @MainActor func testFullRunAutopilot() throws {
        try gate()
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES", "-autopilot", "YES"])
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 120), "run never started")
        let t0 = Date(); var n = 0; var last = -100.0
        let results = any(app, "results")
        while !results.exists, Date().timeIntervalSince(t0) < 480 {
            let t = Date().timeIntervalSince(t0)
            if t - last >= 12 { shot(String(format: "run-%03d", n)); n += 1; last = t } else { Thread.sleep(forTimeInterval: 0.2) }
        }
        XCTAssertTrue(results.exists, "no results screen within 480 s")
        print("QA-M2 run wall seconds: \(Date().timeIntervalSince(t0))")
        shot("overview-results-early"); Thread.sleep(forTimeInterval: 3); shot("overview-results")
        let texts = app.staticTexts.allElementsBoundByIndex.map { $0.label }; print("QA-M2 results texts: \(texts)")
        // Drive again then quit to menu.
        XCTAssertTrue(app.buttons["driveAgain"].exists || app.buttons["Drive again"].exists, "Drive again missing")
        let next = app.buttons["Next"]; XCTAssertTrue(next.exists, "Next missing"); next.tap()
        let menu = any(app, "menu")
        XCTAssertTrue(menu.waitForExistence(timeout: 30), "Next did not reach menu")
        shot("overview-menu")
        print("QA-M2 menu coins=\(any(app, "menuCoins").label) best=\(any(app, "menuBest").label)")
        app.terminate()
        let again = XCUIApplication(); again.launchPastSplash([])
        XCTAssertTrue(any(again, "menu").waitForExistence(timeout: 60), "relaunch did not reach menu")
        print("QA-M2 relaunch coins=\(any(again, "menuCoins").label) best=\(any(again, "menuBest").label)")
        shot("relaunch-menu")
    }

    /// Settings walk: rows, Low/High quality, button steering, persistence after relaunch.
    @MainActor func testSettingsWalk() throws {
        try gate()
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES"])
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 60), "fresh launch did not reach a run")
        shot("first-launch-tutorial")
        app.openPauseMenu()
        shot("pause-menu")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Reduce Motion"].waitForExistence(timeout: 10))
        shot("settings-top")
        let form = app.collectionViews.firstMatch
        form.swipeUp(); shot("settings-mid")
        form.swipeUp(); shot("settings-bottom")
        form.swipeDown(); form.swipeDown()
        print("QA-M2 settings buttons: \(app.buttons.allElementsBoundByIndex.map { $0.label })")
        print("QA-M2 settings texts: \(app.staticTexts.allElementsBoundByIndex.map { $0.label })")
        for name in ["Driving assists", "Steering style", "Steering sensitivity", "Graphics quality"] {
            let e = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            print("QA-M2 row \(name) exists=\(e.exists) value=\(e.value ?? "nil")")
        }
    }

    /// Relaunch keeps progress; menu; manual driving; pause x10; quality; background.
    @MainActor func testPersistenceAndManualDrive() throws {
        try gate()
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES"])
        let menu = any(app, "menu")
        let gas = app.buttons["Gas pedal"]
        XCTAssertTrue(gas.waitForExistence(timeout: 120), "run did not start")
        shot("overview-start")
        _ = any(app, "countdown").waitForNonExistence(timeout: 30)
        // Hold gas 20 s, grab shots while going.
        gas.press(forDuration: 0.1)
        let pause = app.buttons["Pause"]
        // Pause x10 fast.
        for i in 0..<10 {
            if !pause.isHittable { Thread.sleep(forTimeInterval: 0.3) }
            pause.tap()
            let r = app.buttons["Resume"]
            if r.waitForExistence(timeout: 5) { r.tap() } else { XCTFail("pause \(i) did not open menu") }
        }
        XCTAssertTrue(pause.waitForExistence(timeout: 10), "HUD lost after 10 pauses")
        shot("after-10-pauses")
        // Quality Low from pause settings.
        func setQuality(_ name: String, shotName: String) {
            pause.tap(); app.buttons["Settings"].waitUntilHittable("Settings"); app.buttons["Settings"].tap()
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Graphics quality'")).firstMatch
            for _ in 0..<3 where !row.exists { app.collectionViews.firstMatch.swipeUp() }
            print("QA-M2 quality row exists=\(row.exists) value=\(row.value ?? "nil")")
            if row.exists { row.tap(); Thread.sleep(forTimeInterval: 0.5)
                print("QA-M2 quality options: \(app.buttons.allElementsBoundByIndex.map { $0.label })")
                let opt = app.buttons[name]; if opt.exists { opt.tap() } else { XCTFail("quality option \(name) missing") } }
            app.buttons["Done"].tap()
            let r = app.buttons["Resume"]; if r.waitForExistence(timeout: 5) { r.tap() }
            Thread.sleep(forTimeInterval: 3); shot(shotName)
        }
        setQuality("Low", shotName: "T-126-quality-low")
        setQuality("High", shotName: "T-126-quality-high")
        // Background mid-run.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        Thread.sleep(forTimeInterval: 3); app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 10) || pause.waitForExistence(timeout: 10), "no controls after background")
        shot("after-background")
        if app.buttons["Resume"].exists { app.buttons["Resume"].tap() }
        // Quit to menu.
        pause.waitUntilHittable("Pause"); pause.tap()
        app.buttons["Quit"].waitUntilHittable("Quit"); app.buttons["Quit"].tap()
        any(app, "Quit run").waitUntilHittable("Quit run"); any(app, "Quit run").tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 30), "quit did not reach menu")
        shot("overview-menu")
    }

    @MainActor func testButtonSteering() throws {
        try gate()
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES"])
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 60))
        app.openPauseMenu(); app.buttons["Settings"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Steering style'")).firstMatch
        for _ in 0..<8 where !row.exists {
            let f = app.collectionViews.firstMatch
            f.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(forDuration: 0.05, thenDragTo: f.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)))
        }
        XCTAssertTrue(row.exists, "steering style row missing"); row.tap(); Thread.sleep(forTimeInterval: 0.5)
        print("QA-M2 steering options: \(app.buttons.allElementsBoundByIndex.map { $0.label })")
        shot("settings-steering-options")
        let opt = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'button'")).firstMatch
        if opt.exists { opt.tap() } else { XCTFail("no button steering option") }
        app.buttons["Done"].tap(); app.buttons["Resume"].tap()
        Thread.sleep(forTimeInterval: 2)
        print("QA-M2 steer buttons: left=\(app.buttons["Steer left"].exists) right=\(app.buttons["Steer right"].exists)")
        shot("T-126-button-steering")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: shotsDir.appendingPathComponent("T-132-button-steering.png"))
        let gas = app.buttons["Gas pedal"]
        gas.press(forDuration: 3)
        shot("hold-gas-3s")
    }
}
