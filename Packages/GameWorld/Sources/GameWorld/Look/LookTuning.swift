// Owner: gameplay-engineer. Look values for lighting, sky and haze (ART_STYLE section 2). Proposed for
// data/tuning/look.json in docs/reports/T-107-look-proposal.json; until the designer moves them, these are the source.
import simd

struct LookTuning: Sendable, Equatable {
    var sunElevationDegrees: Float = 40
    /// Compass-style yaw of the sun around the world (0 = from +Z).
    var sunAzimuthDegrees: Float = -35
    var sunColour = SIMD3<Float>(1.0, 0.945, 0.863)   // #FFF1DC
    var sunIntensity: Float = 2600
    var shadowDistanceMetres: Float = 60
    var shadowDepthBias: Float = 2
    /// ImageBasedLightComponent intensity exponent (2^x).
    var iblIntensityExponent: Float = 0
    var hazeStartMetres: Float = 250
    var hazeFullMetres: Float = 700
    var skyZenith = SIMD3<Float>(0.561, 0.706, 0.863) // #8FB4DC
    var skyHorizon = SIMD3<Float>(0.835, 0.863, 0.886) // #D5DCE2
    var groundBounce = SIMD3<Float>(0.40, 0.44, 0.36)

    static let london = LookTuning()

    /// Unit vector from the ground toward the sun.
    var towardSun: SIMD3<Float> {
        let el = sunElevationDegrees * .pi / 180, az = sunAzimuthDegrees * .pi / 180
        return SIMD3(cos(el) * sin(az), sin(el), cos(el) * cos(az))
    }
}
