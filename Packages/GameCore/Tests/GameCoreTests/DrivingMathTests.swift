// Owner: gameplay-engineer (T-023). DMath: deterministic sin, cos, tan and atan2 with pinned vectors.
import Foundation
import Testing
@testable import GameCore

@Suite struct DrivingMathTests {
    @Test func pinnedValuesAreExact() {
        #expect(DMath.sin(0) == 0)
        #expect(abs(DMath.sin(DMath.pi / 6) - 0.5) < 1e-12)
        #expect(abs(DMath.sin(DMath.halfPi) - 1) < 1e-12)
        #expect(abs(DMath.cos(0) - 1) < 1e-12)
        #expect(abs(DMath.cos(DMath.pi / 3) - 0.5) < 1e-12)
        #expect(abs(DMath.cos(DMath.pi) + 1) < 1e-12)
        #expect(abs(DMath.tan(DMath.pi / 4) - 1) < 1e-12)
        #expect(abs(DMath.atan2(1, 1) - DMath.pi / 4) < 1e-12)
        #expect(abs(DMath.atan2(1, -1) - 3 * DMath.pi / 4) < 1e-12)
        #expect(abs(DMath.atan2(-1, -1) + 3 * DMath.pi / 4) < 1e-12)
        #expect(DMath.atan2(0, 0) == 0)
        #expect(DMath.atan2(2, 0) == DMath.halfPi)
        #expect(abs(DMath.atan2(0, -3) - DMath.pi) < 1e-12)
    }

    @Test func bitPatternsStayTheSameOnEveryDevice() {
        // Only + - * / and square root are used, so these bits must never change.
        let bits = [DMath.sin(1.0), DMath.cos(1.0), DMath.atan2(0.3, -0.7), DMath.tan(0.25)].map(\.bitPattern)
        #expect(bits == [0x3FEAED548F090CEE, 0x3FE14A280FB5068B, 0x4005E4C36CA0118A, 0x3FD05785A43C4C56])
    }

    @Test func agreesWithTheSystemLibraryAcrossTheCircle() {
        var worst = 0.0
        var x = -12.0
        while x <= 12 {
            worst = max(worst, abs(DMath.sin(x) - Foundation.sin(x)), abs(DMath.cos(x) - Foundation.cos(x)))
            x += 0.0137
        }
        #expect(worst < 1e-10)
        var angleWorst = 0.0
        for iy in -20...20 {
            for ix in -20...20 where ix != 0 || iy != 0 {
                let y = Double(iy) * 0.37, xx = Double(ix) * 0.41
                angleWorst = max(angleWorst, abs(DMath.atan2(y, xx) - Foundation.atan2(y, xx)))
            }
        }
        #expect(angleWorst < 1e-10)
    }

    @Test func wrapKeepsAnglesInOneTurn() {
        #expect(abs(DMath.wrap(3 * DMath.pi) - DMath.pi) < 1e-12 || abs(DMath.wrap(3 * DMath.pi) + DMath.pi) < 1e-12)
        #expect(abs(DMath.wrap(-0.5) + 0.5) < 1e-15)
        #expect(DMath.wrap(.nan) == 0)
    }

    @Test func forwardFollowsTheYawConvention() {
        let north = DMath.forward(yaw: 0)
        #expect(abs(north.x) < 1e-12 && abs(north.y + 1) < 1e-12)       // -Z is north
        let west = DMath.forward(yaw: DMath.halfPi)
        #expect(abs(west.x + 1) < 1e-12 && abs(west.y) < 1e-12)         // +pi/2 faces west (-X)
        let right = DMath.right(yaw: 0)
        #expect(abs(right.x - 1) < 1e-12)
    }
}
