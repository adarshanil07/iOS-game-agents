// Owner: technical-architect (contract). Do not edit; ask the architect.

/// Things that happened during one tick, in the order they happened. GameWorld (effects), GameUI (HUD,
/// tutorial) and GameServices (haptics, audio, stats) react to events; none of them decides outcomes.
public enum GameEvent: Hashable, Codable, Sendable {
    // Run flow
    case countdown(secondsLeft: Int)
    case go
    case checkpoint(index: Int)
    case ended(RunResult)

    // Vehicles
    case vehicleSpawned(VehicleID)
    case vehicleDespawned(VehicleID)

    // Driving and contact (R-DRV-2...6)
    case contact(Contact)
    case playerReset(ResetReason)
    case wrongWayPrompt
    case resetOffered
    /// A wheel of the player's car crossed onto a kerb this tick (T-122 C8). One event per wheel that struck, in
    /// wheel order front-left, front-right, rear-left, rear-right. Feel only (bump haptic, suspension kick);
    /// any kerb penalty is GameCore scoring and arrives as its own scoring/penalty event. Emitted on the same
    /// tick `VehicleDynamicsState.kerbStrike` is true.
    case kerbStrike(KerbStrike)

    // Scoring (GDD 4.4, 4.5)
    case nearMiss(NearMiss)
    case chainBroken(length: Int)
    case cleanStretch(points: Int)
    case speedBonusStarted
    case speedBonusEnded
    case boostStarted
    case boostEnded
    /// The player's car started a scoring drift (T-122 C8). Continuous slip stays in `VehicleDynamicsState`; the
    /// running score is `ScoreState.drift`. Always followed by exactly one `driftEnded` (at the latest on the
    /// run's final tick, before `ended`).
    case driftStarted
    /// The drift that `driftStarted` opened is over: banked (points added to `ScoreState.points`) or lost.
    case driftEnded(DriftEnd)

    // Enforcement (GDD 4.6)
    case cameraWarning(CameraWarning)
    case cameraBeep(CameraID, distanceMetres: Double)
    case cameraFlash(CameraID)
    case ticket(Penalty)
    case cameraPassedLegally(CameraID)
    /// The player went past a camera or van that enforces their carriageway, whatever the outcome: legal,
    /// ticketed or unseen (GDD 4.6.1, D-42; D-A17). Only a "went past" signal (tutorial step 4): it carries and
    /// earns no points, Coins or stats, and has no feel cue.
    ///
    /// Emitted by Enforcement at most once per camera per pass, on the tick the pass is over and after that
    /// tick's `cameraFlash`, `ticket` or `cameraPassedLegally` for the same camera:
    /// - fixed camera: the tick the front bumper crosses `triggerLine` on the carriageway it enforces;
    /// - mobile van: the first tick on the route carriageway at or past the van after a tick before it, so a
    ///   detour off the carriageway beside the van still ends the pass. A van's ticket can come much earlier.
    /// Never for a camera on another carriageway or a van not active in this run. A run that ends first
    /// (Clean Licence offence, quit) sends none.
    case cameraPassed(CameraID)

    // Police (GDD 4.7)
    case pursuitStarted(heat: Int)
    case heatChanged(Int)
    case sightLost
    case sightRegained
    case escaped(heat: Int)
    case roadblockAhead(distanceMetres: Double)

    public struct Contact: Hashable, Codable, Sendable {
        public enum Severity: String, Hashable, Codable, Sendable { case scrape, crash, wreck }
        public enum Other: Hashable, Codable, Sendable { case vehicle(VehicleID), barrier, roadblock }
        public var severity: Severity
        public var other: Other
        public var relativeSpeedMps: Double
        public var position: Vec3
        /// What kind of barrier was hit (T-122 C8, from `BarrierHit.kind`). Set only when `other == .barrier`:
        /// GameCore never sets it for `.vehicle` or `.roadblock`, and readers must ignore it unless
        /// `other == .barrier`. Also nil for barrier contacts from code written before C8. Kept as a field next
        /// to `.barrier` instead of an associated value so `other == .barrier` checks and old encodings stay
        /// valid (D-A27). Omitted from the JSON when nil.
        public var barrierKind: BarrierKind?
        public init(severity: Severity, other: Other, relativeSpeedMps: Double, position: Vec3,
                    barrierKind: BarrierKind? = nil) {
            self.severity = severity; self.other = other; self.relativeSpeedMps = relativeSpeedMps; self.position = position
            self.barrierKind = barrierKind
        }
    }

    /// One wheel striking a kerb (`kerbStrike`).
    public struct KerbStrike: Hashable, Codable, Sendable {
        public enum Wheel: String, Hashable, Codable, Sendable, CaseIterable {
            case frontLeft, frontRight, rearLeft, rearRight
        }
        public var wheel: Wheel
        /// Car speed over the ground when the wheel struck, m/s (scales the haptic).
        public var speedMps: Double
        /// Upward body velocity the kerb gave, m/s (`VehicleDynamicsState.verticalMps` on that tick), >= 0.
        public var verticalKickMps: Double
        /// World position of the wheel's contact point.
        public var position: Vec3
        public init(wheel: Wheel, speedMps: Double, verticalKickMps: Double, position: Vec3) {
            self.wheel = wheel; self.speedMps = speedMps; self.verticalKickMps = verticalKickMps; self.position = position
        }
    }

