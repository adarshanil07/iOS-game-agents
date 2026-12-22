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

@MainActor @Suite struct HUDMessageSlotLayoutTests {
    /// Rects in HUD-area coordinates (the HUD adds 8 pt vertical and pedals.safeAreaInset/2 horizontal padding).
    @Test func buttonModeClusterNeverOverlapsATwoLineMessageSlot() throws {
        let t = try TestData.tuning()
        let pedals = t.controls.pedals
        let speed = t.hud.speedReadoutPoints
        let hPad = pedals.safeAreaInsetPoints / 2
        for height in [375.0, 393, 430] {
            for scale in pedals.sizeScaleOptions {
                for type in [1.0, 1.4] {
                    let clearance = SteerPadLayout.clusterBottomClearance(pedals: pedals, scale: scale)
                    let h = HUDLayout.clusterHeight(speedPoints: speed, typeScale: type)
                    let cluster = CGRect(x: hPad, y: height - 8 - clearance - h,
                                         width: HUDLayout.clusterWidth(speedPoints: speed, typeScale: type), height: h)
                    let inset = HUDLayout.messageLeadingInset(buttonSteer: true, speedPoints: speed, horizontalPadding: hPad)
                    let slot = CGRect(x: hPad + inset, y: HUDLayout.messageSlotTop,
                                      width: 100, height: HUDLayout.twoLineMessageHeight)
                    #expect(!cluster.intersects(slot), "height \(height) scale \(scale) type \(type)")
                    // The cluster also stays above the pads and on screen.
                    let padTop = height - SteerPadLayout.bottomPadding(pedals: pedals) - SteerPadLayout.padDiameter(pedals: pedals, scale: scale)
                    #expect(cluster.maxY < padTop)
                }
            }
        }
    }

    @Test func messageSlotKeepsAtLeast300PointsOfWidthOnA667PointLandscapeScreen() throws {
        let t = try TestData.tuning()
        let pedals = t.controls.pedals
        let speed = t.hud.speedReadoutPoints
        let hPad = pedals.safeAreaInsetPoints / 2
        let width = 667.0
        // The top-right score column (points 28 pt, chain 20 pt, line height ~1.25, 8 pt top padding, 2 pt spacing)
        // ends above the slot's top, so the slot only has to clear the right edge padding, not the score column.
        let scoreColumnBottom = 8.0 + 28 * 1.25 + 2 + 20 * 1.25
        #expect(scoreColumnBottom <= HUDLayout.messageSlotTop)
        for scale in pedals.sizeScaleOptions {
            for type in [1.0, 1.4] {
                let inset = HUDLayout.messageLeadingInset(buttonSteer: true, speedPoints: speed, horizontalPadding: hPad)
                let slotX = hPad + inset
                let remaining = width - slotX - hPad
                #expect(slotX >= hPad + HUDLayout.clusterWidth(speedPoints: speed, typeScale: type))
                #expect(remaining >= 300, "scale \(scale) type \(type) remaining \(remaining)")
            }
        }
    }

    @Test func dragModeKeepsTheMessageAtTheLeftEdge() throws {
        let t = try TestData.tuning()
        #expect(HUDLayout.messageLeadingInset(buttonSteer: false, speedPoints: t.hud.speedReadoutPoints, horizontalPadding: 12) == 0)
    }

    @Test func padsUseSteerPadLayoutSpacingAndPadding() throws {
        let pedals = try TestData.tuning().controls.pedals
        #expect(SteerPadLayout.bottomPadding(pedals: pedals) == pedals.safeAreaInsetPoints / 2)
        #expect(SteerPadLayout.leadingPadding(pedals: pedals) == pedals.safeAreaInsetPoints)
    }
}
