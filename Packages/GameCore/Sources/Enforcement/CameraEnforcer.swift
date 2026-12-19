// Owner: gameplay-engineer (T-025). GDD 4.6 and 4.6.1: fixed speed cameras and the mobile camera van.
import CoreContracts

/// Road cameras and offences. Handles `fixedSpeed` cameras and `mobileVan` candidates; other camera types
/// produce no events yet (v1 tasks).
///
/// - Fixed cameras only watch the carriageway they enforce (`CameraData.enforcesRoad`). A camera on another
///   carriageway never warns, flashes or tickets the player; it only flashes AI traffic (`trafficFlashes`).
/// - Of the route's `.mobileVan` cameras (the level's `mobileVanCandidates`), only the ones picked for this
///   run are active (`activeVans`). The pick uses its own generator seeded from the van seed, so the
///   `rng` passed to `step` is never touched and traffic stays identical when only the van seed differs.
public struct CameraEnforcer: EnforcementModel {
    let tuning: EnforcementTuning?
    let mphToMps: Double
    let cameras: [CameraData]
    /// Route distance of each entry of `cameras` that is an active van (nil for other cameras).
    let vanRouteDistance: [Double?]
    /// Mobile vans picked for this run, in pick order (GameWorld places the van model from these).
    public let activeVans: [CameraID]

    private var passes: [CameraID: Pass] = [:]
    private var lastRouteDistance: Double?
    private var traffic: [VehicleState] = []
    private var trafficFront: [VehicleID: Vec3] = [:]
    /// Fixed cameras that flashed AI traffic during the last `step` (cosmetic; never a ticket).
    public private(set) var trafficFlashes: [CameraID] = []

    struct Pass {
        var tickets = 0
        var passedLegally = false
        var lastRemaining: Double?
        /// Van only: the player was over the threshold inside the zone while the van could not see them (D-42).
        var speedingUnseen = false
        /// `GameEvent.cameraPassed` was already sent for this pass (D-A17).
        var reportedPassed = false
    }

    /// An enforcer with no cameras. Kept so the starter `Simulation` still compiles until it constructs the
    /// real one with `init(tuning:mphToMps:road:run:)`.
    public init() {
        tuning = nil; mphToMps = 1; cameras = []; vanRouteDistance = []; activeVans = []
    }

    /// - Parameters:
    ///   - tuning: `enforcement.json`.
    ///   - mphToMps: `world.json: mphToMps`.
    ///   - road: the loaded sections; its `cameras` hold the fixed cameras and the van candidates.
    ///   - run: mode, sections and van seed (see `VanRunInfo`).
    public init(tuning: EnforcementTuning, mphToMps: Double, road: any RoadQuerying, run: VanRunInfo) throws {
        try tuning.validate()
        guard mphToMps > 0 else { throw DataError.invalid(file: EnforcementTuning.fileName, reason: "mphToMps must be positive") }
        let all = road.cameras
        let candidateIndices = all.indices.filter { all[$0].type == .mobileVan }
        var distances: [Double] = []
        for i in candidateIndices {
            guard let rp = road.routePosition(of: all[i].position) else {
                throw DataError.invalid(file: "route", reason: "van candidate \(all[i].id) is not on the route")
            }
            distances.append(rp.distanceAlongMetres)
        }
        let count = VanPlacement.count(run, tuning.mobileVan)
        let picked = try VanPlacement.pick(count: count, candidates: candidateIndices.map { all[$0] },
                                           routeDistances: distances, run: run, tuning: tuning.mobileVan)
        var vanDistance = [Double?](repeating: nil, count: all.count)
        for p in picked { vanDistance[candidateIndices[p]] = distances[p] }
        self.tuning = tuning
        self.mphToMps = mphToMps
        self.cameras = all
        self.vanRouteDistance = vanDistance
        self.activeVans = picked.map { all[candidateIndices[$0]].id }
    }

    /// Gives the enforcer this tick's AI traffic (needed for vans' line of sight and AI flashes). The
    /// simulation calls it before `step`; the contract's `step` does not carry traffic.
    public mutating func updateTraffic(_ vehicles: [VehicleState]) { traffic = vehicles }

