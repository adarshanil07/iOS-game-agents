// Owner: gameplay-engineer. The live run: owns the Simulation, the fixed-step accumulator, the input log and the scene.
import CoreContracts
import Enforcement
import Foundation
import GameCore
import Observation
import RealityKit
import RoadNetwork
import TrafficAI
import simd

public enum RunSessionError: Error, Hashable, Sendable {
    case noSection
    case missingBundledData
}

/// GameWorld's `RunSessionDriving`. Per frame (see `RunWorldView`): sample `input`, run 0...n fixed ticks, tell the
/// observers the events, move the entities to the interpolated poses, then the camera and effects.
@MainActor
@Observable
public final class RunSession: RunSessionDriving {
    public private(set) var hud: HUDSnapshot
    public var input: PlayerInput = .neutral
    public var isPaused = false {
        didSet { if !isPaused { accumulator.reset() } }  // no catch-up burst after a pause
    }
    public private(set) var result: RunResult?
    /// Reduce Motion (the view sets it from the environment): softer camera, no speed lines, gentle flash.
    public var reduceMotion = false {
        didSet { rig.reduceMotion = reduceMotion }
    }

    /// Everything to add to a `RealityView`.
    @ObservationIgnored public let root = Entity()
    /// Every input the run has used, tick by tick (replays and leaderboard checks).
    @ObservationIgnored public private(set) var inputLog: InputLog
    @ObservationIgnored public private(set) var frameCount = 0

    @ObservationIgnored private var simulation: Simulation
    @ObservationIgnored private var accumulator: FixedStepAccumulator
    @ObservationIgnored private let setup: RunSetup
    @ObservationIgnored private let tuning: CoreTuning
    @ObservationIgnored private let road: RoadGraph
    @ObservationIgnored private let firstRun: Bool
    @ObservationIgnored private let fingerprint: UInt64
    @ObservationIgnored private let mphPerMps: Double
    @ObservationIgnored private let topSpeedMps: Double
    @ObservationIgnored private let sync: VehicleSync
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private var rig: ChaseCameraRig
    @ObservationIgnored private let speedLines = SpeedLines()
    @ObservationIgnored private let flash = CameraFlash()
    @ObservationIgnored private var observers: [WeakObserver] = []
    @ObservationIgnored private var pendingEvents: [GameEvent] = []
    @ObservationIgnored private(set) var world: BuiltWorld
    @ObservationIgnored let props: PropStreamer
    /// The render quality last set (High until GameUI says otherwise).
    @ObservationIgnored private(set) var quality = RenderQuality(tier: .high)
    /// Set when `restart()` could not build a fresh simulation. The old run stays on screen, frozen (paused), so the
    /// UI can show the failure instead of a run that looks restarted but is not.
    public private(set) var restartError: (any Error)?
    /// How `restart()` makes its simulation. Tests replace it to prove a failure is reported.
    @ObservationIgnored var simulationFactory: (RunSetup, CoreTuning, RoadGraph, Bool) throws -> Simulation = {
        try Simulation(setup: $0, tuning: $1, road: $2, firstRun: $3)
    }

    #if DEBUG
    /// DEBUG only: a lane-following bot replaces `input` (used for screenshots and perf runs).
    @ObservationIgnored public var autopilot = false
    /// Frame time summary refreshed about once a second, for the debug overlay and the perf report.
    public private(set) var debugStats = ""
    @ObservationIgnored private var debugFrameTimes: [Double] = []
    @ObservationIgnored private var autopilotProgress = 0.0
    @ObservationIgnored private var autopilotRoad = 0
    #endif

    private struct WeakObserver { weak var value: (any GameEventObserver)? }

    // MARK: Loading

