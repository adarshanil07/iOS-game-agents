// Owner: technical-architect (contract, moved from GameCore/Math in T-093 / T-041; written by gameplay-engineer
// in T-023). Do not edit; ask the architect.
//
// Rule (ARCHITECTURE 5.1, D-A22): every module that feeds simulation state (CoreContracts, RoadNetwork, TrafficAI,
// PoliceAI, Enforcement, GameCore) uses DMath for trigonometry, never Foundation/libm `sin`, `cos`, `tan`, `atan`,
// `atan2`, `exp`, `log` or `pow`. Square root is fine (IEEE 754 defines it exactly). `DeterminismLintTests` enforces it.

/// sin, cos, tan and atan2 built only from + - * / and square root, which IEEE 754 defines exactly, so the
/// same input gives the same bits on every device and OS version (the system maths library does not promise
/// that). Accuracy is about 1e-11, plenty for headings and positions in metres.
public enum DMath {
    public static let pi = 3.141592653589793
    public static let twoPi = 6.283185307179586
    public static let halfPi = 1.5707963267948966
    /// Standard gravity, m/s^2 (a physical constant, not a tuning value).
    public static let standardGravity = 9.81

    /// Wraps an angle into [-pi, pi].
    public static func wrap(_ angle: Double) -> Double {
        guard angle.isFinite else { return 0 }
        return angle - (angle / twoPi).rounded(.toNearestOrEven) * twoPi
    }

    public static func sin(_ x: Double) -> Double {
        var a = wrap(x)
        if a > halfPi { a = pi - a } else if a < -halfPi { a = -pi - a }   // sin(pi - a) = sin(a)
        return horner(a, a * a)
    }

    private static func horner(_ a: Double, _ a2: Double) -> Double {
        // sin a = a (1 - a2/3! + a2^2/5! - ... + a2^9/19!)
        var r = 1.0 / 121_645_100_408_832_000.0     // 1/19!
        r = 1.0 / 355_687_428_096_000.0 - a2 * r    // 1/17!
        r = 1.0 / 1_307_674_368_000.0 - a2 * r      // 1/15!
        r = 1.0 / 6_227_020_800.0 - a2 * r          // 1/13!
        r = 1.0 / 39_916_800.0 - a2 * r             // 1/11!
        r = 1.0 / 362_880.0 - a2 * r                // 1/9!
        r = 1.0 / 5_040.0 - a2 * r                  // 1/7!
        r = 1.0 / 120.0 - a2 * r                    // 1/5!
        r = 1.0 / 6.0 - a2 * r                      // 1/3!
        r = 1.0 - a2 * r
        return a * r
    }

    public static func cos(_ x: Double) -> Double { sin(wrap(x) + halfPi) }

    public static func tan(_ x: Double) -> Double { sin(x) / cos(x) }

    /// Arc tangent in [-pi/2, pi/2].
    public static func atan(_ x: Double) -> Double {
        guard x.isFinite else { return x > 0 ? halfPi : -halfPi }
        let negative = x < 0
        var t = abs(x)
        var scale = 1.0
        var inverted = false
        if t > 1 { t = 1 / t; inverted = true }
        // atan t = 2 atan(t / (1 + sqrt(1 + t^2))), twice: |t| <= tan(pi/16).
        for _ in 0..<2 {
            t = t / (1 + (1 + t * t).squareRoot())
            scale *= 2
        }
        let t2 = t * t
        var r = 1.0 / 21.0
        r = 1.0 / 19.0 - t2 * r
        r = 1.0 / 17.0 - t2 * r
        r = 1.0 / 15.0 - t2 * r
        r = 1.0 / 13.0 - t2 * r
        r = 1.0 / 11.0 - t2 * r
        r = 1.0 / 9.0 - t2 * r
        r = 1.0 / 7.0 - t2 * r
        r = 1.0 / 5.0 - t2 * r
        r = 1.0 / 3.0 - t2 * r
        r = 1.0 - t2 * r
        var result = scale * t * r
        if inverted { result = halfPi - result }
        return negative ? -result : result
    }

    /// Angle of the vector (x, y) from the +x axis, in [-pi, pi], like the C `atan2(y, x)`.
    public static func atan2(_ y: Double, _ x: Double) -> Double {
        if x == 0 && y == 0 { return 0 }
        if x == 0 { return y > 0 ? halfPi : -halfPi }
        let a = atan(y / x)
        if x > 0 { return a }
        return y >= 0 ? a + pi : a - pi
    }

    /// Forward unit vector in plan view (x, z) for a yaw (see `Geometry.swift`: forward = (-sin yaw, -cos yaw)).
    public static func forward(yaw: Double) -> Vec2 { Vec2(-sin(yaw), -cos(yaw)) }
    /// Right-hand unit vector for a yaw.
    public static func right(yaw: Double) -> Vec2 { Vec2(cos(yaw), -sin(yaw)) }
}
