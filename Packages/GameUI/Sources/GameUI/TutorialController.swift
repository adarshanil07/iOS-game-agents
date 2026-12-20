// Owner: platform-ui-engineer. Tutorial steps 1 to 4b (tutorial.json, GDD 3b) as a pure state machine.
import CoreContracts

/// Observations the tutorial needs each frame, gathered by the view model from the HUD and the input.
public struct TutorialObservation: Sendable, Equatable {
    public var speedMps: Double
    public var steerAbs: Double
    public var brake: Bool
    public var trafficAheadWithinMetres: Double?
    public var cameraDistanceMetres: Double?
    public var overTolerance: Bool
    public init(speedMps: Double = 0, steerAbs: Double = 0, brake: Bool = false,
                trafficAheadWithinMetres: Double? = nil, cameraDistanceMetres: Double? = nil, overTolerance: Bool = false) {
        self.speedMps = speedMps; self.steerAbs = steerAbs; self.brake = brake
        self.trafficAheadWithinMetres = trafficAheadWithinMetres
        self.cameraDistanceMetres = cameraDistanceMetres; self.overTolerance = overTolerance
    }
}

public struct TutorialController: Sendable {
    /// Order of the main steps; `brake` (step 4b) layers on `camera`.
    private static let order = ["gas", "steer", "nearMiss", "camera"]

    /// The step whose prompt is showing, if any.
    public private(set) var activeStep: TutorialTuning.Step?
    public private(set) var isFinished = false
    public var highlight: String? { activeStep?.highlight }

    private let tuning: TutorialTuning
    private var done: Set<String> = []
    private var started = false
    private var now = 0.0
    private var activeSince = 0.0
    private var gasDoneAt: Double?
    private var steerHeldSeconds = 0.0
    private var nearMissSeen = false
    private var cameraPassed = false
    private var brakePressedNearCamera = false

    public init(tuning: TutorialTuning) { self.tuning = tuning }

    public mutating func skip() { activeStep = nil; isFinished = true }

    /// GO happened: step 1 starts.
    public mutating func countdownEnded() { started = true }

    public mutating func handle(_ events: [GameEvent]) {
        for e in events {
            switch e {
            case .go: countdownEnded()
            case .nearMiss: nearMissSeen = true
            case .cameraPassed: cameraPassed = true   // legal, ticketed or unseen: the pass itself ends step 4
            default: break
            }
        }
    }

    /// Advances by `dt` seconds with the latest observation.
    public mutating func update(dt: Double, _ obs: TutorialObservation) {
        guard started, !isFinished else { return }
        let step = dt.isFinite && dt > 0 ? dt : 0
        now += step
        let steerStep = try? tuning.step("steer")
        if obs.steerAbs > (steerStep?.doneValue ?? 0.5) { steerHeldSeconds += step }
        if obs.brake, activeStep?.id == "camera" || activeStep?.id == "brake" || cameraWithinBrakeTrigger(obs) {
            brakePressedNearCamera = true
        }

        var chosen: TutorialTuning.Step?
        for id in Self.order where !done.contains(id) {
            guard let s = try? tuning.step(id) else { continue }
            let isActive = activeStep?.id == id || (id == "camera" && activeStep?.id == "brake")
            if actionDone(id, s, obs) { finish(id); continue }       // done before (or while) prompting
            if isActive, s.timeoutSeconds > 0, now - activeSince >= s.timeoutSeconds { finish(id); continue }
            if chosen == nil, isActive || triggered(id, s, obs) { chosen = s }
        }
        if Self.order.allSatisfy(done.contains) { activeStep = nil; isFinished = true; return }

        if chosen?.id == "camera", !brakePressedNearCamera, obs.overTolerance,
           let d = obs.cameraDistanceMetres, let brake = try? tuning.step("brake"), d <= (brake.triggerValue ?? 120) {
            chosen = brake                                              // step 4b
        }
        if chosen?.id != activeStep?.id {
            // Moving between camera and brake keeps the clock; any other change restarts it.
            let related = Set([chosen?.id, activeStep?.id]) == ["camera", "brake"]
            if !related { activeSince = now }
        }
        activeStep = chosen
    }

    private func cameraWithinBrakeTrigger(_ obs: TutorialObservation) -> Bool {
        guard let d = obs.cameraDistanceMetres, let cam = try? tuning.step("camera") else { return false }
        return d <= (cam.triggerValue ?? 300)
    }

    private func actionDone(_ id: String, _ s: TutorialTuning.Step, _ obs: TutorialObservation) -> Bool {
        switch id {
        case "gas": obs.speedMps > s.doneValue
        case "steer": steerHeldSeconds >= (s.doneValue2 ?? 0.5)
        case "nearMiss": nearMissSeen
        case "camera": cameraPassed
        default: false
        }
    }

    private func triggered(_ id: String, _ s: TutorialTuning.Step, _ obs: TutorialObservation) -> Bool {
        switch id {
        case "gas": return true
        case "steer": return gasDoneAt.map { now - $0 >= (s.triggerValue ?? 2) } ?? false
        case "nearMiss": return obs.trafficAheadWithinMetres.map { $0 <= (s.triggerValue ?? 60) } ?? false
        case "camera": return obs.cameraDistanceMetres.map { $0 <= (s.triggerValue ?? 300) } ?? false
        default: return false
        }
    }

    private mutating func finish(_ id: String) {
        done.insert(id)
        if id == "gas", gasDoneAt == nil { gasDoneAt = now }
    }
}