    /// Reads tuning and the route, builds the world and loads the models. Heavy geometry work runs off the main actor.
    public static func load(setup: RunSetup, tuningSource: DataSource, routeSource: DataSource,
                            firstRun: Bool = false, reduceMotion: Bool = false) async throws -> RunSession {
        guard let section = setup.sections.first else { throw RunSessionError.noSection }
        let work = Task.detached(priority: .userInitiated) { () -> Loaded in
            let loader = TuningLoader(source: tuningSource)
            let tuning = try CoreTuning.load(loader)
            let view = try loader.load(ChaseTuning.self)
            try Task.checkCancellation()
            let route = try TuningLoader(source: routeSource).loadRoute(section)
            let graph = try RoadGraph(sections: [route])
            try Task.checkCancellation()
            let geometry = try RouteWorldBuilder.geometryOrThrow(for: route)
            try Task.checkCancellation()
            return Loaded(tuning: tuning, chase: view.chase, route: route, graph: graph, geometry: geometry,
                          fingerprint: try Self.fingerprint(tuningSource, routeSource, section))
        }
        // A detached task does not inherit cancellation, so pass it on; then check again before any main-actor work.
        let loaded = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
        try Task.checkCancellation()
        let materials = try await SurfaceMaterials.textured()
        try Task.checkCancellation()
        let models = try await SceneModels.load()
        try Task.checkCancellation()
        let buildingAssets = try await BuildingAssets.loadOrFallback()
        try Task.checkCancellation()
        let built = try RouteWorldBuilder.build(loaded.geometry, materials: materials)
        let buildings = BuildingStreamer(placements: BuildingPlan.plan(loaded.route), assets: buildingAssets,
                                         radius: WorldView.propActivateMetres)
        return try RunSession(setup: setup, loaded: loaded, world: built, models: models, buildings: buildings, firstRun: firstRun,
                              reduceMotion: reduceMotion)
    }

    /// `tuning` and `routes` folders in the app bundle (the app target copies `data/tuning` and `data/routes`).
    public static func bundledSources(_ bundle: Bundle = .main) throws -> (tuning: DataSource, routes: DataSource) {
        guard let tuning = bundle.url(forResource: "tuning", withExtension: nil),
              let routes = bundle.url(forResource: "routes", withExtension: nil) else { throw RunSessionError.missingBundledData }
        return (.directory(tuning), .directory(routes))
    }

    struct Loaded: Sendable {
        var tuning: CoreTuning
        var chase: ChaseTuning.Chase
        var route: RouteSectionData
        var graph: RoadGraph
        var geometry: RouteGeometry
        var fingerprint: UInt64
    }

    init(setup: RunSetup, loaded: Loaded, world: BuiltWorld, models: SceneModels, buildings: BuildingStreamer? = nil, firstRun: Bool,
         reduceMotion: Bool) throws {
        let simulation = try Simulation(setup: setup, tuning: loaded.tuning, road: loaded.graph, firstRun: firstRun)
        self.setup = setup
        self.tuning = loaded.tuning
        self.road = loaded.graph
        self.firstRun = firstRun
        self.fingerprint = loaded.fingerprint
        self.simulation = simulation
        self.accumulator = FixedStepAccumulator(rate: simulation.tickRate)
        self.mphPerMps = 1 / loaded.tuning.world.mphToMps
        self.topSpeedMps = try loaded.tuning.cars.car(setup.car).topSpeedMps
        self.world = world
        self.sync = VehicleSync(models: models)
        let vans = Set(try Self.activeVans(setup: setup, tuning: loaded.tuning, road: loaded.graph, firstRun: firstRun))
        self.props = PropStreamer(models: models, slots: Self.propSlots(loaded.geometry.placements, activeVans: vans),
                                 buildings: buildings)
        self.rig = ChaseCameraRig(tuning: loaded.chase, reduceMotion: reduceMotion)
        self.reduceMotion = reduceMotion
        self.hud = HUDSnapshot(state: simulation.state, mphPerMps: 1 / loaded.tuning.world.mphToMps,
                                 redlineRpm: loaded.tuning.redlineRpm)
        self.inputLog = InputLog(setup: setup, tickRate: simulation.tickRate, dataFingerprint: loaded.fingerprint)

        root.name = "runSession"
        root.addChild(world.root)
        root.addChild(sync.root)
        root.addChild(props.root)
        props.extraReceivers = Array(world.root.children)
        configureCamera()
        root.addChild(camera)
        let sun = DirectionalLight()
        sun.light.intensity = 3500
        sun.look(at: .zero, from: [-30, 80, 40], relativeTo: nil)
        root.addChild(sun)
        sync.record(simulation.state)
        applyScene(alpha: 1, dt: 0)
        props.update(player: RenderSpace.position(simulation.state.player.pose.position))
    }

