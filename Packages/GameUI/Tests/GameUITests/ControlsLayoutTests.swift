// Owner: platform-ui-engineer. T-132: in button steering the HUD cluster sits above the LEFT/RIGHT pads.
import CoreGraphics
import Testing
@testable import GameUI

@MainActor @Suite struct ControlsLayoutTests {
    @Test func clusterFrameDoesNotIntersectPadsAtAnyScale() throws {
        let pedals = try TestData.tuning().controls.pedals
        let height: CGFloat = 375   // smallest landscape height
        for scale in pedals.sizeScaleOptions {
            let d = SteerPadLayout.padDiameter(pedals: pedals, scale: scale)
            let pads = CGRect(x: 0, y: height - pedals.safeAreaInsetPoints / 2 - d, width: 2 * d + 16, height: d)
            let clearance = SteerPadLayout.clusterBottomClearance(pedals: pedals, scale: scale)
            let clusterBottom = height - clearance
            #expect(clusterBottom < pads.minY)
            #expect(clusterBottom > 0)
        }
    }
}
