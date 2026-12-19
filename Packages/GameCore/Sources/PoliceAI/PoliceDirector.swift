// Owner: gameplay-engineer. Starter stub from T-003; the police task (v1) implements GDD 4.7 here.
import CoreContracts

/// Police AI and pursuit rules. Stub: no units, no pursuit.
public struct PoliceDirector: PoliceModel {
    public private(set) var units: [VehicleState] = []
    public private(set) var pursuit = PursuitState(active: false, notoriety: 0, heat: 1, escapeMeter: 0,
                                                   caughtMeter: 0, anyUnitHasSight: false, escapes: 0)
    public init() {}
    public mutating func notice(_ events: [GameEvent]) {}
    public mutating func step(_ world: WorldTick, traffic: [VehicleState], ids: inout VehicleIDAllocator,
                              rng: inout SeededGenerator) -> [GameEvent] { [] }
}
