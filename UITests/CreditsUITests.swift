// Owner: platform-ui-engineer (T-039; outside the usual paths, qa-engineer may adopt).
import XCTest

final class CreditsUITests: XCTestCase {
    private let osm = "Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright"

    /// The splash is held (debug flag) so a slow launch cannot let the 5 s auto-dismiss remove the credit first.
    @MainActor
    func testSplashShowsOSMAttributionAndDismisses() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES", "-holdSplash", "YES"]; app.launch()
        XCTAssertTrue(app.staticTexts[osm].waitForExistence(timeout: 45), "OSM credit missing on splash")
        let cont = app.buttons["creditsContinue"]
        cont.waitUntilHittable("creditsContinue")
        cont.tap()
        XCTAssertTrue(app.staticTexts["rootTitle"].waitForExistence(timeout: 30))
    }

    /// Release behaviour: with no hold flag the splash closes by itself.
    @MainActor
    func testSplashAutoDismisses() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiFreshSave", "YES"]; app.launch()
        XCTAssertTrue(app.staticTexts["rootTitle"].waitForExistence(timeout: 45), "splash did not close by itself")
    }

    @MainActor
    func testAboutDataLicencesListsOSMAttribution() throws {
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES"])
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
