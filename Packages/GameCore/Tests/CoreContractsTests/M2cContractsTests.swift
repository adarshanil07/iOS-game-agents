// Owner: technical-architect (T-122): M2 contract changes C8, C10 and C12 (docs/reports/T-092-technical-architect.md §4).
// C11 (GameWorld RenderQuality, BodyAttitude) is tested in GameWorld.
import CoreContracts
import Foundation
import Testing

private func json<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

// MARK: - C8 events

@Suite struct C8EventTests {
    @Test func barrierContactKeepsItsOldEncodingAndEquality() throws {
        let old = GameEvent.Contact(severity: .scrape, other: .barrier, relativeSpeedMps: 1, position: .zero)
        #expect(try json(old) == #"{"other":{"barrier":{}},"position":[0,0,0],"relativeSpeedMps":1,"severity":"scrape"}"#)
        let typed = GameEvent.Contact(severity: .scrape, other: .barrier, relativeSpeedMps: 1, position: .zero,
                                      barrierKind: .steelBeam)
        #expect(typed.other == .barrier)
        #expect(try json(typed).contains(#""barrierKind":"steelBeam""#))
        let back = try JSONDecoder().decode(GameEvent.Contact.self, from: Data(try json(typed).utf8))
        #expect(back == typed)
        #expect(try JSONDecoder().decode(GameEvent.Contact.self, from: Data(try json(old).utf8)).barrierKind == nil)
    }

    @Test func newEventsRoundTrip() throws {
        let score = DriftScore(points: 420, seconds: 2.5, distanceMetres: 61, peakAngleRadians: 0.4)
        let events: [GameEvent] = [
            .kerbStrike(.init(wheel: .rearLeft, speedMps: 22, verticalKickMps: 0.3, position: Vec3(1, 0, -2))),
            .driftStarted,
            .driftEnded(.init(outcome: .banked, score: score)),
            .driftEnded(.init(outcome: .lost, score: .zero)),
        ]
        let data = try JSONEncoder().encode(events)
        #expect(try JSONDecoder().decode([GameEvent].self, from: data) == events)
    }

    @Test func scoreStateWithoutDriftEncodesAsBefore() throws {
        #expect(!(try json(ScoreState.zero)).contains("drift"))
        var drifting = ScoreState.zero
        drifting.drift = DriftScore(points: 10, seconds: 0.5, distanceMetres: 8, peakAngleRadians: 0.2)
        #expect(try JSONDecoder().decode(ScoreState.self, from: Data(try json(drifting).utf8)) == drifting)
    }
}

// MARK: - C10 settings and save v2

@Suite struct C10SettingsTests {
    static let v1 = """
    {"bests":[],"coins":1200,"ownedCars":["nippy"],"selectedCar":"nippy","settings":{"colourBlindMode":"off",\
    "controlScale":1.2,"effectsVolume":1,"hapticsEnabled":false,"musicVolume":0.5,"reduceMotion":true},\
    "tutorialCompleted":true,"version":1,"xp":340}
    """

