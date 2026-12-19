// Owner: gameplay-engineer (T-026). GDD 5: limitTime = time to drive the section at exactly each posted limit.
import CoreContracts

public enum RouteLimitTime {
    /// Sum over the route carriageway roads of span length / span limit, unrounded. Nil if the roads give no time.
    public static func seconds(roads: [RoadData], mphToMps: Double) -> Double? {
        var total = 0.0
        for road in roads where road.role == .route {
            for span in road.speedLimits where span.mph > 0 {
                total += max(0, span.toMetres - span.fromMetres) / (Double(span.mph) * mphToMps)
            }
        }
        return total > 0 ? total : nil
    }
}