    public mutating func step(_ world: WorldTick, police: [VehicleState], rng: inout SeededGenerator) -> [GameEvent] {
        trafficFlashes.removeAll(keepingCapacity: true)
        guard let tuning, !cameras.isEmpty else { return [] }
        var events: [GameEvent] = []
        let player = world.player
        let speedMps = player.speedMps
        let loc = world.road.locate(player.pose.position, maxDistance: Self.locateRadiusMetres)
        let routePos = world.road.routePosition(of: player.pose.position)
        let front = EnforcementGeometry.front(of: player)
        let previousFront = EnforcementGeometry.front(of: world.previousPlayer)
        let effect = tuning.ticketEffectByMode[world.mode.rawValue]
        // Cameras further than this from the player cannot warn, flash or ticket this tick.
        let activeRadius = Self.activeRadiusFactor * max(tuning.warning.hudWarningDistanceMetres, tuning.mobileVan.detectionRangeMetres)

        for (index, camera) in cameras.enumerated() {
            switch camera.type {
            case .fixedSpeed:
                if isFar(camera.position, from: player.pose.position, radius: activeRadius) {
                    if !passes.isEmpty { passes[camera.id] = nil }      // a new approach starts a new pass
                    continue
                }
                flashTraffic(camera, tuning)
                // A moment off the carriageway (or no road found) keeps the pass: no second ticket on return.
                guard let loc, loc.lane.road == camera.enforcesRoad else { continue }
                let remaining = camera.triggerDistance - (loc.distance + player.size.x / 2)
                warn(camera, remaining: remaining, tuning: tuning, events: &events)
                if EnforcementGeometry.crosses(from: previousFront, to: front, line: camera.triggerLine) {
                    resolve(camera, speedMps: speedMps, maxTickets: tuning.fixedSpeed.maxTicketsPerPass,
                            effect: effect, world: world, tuning: tuning, events: &events)
                    reportPassed(camera.id, events: &events)
                }
            case .mobileVan:
                guard let vanDistance = vanRouteDistance[index], let routePos, routePos.onRouteCarriageway else { continue }
                let d = routePos.distanceAlongMetres
                let remaining = vanDistance - d
                // Read before the far check and before `warn` overwrites it (not `lastRouteDistance`: that is nil
                // after a tick off the carriageway).
                let crossedVan = (passes[camera.id]?.lastRemaining ?? 0) > 0 && remaining <= 0
                if abs(remaining) > activeRadius {
                    if crossedVan { reportPassed(camera.id, events: &events) }
                    if !passes.isEmpty { passes[camera.id] = nil }
                    continue
                }
                warn(camera, remaining: remaining, tuning: tuning, events: &events)
                if remaining >= 0, remaining <= tuning.mobileVan.detectionRangeMetres {
                    if hasSight(from: camera, world: world, police: police, tuning: tuning.mobileVan) {
                        resolve(camera, speedMps: speedMps, maxTickets: tuning.mobileVan.maxTicketsPerPass,
                                effect: effect, world: world, tuning: tuning, events: &events, reportLegalPass: false)
                    } else if isOffence(speedMps: speedMps, limitMph: camera.limitMph, tuning) {
                        passes[camera.id, default: Pass()].speedingUnseen = true
                    }
                }
                if let last = lastRouteDistance, last < vanDistance, d >= vanDistance {
                    markPassed(camera, events: &events)
                }
                if crossedVan { reportPassed(camera.id, events: &events) }
            default:
                break
            }
        }
        lastRouteDistance = routePos?.onRouteCarriageway == true ? routePos?.distanceAlongMetres : nil
        rememberTraffic()
        return events
    }

    /// Radius for finding the player's road. A query radius, not a gameplay number.
    static let locateRadiusMetres = 50.0
    /// A camera is only worked on within this many warning (or detection) distances of the player, so
    /// AI-traffic flashes near the player's view still show.
    static let activeRadiusFactor = 2.0

    private func isFar(_ point: Vec3, from player: Vec3, radius: Double) -> Bool {
        let dx = point.x - player.x, dz = point.z - player.z
        return dx * dx + dz * dz > radius * radius
    }

    // MARK: Rules

    private func isOffence(speedMps: Double, limitMph: Int, _ tuning: EnforcementTuning) -> Bool {
        speedMps > tuning.offenceThresholdMph(limitMph: limitMph) * mphToMps
    }