    private func configureCamera() {
        camera.camera.near = WorldView.nearMetres
        camera.camera.far = WorldView.farMetres
        camera.addChild(WorldView.makeSky())
        camera.addChild(speedLines.root)
        camera.addChild(flash.entity)
    }

    /// Slots for the signs, fixed cameras and the vans this run picked (the same pick the simulation makes).
    static func propSlots(_ placements: [RouteGeometry.Placement], activeVans: Set<CameraID>) -> [PropStreamer.Slot] {
        placements.compactMap { p in
            if p.kind == .mobileVan, let id = p.camera, !activeVans.contains(id) { return nil }
            return PropStreamer.Slot(asset: p.asset, position: RenderSpace.position(p.position),
                                     orientation: RenderSpace.orientation(yaw: p.yaw), entity: nil)
        }
    }

    /// Builds the same `CameraEnforcer` the simulation does (same inputs, so the same vans) to learn which vans exist.
    /// Throws what the enforcer throws: a run must never enforce a van the player cannot see.
    static func activeVans(setup: RunSetup, tuning: CoreTuning, road: RoadGraph, firstRun: Bool) throws -> [CameraID] {
        let info = VanRunInfo(mode: setup.mode, sections: setup.sections, vanSeed: setup.vanSeed, firstRun: firstRun,
                              firstRunCandidate: firstRun ? CameraID(tuning.tutorial.firstRun.mobileVanCandidateId) : nil)
        return try CameraEnforcer(tuning: tuning.enforcement, mphToMps: tuning.world.mphToMps, road: road, run: info).activeVans
    }

    // MARK: RunSessionDriving

    /// Applies a render quality now (the next frame draws with it). Rendering only. The sun and haze are rebuilt by
    /// `WorldLook.attachLook`, which calls `reapplyQuality()` afterwards.
    public func setQuality(_ quality: RenderQuality) {
        var quality = quality
        #if DEBUG
        // `-renderQuality low|high` pins the tier for paired screenshots and frame-time runs (T-136).
        if let forced = UserDefaults.standard.string(forKey: "renderQuality"), let tier = RenderQuality.Tier(rawValue: forced) {
            quality.tier = tier
        }
        #endif
        self.quality = quality
        reapplyQuality()
    }

    func reapplyQuality() {
        let settings = QualitySettings(quality)
        settings.apply(to: root)
        props.radiusScale = settings.propRadiusScale
        props.buildingDensity = settings.propRadiusScale   // buildings share the tier radius
    }

    public func addObserver(_ observer: any GameEventObserver) {
        observers.removeAll { $0.value == nil }
        observers.append(WeakObserver(value: observer))
    }

    public func restart() {
        let fresh: Simulation
        do {
            fresh = try simulationFactory(setup, tuning, road, firstRun)
        } catch {
            restartError = error
            isPaused = true
            return
        }
        restartError = nil
        simulation = fresh
        accumulator = FixedStepAccumulator(rate: fresh.tickRate)
        inputLog = InputLog(setup: setup, tickRate: fresh.tickRate, dataFingerprint: fingerprint)
        result = nil
        isPaused = false
        input = .neutral
        pendingEvents.removeAll()
        #if DEBUG
        autopilotProgress = 0
        autopilotRoad = 0
        #endif
        sync.removeAll()
        sync.record(fresh.state)
        rig.reset()
        flash.reset()
        hud = HUDSnapshot(state: fresh.state, mphPerMps: mphPerMps, redlineRpm: tuning.redlineRpm)
        applyScene(alpha: 1, dt: 0)
        props.update(player: RenderSpace.position(fresh.state.player.pose.position))
    }

    public func quit() {
        guard result == nil else { return }
        let events = simulation.quit()
        deliver(events)
    }

    // MARK: Frame

    /// One rendered frame. `deltaTime` is wall-clock seconds.
    public func frame(deltaTime: Double) {
        frameCount += 1
        #if DEBUG
        recordFrameTime(deltaTime)
        #endif
        guard !isPaused else { return }
        var events: [GameEvent] = []
        if result == nil {
            let ticks = accumulator.advance(frameSeconds: deltaTime)
            let dt = simulation.tickRate.dt
            for _ in 0..<ticks {
                #if DEBUG
                if autopilot { input = autopilotInput() }
                #endif
                inputLog.append(input)
                events += simulation.step(input: input, dt: dt)
                sync.record(simulation.state, dt: dt)
                if case .ended = simulation.state.phase { break }
            }
        }
        applyScene(alpha: result == nil ? accumulator.alpha : 1, dt: min(max(deltaTime, 0), 0.1))
        if frameCount % Self.propCheckEveryFrames == 0 { props.update(player: sync.playerRenderPosition(alpha: 1)) }
        deliver(events)
    }

