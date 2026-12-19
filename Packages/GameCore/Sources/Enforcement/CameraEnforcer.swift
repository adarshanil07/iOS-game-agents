// Owner: gameplay-engineer. Starter stub from T-003; the cameras task implements GDD 4.6 here.
import CoreContracts

/// Road cameras and offences. Stub: no checks yet.
public struct CameraEnforcer: EnforcementModel {
    public init() {}
    public mutating func step(_ world: WorldTick, police: [VehicleState], rng: inout SeededGenerator) -> [GameEvent] { [] }
}
