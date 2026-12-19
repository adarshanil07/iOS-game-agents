import CoreContracts
import Testing
@testable import GameUI

@Suite struct HUDFormattingTests {
    @Test func clock() {
        #expect(HUDFormatting.clock(0) == "0:00.0")
        #expect(HUDFormatting.clock(65.34) == "1:05.3")
        #expect(HUDFormatting.clock(599.99) == "9:59.9")
        #expect(HUDFormatting.clock(-5) == "0:00.0")
        #expect(HUDFormatting.clock(.nan) == "0:00.0")
        #expect(HUDFormatting.clock(.infinity) == "0:00.0")
    }

    @Test func resultTime() {
        #expect(HUDFormatting.resultTime(131.456) == "2:11.46")
        #expect(HUDFormatting.resultTime(59.999) == "1:00.00")
    }

    @Test func penaltiesAndPoints() {
        #expect(HUDFormatting.penalties(0) == nil)
        #expect(HUDFormatting.penalties(4) == "+4.0 s")
        #expect(HUDFormatting.points(12450) == "12,450")
        #expect(HUDFormatting.points(-3) == "0")
    }

    @Test func chainText() {
        #expect(HUDFormatting.chain(count: 0, multiplier: 1) == nil)
        #expect(HUDFormatting.chain(count: 3, multiplier: 2.5) == "Chain 3  x2.5")
        #expect(HUDFormatting.chain(count: 2, multiplier: 2) == "Chain 2  x2")
    }

    @Test func cameraText() {
        #expect(HUDFormatting.cameraDistance(184) == "180 m")
        #expect(HUDFormatting.cameraDistance(-4) == "0 m")
        let w = CameraWarning(camera: "c", type: .fixedSpeed, distanceMetres: 96, limitMph: 50)
        #expect(HUDFormatting.cameraWarning(w) == "Speed camera 100 m · 50 mph")
    }

    @Test func speedAndAccessibility() {
        #expect(HUDFormatting.speed(-4) == "0")
        #expect(HUDFormatting.speedAccessibility(speed: 60, limit: 50, over: true).contains("over the limit"))
        #expect(!HUDFormatting.speedAccessibility(speed: 40, limit: 50, over: false).contains("over"))
    }

    @Test func overLimitUsesEnforcementRule() throws {
        let t = try TestData.tuning().tolerance
        #expect(!t.isOver(speedMph: 57, limitMph: 50))   // limit 50: offence above 57
        #expect(t.isOver(speedMph: 58, limitMph: 50))
    }

    @Test func medalAndOutcomeNames() {
        #expect(HUDFormatting.medalName(.gold) == "Gold")
        #expect(HUDFormatting.medalName(nil) == "No medal")
        #expect(HUDFormatting.outcomeTitle(.outOfTime) == "Out of time")
        #expect(HUDFormatting.penaltyName(Penalty(reason: .ticket("c", .speeding), atTick: 0, timeSeconds: 2, coinFine: 5)) == "Speeding ticket")
    }

    @Test func paletteModesAndFailClosed() throws {
        let hud = try TestData.tuning().hud
        let off = try #require(HUDPalette(tuning: hud, mode: "off"))
        #expect(off.good == RGB(hex: "#2F7DE1"))
        let tri = try #require(HUDPalette(tuning: hud, mode: "tritanopia"))
        #expect(tri.good != off.good)
        #expect(tri.good == RGB(hex: "#00858C") && tri.warning == RGB(hex: "#FF5A36"))   // from hud.json
        #expect(HUDPalette(tuning: hud, mode: "rainbow") == nil)
        #expect(RGB(hex: "nope") == nil)
        #expect(RGB(hex: "#FFFFFF") == RGB(r: 1, g: 1, b: 1))
    }

    @Test func snapshotOverLimitAndPromptsFromPreview() {
        let hud = HUDSnapshot.previewSpeeding
        #expect(hud.speedMph == 65 && hud.limitMph == 50)
        #expect(hud.prompts.resetOffered)
    }
}