    private func deliver(_ events: [GameEvent]) {
        let snapshot = HUDSnapshot(state: simulation.state, mphPerMps: mphPerMps, redlineRpm: tuning.redlineRpm)
        if snapshot != hud { hud = snapshot }
        guard !events.isEmpty else { return }
        for event in events {
            switch event {
            case .ended(let r): result = r
            case .cameraFlash: flash.trigger(reduceMotion: reduceMotion)
            default: break
            }
        }
        observers.removeAll { $0.value == nil }
        for o in observers { o.value?.handle(events, hud: snapshot) }
    }

    /// Moves entities, the camera and the effects to the interpolated state.
    private func applyScene(alpha: Double, dt: Double) {
        sync.apply(alpha: alpha)
        guard let pose = sync.playerPose(alpha: alpha) else { return }
        let speed = simulation.state.player.speedMps
        let fraction = topSpeedMps > 0 ? speed / topSpeedMps : 0
        let out = rig.update(carPosition: pose.position, carYaw: pose.yaw, speedFraction: fraction, dt: dt)
        camera.camera.fieldOfViewInDegrees = Float(out.fovDegrees)
        camera.look(at: RenderSpace.position(out.lookAt), from: RenderSpace.position(out.position), relativeTo: nil)
        let boosting = simulation.state.player.lights.contains(.boost)
        speedLines.update(dt: Float(dt), speedFraction: Float(fraction), boosting: boosting,
                          metresPerSecond: Float(speed), reduceMotion: reduceMotion)
        flash.update(dt: Float(dt))
    }

    /// For tests and the perf report.
    public var vehicleEntityCount: Int { sync.vehicleCount }
    static let propCheckEveryFrames = 10
    var state: RunState { simulation.state }

    // MARK: Fingerprint

