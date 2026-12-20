// Owner: platform-ui-engineer. T-031: the pedals can be driven without touch (VoiceOver / Switch Control).
// Hosted SwiftUI accessibility elements are not readable in a unit test, so this covers the hold logic that both
// touch and the accessibility activation use; SliceFlowTests checks the button, its label and its trait on screen.
import Testing
@testable import GameUI

@MainActor @Suite struct PedalAccessibilityTests {
    @Test func activationTogglesTheHoldAndReportsEachChange() {
        var hold = PedalHold()
        #expect(hold.toggle() == true)
        #expect(hold.held)
        #expect(hold.toggle() == false)
        #expect(!hold.held)
    }

    @Test func repeatedTouchStatesDoNotReportAgain() {
        var hold = PedalHold()
        #expect(hold.set(true) == true)
        #expect(hold.set(true) == nil)
        #expect(hold.set(false) == false)
        #expect(hold.set(false) == nil)
    }

    @Test func releasingWhilePausedClearsAnActivatedHold() {
        var hold = PedalHold()
        _ = hold.toggle()
        #expect(hold.set(false) == false)
        #expect(hold.toggle() == true)
    }
}