    @Test func currentVersionIsTwoWithAStepFromOne() {
        #expect(SaveGame.currentVersion == 2)
        #expect(SaveGame.fresh(starterCar: "nippy").version == 2)
        for from in 1..<SaveGame.currentVersion { #expect(SaveGame.migrationSteps[from] != nil) }
    }

    @Test func v1MigratesToV2KeepingEveryValueAndDefaultingNewSettings() throws {
        let step = try #require(SaveGame.migrationSteps[1])
        let migrated = try step(Data(Self.v1.utf8))
        let save = try JSONDecoder().decode(SaveGame.self, from: migrated)
        #expect(save.version == 2)
        #expect(save.coins == 1200 && save.xp == 340 && save.tutorialCompleted && save.ownedCars == ["nippy"])
        #expect(save.settings.reduceMotion && !save.settings.hapticsEnabled)
        #expect(save.settings.controlScale == 1.2 && save.settings.musicVolume == 0.5)
        #expect(save.settings.graphicsQuality == .automatic)
        #expect(save.settings.steeringPreset == .standard)
        #expect(save.settings.assists == PlayerSettings.defaultAssists)
        #expect(save.settings.assists.preset == .casual)
        // Only `version` changed.
        #expect(try json(save) == Self.v1.replacingOccurrences(of: #""version":1"#, with: #""version":2"#))
    }

    @Test func migrationRejectsTheWrongInput() {
        #expect(throws: SaveGame.MigrationError.unexpectedVersion) {
            try SaveGame.migrateV1ToV2(Data(Self.v1.replacingOccurrences(of: #""version":1"#, with: #""version":2"#).utf8))
        }
        #expect(throws: SaveGame.MigrationError.notAnObject) { try SaveGame.migrateV1ToV2(Data("[1]".utf8)) }
    }

    @Test func nonDefaultSettingsRoundTripAndDefaultsAreOmitted() throws {
        #expect(!(try json(PlayerSettings.defaults)).contains("assists"))
        #expect(!(try json(PlayerSettings.defaults)).contains("graphicsQuality"))
        #expect(!(try json(PlayerSettings.defaults)).contains("steeringPreset"))
        var s = PlayerSettings.defaults
        s.graphicsQuality = .high
        s.steeringPreset = SteeringPreset(scheme: "tilt", sensitivity: 1.25)
        s.assists = DrivingAssists(preset: .pro)
        let back = try JSONDecoder().decode(PlayerSettings.self, from: Data(try json(s).utf8))
        #expect(back == s)
        #expect(back.assists.preset == .pro)
    }

    @Test func presetsMatchTheirNamedLevels() {
        #expect(DrivingAssists.Preset.allCases.map(\.rawValue) == ["casual", "standard", "pro"])
        #expect(DrivingAssists.Preset.standard.assists == .standard)
        #expect(DrivingAssists.Preset.pro.assists == .off)
        #expect(Set(DrivingAssists.Preset.allCases.map(\.assists)).count == 3)
        var custom = DrivingAssists.standard
        custom.abs = .off
        #expect(custom.preset == nil)
    }

    // Security fix (D-A30): an unknown or malformed v2 settings value resets only that field; the save and the
    // player's Coins, cars and bests survive.
    static let v2WithBest = """
    {"bests":[{"bestFinalSeconds":61.5,"mode":"timeTrial","ranked":true,"section":"s1"}],"coins":1200,\
    "ownedCars":["nippy"],"selectedCar":"nippy","settings":{"colourBlindMode":"off","controlScale":1.2,\
    "effectsVolume":1,"hapticsEnabled":false,"musicVolume":0.5,"reduceMotion":true__EXTRA__},\
    "tutorialCompleted":true,"version":2,"xp":340}
    """

    static let badSettingsValues: [String] = [
        #","graphicsQuality":"ultra""#,
        #","graphicsQuality":7"#,
        #","steeringPreset":"tilt""#,
        #","steeringPreset":{"scheme":"tilt"}"#,
        #","assists":{"abs":"max","counterSteer":"high","stability":"high","steering":"high","traction":"high"}"#,
        #","assists":"casual""#,
    ]

    @Test(arguments: badSettingsValues)
    func badSettingsValueDecodesToItsDefaultAndKeepsProgress(_ extra: String) throws {
        let text = Self.v2WithBest.replacingOccurrences(of: "__EXTRA__", with: extra)
        let save = try JSONDecoder().decode(SaveGame.self, from: Data(text.utf8))
        #expect(save.coins == 1200 && save.xp == 340 && save.ownedCars == ["nippy"] && save.tutorialCompleted)
        #expect(save.bests.count == 1 && save.bests.first?.bestFinalSeconds == 61.5)
        #expect(save.settings.reduceMotion && save.settings.controlScale == 1.2)
        #expect(save.settings.graphicsQuality == .automatic)
        #expect(save.settings.steeringPreset == .standard)
        #expect(save.settings.assists == PlayerSettings.defaultAssists)
    }

    @Test func oneBadSettingDoesNotResetTheOthers() throws {
        let extra = #","assists":{"abs":"max"},"graphicsQuality":"high","steeringPreset":{"scheme":"tilt","sensitivity":1.25}"#
        let text = Self.v2WithBest.replacingOccurrences(of: "__EXTRA__", with: extra)
        let save = try JSONDecoder().decode(SaveGame.self, from: Data(text.utf8))
        #expect(save.coins == 1200 && save.bests.count == 1)
        #expect(save.settings.graphicsQuality == .high)
        #expect(save.settings.steeringPreset == SteeringPreset(scheme: "tilt", sensitivity: 1.25))
        #expect(save.settings.assists == PlayerSettings.defaultAssists)
    }
}

// MARK: - C12 HUD

@Suite struct C12HUDTests {
    static func state(dynamics: VehicleDynamicsState?, drift: DriftScore?) -> RunState {
        let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1,
                             gameClock: GameClock(weekday: 1, secondsSinceMidnight: 0))
        let player = VehicleState(id: VehicleID(0), kind: .player("nippy"), pose: Pose(position: .zero, yaw: 0),
                                  speedMps: 10, steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                                  size: Vec3(4, 1.8, 1.5), dynamics: dynamics)
        var score = ScoreState.zero
        score.drift = drift
        return RunState(setup: setup, tick: 0, phase: .running, drivenSeconds: 0, player: player, vehicles: [],
                        route: RouteProgress(distanceAlongMetres: 0, totalMetres: 100, speedLimitMph: 30,
                                             onSideRoad: false, wrongWay: false, nextCamera: nil),
                        score: score, penalties: [], signals: [], pursuit: nil, prompts: .none)
    }

    @Test func gearRpmAndDriftComeFromState() {
        var d = VehicleDynamicsState.atRest
        d.gear = 3; d.rpm = 3250
        let hud = HUDSnapshot(state: Self.state(dynamics: d, drift: DriftScore(points: 75, seconds: 1, distanceMetres: 20,
                                                                                peakAngleRadians: 0.3)),
                              mphPerMps: 2.23694, redlineRpm: 6500)
        #expect(hud.gear == 3)
        #expect(hud.rpmFraction == 0.5)
        #expect(hud.driftScore == 75)
    }

    @Test func oldCallersAndKinematicCarsGetNeutralValues() {
        let hud = HUDSnapshot(state: Self.state(dynamics: nil, drift: nil), mphPerMps: 2.23694)
        #expect(hud.gear == 0 && hud.rpmFraction == 0 && hud.driftScore == nil)
        #expect(HUDSnapshot.rpmFraction(rpm: 9000, redlineRpm: 6500) == 1)
        #expect(HUDSnapshot.rpmFraction(rpm: 3000, redlineRpm: 0) == 0)
        #expect(HUDSnapshot.rpmFraction(rpm: .nan, redlineRpm: 6500) == 0)
    }
}
