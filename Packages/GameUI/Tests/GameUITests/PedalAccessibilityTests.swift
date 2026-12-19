// Owner: platform-ui-engineer. T-031: the pedals can be driven without touch (VoiceOver / Switch Control).
#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import GameUI

@MainActor @Suite struct PedalAccessibilityTests {
    private func find(_ object: Any, id: String, depth: Int = 0) -> NSObject? {
        guard depth < 12 else { return nil }
        if let o = object as? NSObject, o.accessibilityIdentifier == id { return o }
        let kids: [Any] = (object as? NSObject)?.accessibilityElements
            ?? ((object as? UIView)?.subviews ?? [])
        for k in kids { if let hit = find(k, id: id, depth: depth + 1) { return hit } }
        return nil
    }

    @Test func gasPedalIsAButtonWhoseActivationTogglesTheHold() throws {
        var holds: [Bool] = []
        let pedal = Pedal(title: "GAS", icon: "chevron.up.circle.fill", diameter: 100, tint: .green, highlighted: false,
                          reduceMotion: true, id: "gasPedal") { holds.append($0) }
        let host = UIHostingController(rootView: pedal)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let element = try #require(find(host.view as Any, id: "gasPedal"))
        #expect(element.accessibilityLabel == "Gas pedal")
        #expect(element.accessibilityTraits.contains(.button))
        #expect(element.accessibilityHint?.contains("accelerate") == true)
        #expect(element.accessibilityActivate())
        #expect(holds == [true])
        #expect(element.accessibilityActivate())
        #expect(holds == [true, false])
    }
}
#endif
