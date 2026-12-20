// Owner: platform-ui-engineer (T-039; outside the usual paths, qa-engineer may adopt).
import XCTest

final class CreditsUITests: XCTestCase {
    private let osm = "Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright"

    @MainActor
    func testSplashShowsOSMAttributionAndDismisses() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES"]; app.launch()
        XCTAssertTrue(app.staticTexts[osm].waitForExistence(timeout: 20), "OSM credit missing on splash")
        // The splash auto-dismisses after 5 s; tolerate it closing before the tap.
        let cont = app.buttons["creditsContinue"]
        if cont.exists && cont.isHittable { cont.tap() }
        XCTAssertTrue(app.staticTexts["rootTitle"].waitForExistence(timeout: 20))
    }

    @MainActor
    func testAboutDataLicencesListsOSMAttribution() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES"]; app.launch()
        let cont = app.buttons["creditsContinue"]
        if cont.waitForExistence(timeout: 5) && cont.isHittable { cont.tap() }  // may already have timed out
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 30))
        pause.waitUntilHittable("Pause button")
        let settings = app.buttons["Settings"]
        for _ in 0..<3 where !settings.exists {
            pause.tap()
            _ = settings.waitForExistence(timeout: 5)
        }
        settings.tap()
        let link = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Data licences")).firstMatch
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 30))
        for _ in 0..<8 where !link.exists { app.collectionViews.firstMatch.swipeUp() }
        link.tap()
        XCTAssertTrue(app.staticTexts[osm].waitForExistence(timeout: 30), "OSM credit missing in Data licences")
        XCTAssertTrue(app.staticTexts["cameraNote"].exists)
    }
}