    /// How a drift ended and what it scored (`driftEnded`).
    public struct DriftEnd: Hashable, Codable, Sendable {
        public enum Outcome: String, Hashable, Codable, Sendable {
            /// Ended cleanly (slip fell below the threshold, or the run ended): `score.points` were added.
            case banked
            /// Ended by a contact, a spin past the limit or a reset: nothing was added.
            case lost
        }
        public var outcome: Outcome
        /// The drift's final tally. `score.points` is what the drift was worth, whether banked or lost.
        public var score: DriftScore
        public init(outcome: Outcome, score: DriftScore) { self.outcome = outcome; self.score = score }
    }

    public struct NearMiss: Hashable, Codable, Sendable {
        public var vehicle: VehicleID
        public var gapMetres: Double
        public var points: Int
        /// Chain length including this near miss.
        public var chain: Int
        public var multiplier: Double
        public init(vehicle: VehicleID, gapMetres: Double, points: Int, chain: Int, multiplier: Double) {
            self.vehicle = vehicle; self.gapMetres = gapMetres; self.points = points; self.chain = chain; self.multiplier = multiplier
        }
    }

    public enum ResetReason: String, Hashable, Codable, Sendable { case wreck, wrongWay, playerRequested }
}

/// Final result of a run. Coins and XP are computed by GameCore rules, never by UI or services.
public struct RunResult: Hashable, Codable, Sendable {
    public var setup: RunSetup
    public var outcome: RunOutcome
    public var drivenSeconds: Double
    /// drivenSeconds + every time penalty (Time Trial ranking value).
    public var finalSeconds: Double
    public var penalties: [Penalty]
    public var points: Int
    public var coinsEarned: Int
    public var xpEarned: Int
    public var medal: Medal?
    public var stats: RunStats

    public init(setup: RunSetup, outcome: RunOutcome, drivenSeconds: Double, finalSeconds: Double,
                penalties: [Penalty], points: Int, coinsEarned: Int, xpEarned: Int, medal: Medal?, stats: RunStats) {
        self.setup = setup; self.outcome = outcome; self.drivenSeconds = drivenSeconds; self.finalSeconds = finalSeconds
        self.penalties = penalties; self.points = points; self.coinsEarned = coinsEarned; self.xpEarned = xpEarned
        self.medal = medal; self.stats = stats
    }

    /// Van placement seed the run used (stored in `setup`; see `RunSetup.vanSeed`).
    public var vanSeed: UInt64 { setup.vanSeed }

    /// Leaderboard value in milliseconds for Time Trial boards (lower is better).
    public var finalMilliseconds: Int64 { Int64((finalSeconds * 1000).rounded()) }
}

/// Running tally of one drift (T-122 C8, C12). Lives in `ScoreState.drift` while the drift lasts and in
/// `GameEvent.DriftEnd` when it ends. Rules and thresholds are GameCore scoring and tuning.
public struct DriftScore: Hashable, Codable, Sendable {
    /// Points the drift is worth so far, with every multiplier already applied (what the HUD shows).
    public var points: Int
    public var seconds: Double
    /// Distance travelled while drifting, m.
    public var distanceMetres: Double
    /// Largest body slip angle reached, radians, >= 0.
    public var peakAngleRadians: Double
    public init(points: Int, seconds: Double, distanceMetres: Double, peakAngleRadians: Double) {
        self.points = points; self.seconds = seconds; self.distanceMetres = distanceMetres
        self.peakAngleRadians = peakAngleRadians
    }
    public static let zero = DriftScore(points: 0, seconds: 0, distanceMetres: 0, peakAngleRadians: 0)
}

public enum Medal: String, Hashable, Codable, Sendable, Comparable, CaseIterable {
    case bronze, silver, gold
    private var rank: Int { switch self { case .bronze: 0; case .silver: 1; case .gold: 2 } }
    public static func < (lhs: Medal, rhs: Medal) -> Bool { lhs.rank < rhs.rank }
}

/// Counters a run contributes to stats, goals and achievements.
public struct RunStats: Hashable, Codable, Sendable {
    public var metresDriven: Double
    public var nearMisses: Int
    public var longestChain: Int
    public var crashes: Int
    public var wrecks: Int
    public var tickets: Int
    public var camerasPassedLegally: Int
    public var maxHeat: Int
    public var escapes: Int
    public var topSpeedMps: Double
    public init(metresDriven: Double = 0, nearMisses: Int = 0, longestChain: Int = 0, crashes: Int = 0, wrecks: Int = 0,
                tickets: Int = 0, camerasPassedLegally: Int = 0, maxHeat: Int = 0, escapes: Int = 0, topSpeedMps: Double = 0) {
        self.metresDriven = metresDriven; self.nearMisses = nearMisses; self.longestChain = longestChain
        self.crashes = crashes; self.wrecks = wrecks; self.tickets = tickets
        self.camerasPassedLegally = camerasPassedLegally; self.maxHeat = maxHeat; self.escapes = escapes
        self.topSpeedMps = topSpeedMps
    }
}
