// Owner: gameplay-engineer (T-023). Plan-view box overlap for car-to-car contact.
import CoreContracts

/// A vehicle's footprint on the ground plane: centre, forward and right unit vectors, half sizes.
struct FootprintBox: Sendable {
    var centre: Vec2
    var forward: Vec2
    var right: Vec2
    var halfLength: Double
    var halfWidth: Double

    init(_ v: VehicleState) {
        centre = Plan.xz(v.pose.position)
        forward = DMath.forward(yaw: v.pose.yaw)
        right = DMath.right(yaw: v.pose.yaw)
        halfLength = v.size.x / 2
        halfWidth = v.size.y / 2
    }

    /// Smallest push that separates `self` from `other` (apply it to `self`), or nil if they do not overlap.
    /// Separating-axis test on the four box axes.
    func pushOut(of other: FootprintBox) -> Vec2? {
        let delta = centre - other.centre
        var bestDepth = Double.infinity
        var bestAxis = Vec2.zero
        // Returns false when this axis separates the boxes.
        func test(_ axis: Vec2) -> Bool {
            let along = dot(delta, axis)
            let depth = projectedRadius(axis) + other.projectedRadius(axis) - abs(along)
            if depth <= 0 { return false }
            if depth < bestDepth {
                bestDepth = depth
                bestAxis = along >= 0 ? axis : -axis
            }
            return true
        }
        guard test(forward), test(right), test(other.forward), test(other.right) else { return nil }
        return bestAxis * bestDepth
    }

    private func projectedRadius(_ axis: Vec2) -> Double {
        abs(dot(forward, axis)) * halfLength + abs(dot(right, axis)) * halfWidth
    }
}

@inline(__always) func dot(_ a: Vec2, _ b: Vec2) -> Double { a.x * b.x + a.y * b.y }
