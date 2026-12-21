// Owner: qa-engineer (starter written by technical-architect in T-003).
import XCTest

final class LaunchSmokeTests: XCTestCase {
    @MainActor
    func testAppLaunchesIntoTheWorld() throws {
        let app = XCUIApplication()
        app.launchPastSplash(["-uiFreshSave", "YES"])
        XCTAssertTrue(app.staticTexts["rootTitle"].waitForExistence(timeout: 20), "root view did not appear")
    }
}
