// Owner: gameplay-engineer (T-023). What the driving rules ask the Simulation to do after a tick.
import CoreContracts

struct DriveEffects {
    var events: [GameEvent] = []
    /// Time penalties to record (Time Trial only).
    var penalties: [Penalty] = []
    /// Traffic cars the player touched, with the relative speed (for `TrafficModel.applyContact`).
    var trafficContacts: [(vehicle: VehicleID, relativeSpeedMps: Double)] = []
    /// A contact broke the near-miss chain and the clean stretch (R-DRV-2...4).
    var contactHappened = false
    var crashes = 0
    var wrecks = 0
}