    /// FNV-1a over the bytes of every tuning file GameCore reads plus the route file.
    nonisolated static func fingerprint(_ tuning: DataSource, _ routes: DataSource, _ section: SectionID) throws -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ data: Data) { for byte in data { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 } }
        for name in [WorldTuning.fileName, ModesTuning.fileName, CarsTuning.fileName, ControlsTuning.fileName,
                     ScoringTuning.fileName, TrafficTuning.fileName, EnforcementTuning.fileName, TutorialTuning.fileName,
                     ViewTuning.fileName] {
            mix(try tuning.read(name))
        }
        mix(try routes.read("\(section.rawValue).route.json"))
        return hash
    }

    #if DEBUG
    private func recordFrameTime(_ dt: Double) {
        debugFrameTimes.append(dt)
        guard debugFrameTimes.reduce(0, +) >= 1 else { return }
        let sorted = debugFrameTimes.sorted()
        let avg = debugFrameTimes.reduce(0, +) / Double(debugFrameTimes.count)
        let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        debugStats = String(format: "%.1f ms avg  %.1f ms p95  %d fps | vehicles %d", avg * 1000, p95 * 1000,
                            Int(1 / max(avg, 0.0001)), sync.vehicleCount)
        NSLog("T136-frame tier=%@ %@", quality.tier.rawValue, debugStats)
        debugFrameTimes.removeAll(keepingCapacity: true)
    }

    /// Slowest speed the bends ahead allow (0.55 g laterally), reachable with 5 m/s^2 of braking, looking 120 m ahead.
    private func autopilotBendLimit(lane: LaneRef, progress: Double) -> Double {
        var limit = Double.infinity
        for d in stride(from: 20.0, through: 120.0, by: 20) {
            guard let a = road.pose(on: lane, atDistance: progress + d - 20),
                  let b = road.pose(on: lane, atDistance: progress + d) else { break }
            let curvature = max(abs(ChaseCameraRig.wrap(b.yaw - a.yaw)) / 20, 1e-4)
            let corner = max(7, (0.55 * 9.80665 / curvature).squareRoot())
            limit = min(limit, (corner * corner + 2 * 5 * (d - 20)).squareRoot())
        }
        return limit
    }

    /// Follows the route carriageway road by road (never a slip road), keeps under the posted limit, and holds for
    /// traffic ahead and for signals that are not green.
    private func autopilotInput() -> PlayerInput {
        let player = simulation.state.player
        let routeRoads = road.sections.flatMap(\.routePath.roads)
        guard autopilotRoad < routeRoads.count else { return PlayerInput(steer: 0, throttle: 0, brake: 1) }
        var roadID = routeRoads[autopilotRoad]
        if autopilotProgress >= road.geometricLength(of: roadID) - 2, autopilotRoad + 1 < routeRoads.count {
            autopilotRoad += 1
            autopilotProgress = 0
            roadID = routeRoads[autopilotRoad]
        }
        let p = player.pose.position
        // The lane nearest the car (never one the road lacks), so a lane drop is a gentle drift, not a jump.
        var lane = LaneRef(road: roadID, lane: 0)
        var nearest = Double.infinity
        for i in 0..<road.lanes(of: roadID).count {
            let candidate = LaneRef(road: roadID, lane: i)
            guard let q = road.pose(on: candidate, atDistance: autopilotProgress + 4) else { continue }
            let dist = (q.position.x - p.x) * (q.position.x - p.x) + (q.position.z - p.z) * (q.position.z - p.z)
            if dist < nearest { nearest = dist; lane = candidate }
        }
        // Progress: the nearest lane point in a short window ahead of the last one (a crossing road cannot confuse it).
        var best = autopilotProgress, bestDistance = Double.infinity
        var d = autopilotProgress
        while d <= autopilotProgress + 12 {
            if let q = road.pose(on: lane, atDistance: d) {
                let dist = (q.position.x - p.x) * (q.position.x - p.x) + (q.position.z - p.z) * (q.position.z - p.z)
                if dist < bestDistance { bestDistance = dist; best = d }
            }
            d += 0.5
        }
        autopilotProgress = best
        guard let target = road.pose(on: lane, atDistance: best + 8) else { return PlayerInput(steer: 0, throttle: 0, brake: 1) }
        let desired = atan2(-(target.position.x - p.x), -(target.position.z - p.z))
        let error = ChaseCameraRig.wrap(desired - player.pose.yaw)
        // The steering response is |u|^1.625, so the bot inverts it (same as the GameCore route bot).
        let root = (abs(error) * 3).squareRoot()
        let steer = (error > 0 ? -1.0 : 1.0) * min(1, root * root.squareRoot().squareRoot())
        // Speed: 90 percent of the tightest limit over the next 40 m, never above 22 m/s.
        let limitMph = min(road.speedLimitMph(on: roadID, atDistance: best),
                           road.speedLimitMph(on: roadID, atDistance: best + 40))
        let cruise = min(22, Double(limitMph) / mphPerMps * 0.9, autopilotBendLimit(lane: lane, progress: best))
        var input = PlayerInput(steer: steer, throttle: player.speedMps < cruise ? 0.7 : 0, brake: 0)
        if player.speedMps > cruise + 1 { input.throttleQ = 0; input.brakeQ = 128 }
        let stopping = player.speedMps * player.speedMps / 12
        // A signal that is not green holds the car before its stop line.
        if let signal = road.signal(controlling: lane),
           let aspect = simulation.state.signals.first(where: { $0.id == signal.id })?.aspect, aspect != .green {
            let remaining = signal.stopLineDistance - best - 3
            if remaining > -2, remaining < stopping + 8 { input.throttleQ = 0; input.brakeQ = 255 }
        }
        // A vehicle in the lane ahead, inside the stopping distance.
        let forward = (x: -sin(player.pose.yaw), z: -cos(player.pose.yaw))
        let lookAhead = max(10, stopping + 8)
        for other in simulation.state.vehicles where other.id != player.id {
            let dx = other.pose.position.x - p.x, dz = other.pose.position.z - p.z
            let ahead = dx * forward.x + dz * forward.z
            if ahead > 0, ahead < lookAhead, abs(dx * forward.z - dz * forward.x) < 2.4 {
                input.throttleQ = 0; input.brakeQ = 255
                break
            }
        }
        return input
    }
    #endif
}
