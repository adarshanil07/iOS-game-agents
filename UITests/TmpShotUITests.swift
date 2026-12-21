import XCTest
final class TmpShotUITests: XCTestCase {
    @MainActor
    func testShots() throws {
        for (preset, name) in [("Charlie Brown's", "T-100-charlie-browns"), ("Start", "T-100-start")] {
            let app = XCUIApplication()
            app.launchArguments = ["-worldPreview", "YES", "-worldFullscreen", "YES", "-worldPreviewHideUI", "YES", "-worldPreviewPreset", preset]
            XCUIDevice.shared.orientation = .portrait
            app.launch()
            let cont = app.buttons["creditsContinue"]
            if cont.waitForExistence(timeout: 20), cont.isHittable { cont.tap() }
            Thread.sleep(forTimeInterval: 20); try "x".write(toFile: "/private/tmp/claude-501/s/618933590336/scratchpad/ready", atomically: true, encoding: .utf8)
            Thread.sleep(forTimeInterval: 12)
            app.terminate()
        }
    }
}
