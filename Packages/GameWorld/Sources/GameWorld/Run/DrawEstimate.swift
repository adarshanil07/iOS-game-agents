// Owner: gameplay-engineer. RealityKit has no draw-call counter; this adds up mesh parts (one draw each) instead.
@MainActor
enum DrawEstimate {
    /// Always-on effects in the worst case: the sky dome, the camera flash and every speed line.
    static var effectDraws: Int { 1 + 1 + SpeedLines.count }

    /// - Parameters:
    ///   - tileParts: world mesh parts in view (`BuiltWorld.visible`).
    ///   - vehicles: traffic and police entities alive, not counting the player.
    ///   - partsPerVehicle: mesh parts of one vehicle model (1 after `MaterialMerge`).
    ///   - propParts: mesh parts of the signs, cameras and vans that exist.
    static func total(tileParts: Int, vehicles: Int, partsPerVehicle: Int, propParts: Int) -> Int {
        tileParts + (vehicles + 1) * partsPerVehicle + propParts + effectDraws
    }
}