    /// HUD warning each tick inside the warning distance and a beep each time a beep distance is crossed.
    private mutating func warn(_ camera: CameraData, remaining: Double, tuning: EnforcementTuning, events: inout [GameEvent]) {
        var pass = passes[camera.id] ?? Pass()
        defer { passes[camera.id] = pass }
        if remaining > tuning.warning.hudWarningDistanceMetres {
            pass = Pass()       // camera is ahead again (or not reached yet): a new pass
            pass.lastRemaining = remaining
            return
        }
        if remaining > 0 {
            events.append(.cameraWarning(CameraWarning(camera: camera.id, type: camera.type, distanceMetres: remaining,
                                                       limitMph: camera.limitMph)))
            if let last = pass.lastRemaining {
                for beep in tuning.warning.beepAtDistancesMetres where last > beep && remaining <= beep {
                    events.append(.cameraBeep(camera.id, distanceMetres: beep))
                }
            }
        }
        pass.lastRemaining = remaining
    }

    /// The car met the camera's measuring moment: flash and ticket when over tolerance, else passed legally.
    private mutating func resolve(_ camera: CameraData, speedMps: Double, maxTickets: Int, effect: EnforcementTuning.TicketEffect?,
                                  world: WorldTick, tuning: EnforcementTuning, events: inout [GameEvent], reportLegalPass: Bool = true) {
        var pass = passes[camera.id] ?? Pass()
        defer { passes[camera.id] = pass }
        if isOffence(speedMps: speedMps, limitMph: camera.limitMph, tuning) {
            guard pass.tickets < maxTickets, let effect else { return }
            pass.tickets += 1
            events.append(.cameraFlash(camera.id))
            events.append(.ticket(Penalty(reason: .ticket(camera.id, .speeding), atTick: world.tick,
                                          timeSeconds: effect.timePenaltySeconds, coinFine: effect.coinFine)))
        } else if reportLegalPass, !pass.passedLegally, pass.tickets == 0 {
            pass.passedLegally = true
            events.append(.cameraPassedLegally(camera.id))
        }
    }

    /// Sends `cameraPassed` once per pass, whatever the outcome (D-A17).
    private mutating func reportPassed(_ id: CameraID, events: inout [GameEvent]) {
        var pass = passes[id] ?? Pass()
        defer { passes[id] = pass }
        guard !pass.reportedPassed else { return }
        pass.reportedPassed = true
        events.append(.cameraPassed(id))
    }

    private mutating func markPassed(_ camera: CameraData, events: inout [GameEvent]) {
        var pass = passes[camera.id] ?? Pass()
        defer { passes[camera.id] = pass }
        // GDD 4.6.1 (D-42): over the threshold in the zone but never seen is not a legal pass either.
        if pass.tickets == 0, !pass.passedLegally, !pass.speedingUnseen {
            pass.passedLegally = true
            events.append(.cameraPassedLegally(camera.id))
        }
    }

    /// Van line of sight: the road query (buildings, terrain, decks) plus any vehicle taller than the limit
    /// in `lineOfSightBlockedByVehiclesTallerThanMetres` standing between van and player.
    private func hasSight(from van: CameraData, world: WorldTick, police: [VehicleState], tuning: EnforcementTuning.MobileVan) -> Bool {
        guard tuning.requiresLineOfSight else { return true }
        let from = van.position + Vec3(0, tuning.lineOfSightFromHeightMetres, 0)
        let to = world.player.pose.position + Vec3(0, tuning.lineOfSightToHeightMetres, 0)
        guard world.road.lineOfSight(from: from, to: to) else { return false }
        for vehicle in traffic where vehicle.size.z > tuning.lineOfSightBlockedByVehiclesTallerThanMetres {
            if EnforcementGeometry.segment(from: from, to: to, hits: vehicle) { return false }
        }
        for vehicle in police where vehicle.size.z > tuning.lineOfSightBlockedByVehiclesTallerThanMetres {
            if EnforcementGeometry.segment(from: from, to: to, hits: vehicle) { return false }
        }
        return true
    }

    // MARK: AI traffic

    private mutating func flashTraffic(_ camera: CameraData, _ tuning: EnforcementTuning) {
        for vehicle in traffic {
            guard let before = trafficFront[vehicle.id] else { continue }
            let now = EnforcementGeometry.front(of: vehicle)
            if EnforcementGeometry.crosses(from: before, to: now, line: camera.triggerLine),
               isOffence(speedMps: vehicle.speedMps, limitMph: camera.limitMph, tuning) {
                trafficFlashes.append(camera.id)
            }
        }
    }

    private mutating func rememberTraffic() {
        trafficFront.removeAll(keepingCapacity: true)
        for vehicle in traffic { trafficFront[vehicle.id] = EnforcementGeometry.front(of: vehicle) }
    }
}
