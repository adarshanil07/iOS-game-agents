// Owner: platform-ui-engineer (tests for own code). GDD section 8, feel.json.
import AVFoundation
import CoreContracts
import Foundation
import Testing
@testable import GameServices

@MainActor
final class FakeHaptics: FeelHapticOutput {
    var plays: [(intensity: Double, sharpness: Double, seconds: Double)] = []
    func play(intensity: Double, sharpness: Double, seconds: Double) { plays.append((intensity, sharpness, seconds)) }
}

@MainActor
final class FakeAudio: FeelAudioOutput {
    var cues: [FeelCue] = []
    var continuous: [(running: Bool, fraction: Double, high: Bool)] = []
    var volume: Double?
    func play(_ cue: FeelCue) { cues.append(cue) }
    func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) { continuous.append((running, speedFraction, highSpeed)) }
    func setEffectsVolume(_ volume: Double) { self.volume = volume }
    func stopAll() {}
}

@Suite struct FeelTests {
    static func loadTuning() throws -> FeelTuning {
        // Packages/GameServices/Tests/GameServicesTests/FeelTests.swift -> repo root is 5 levels up.
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return try TuningLoader(source: .directory(url.appending(path: "data/tuning"))).load(FeelTuning.self)
    }

    static func contact(_ severity: GameEvent.Contact.Severity) -> GameEvent {
        .contact(.init(severity: severity, other: .barrier, relativeSpeedMps: 5, position: .zero))
    }

    @MainActor static func player(reduce: Bool = false, system: Bool = false) throws -> (FeelPlayer, FakeHaptics, FakeAudio) {
        let h = FakeHaptics(), a = FakeAudio()
        let p = FeelPlayer(tuning: try loadTuning(), mphPerMps: 2.236_94, haptics: h, audio: a, systemReduceMotion: { system })
        p.setReduceMotion(reduce)
        return (p, h, a)
    }

    @Test func realFeelJsonDecodesAndCoversEveryCue() throws {
        let t = try Self.loadTuning()
        for cue in FeelCue.allCases { #expect(t.events[cue.rawValue] != nil, "missing \(cue.rawValue)") }
        for event in t.events.values { #expect(event.haptic == "none" || t.haptics[event.haptic] != nil) }
        #expect(t.speedEffects.speedLinesFromMps == 31.3)
    }

    @Test func eventsMapToCuesInOrderWithoutDuplicates() {
        let nm = GameEvent.NearMiss(vehicle: VehicleID(3), gapMetres: 0.6, points: 225, chain: 5, multiplier: 1.5)
        let cues = FeelPlanner.cues(for: [.countdown(secondsLeft: 3), .go, .nearMiss(nm), .chainBroken(length: 5),
                                          Self.contact(.scrape), Self.contact(.crash), Self.contact(.wreck),
                                          .cameraWarning(.init(camera: "c", type: .fixedSpeed, distanceMetres: 300, limitMph: 40)),
                                          .cameraBeep("c", distanceMetres: 300), .cameraFlash("c"), .boostStarted,
                                          .vehicleSpawned(VehicleID(1))])
        #expect(cues == [.countdownTick, .go, .nearMiss, .chainUp, .chainBreak, .scrape, .crash, .wreck,
                         .cameraWarning, .cameraFlash, .boostStart])
    }

    @Test func firstNearMissOfAChainHasNoChainUp() {
        let nm = GameEvent.NearMiss(vehicle: VehicleID(3), gapMetres: 0.6, points: 100, chain: 1, multiplier: 1)
        #expect(FeelPlanner.cues(for: [.nearMiss(nm)]) == [.nearMiss])
    }

    @Test func reduceMotionRemovesShakeFovAndSlowMoAndSoftensFlash() throws {
        let t = try Self.loadTuning()
        let crashOn = try #require(FeelPlanner.visual(for: .crash, tuning: t, reduceMotion: false))
        #expect(crashOn.shakeMetres == 0.12 && crashOn.fovKickDegrees == -3)
        let crashOff = try #require(FeelPlanner.visual(for: .crash, tuning: t, reduceMotion: true))
        #expect(crashOff.shakeMetres == 0 && crashOff.fovKickDegrees == 0 && crashOff.fovKickSeconds == 0)
        let flashOn = try #require(FeelPlanner.visual(for: .cameraFlash, tuning: t, reduceMotion: false))
        let flashOff = try #require(FeelPlanner.visual(for: .cameraFlash, tuning: t, reduceMotion: true))
        #expect(flashOn.flashAlpha == 0.6 && flashOff.flashAlpha == 0.25)
        let finishOn = try #require(FeelPlanner.visual(for: .finish, tuning: t, reduceMotion: false))
        let finishOff = try #require(FeelPlanner.visual(for: .finish, tuning: t, reduceMotion: true))
        #expect(finishOn.slowMoSeconds == 1.0 && finishOn.slowMoTimeScale == 0.4)
        #expect(finishOff.slowMoSeconds == 0 && finishOff.slowMoTimeScale == 1)
        #expect(flashOff.popupFadeOnly && !flashOn.popupFadeOnly)
    }

    @Test func speedLayersFollowThresholdsAndReduceMotion() throws {
        let t = try Self.loadTuning()
        let slow = FeelPlanner.speedState(speedMps: 20, tuning: t, reduceMotion: false)
        #expect(!slow.speedLines && !slow.motionBlur && slow.motionBlurAmount == 0)
        let fast = FeelPlanner.speedState(speedMps: 48, tuning: t, reduceMotion: false)
        #expect(fast.speedLines && fast.motionBlur && fast.fovWidening)
        #expect(abs(fast.motionBlurAmount - 0.5) < 0.001)
        let calm = FeelPlanner.speedState(speedMps: 48, tuning: t, reduceMotion: true)
        #expect(!calm.speedLines && !calm.motionBlur && !calm.fovWidening)
    }

    @Test func strongestHapticWinsAndNoneIsSilent() throws {
        let t = try Self.loadTuning()
        let h = try #require(FeelPlanner.strongestHaptic(of: [.nearMiss, .wreck, .crash], tuning: t))
        #expect(h.level.intensity == 1.0 && h.seconds == 0.3)
        #expect(FeelPlanner.strongestHaptic(of: [.chainBreak, .cameraWarning], tuning: t) == nil)
    }

    @MainActor @Test func playerPlaysSoundHapticAndVisualAndHonoursToggle() throws {
        let (p, h, a) = try Self.player()
        var visuals: [FeelVisualEffect] = []
        p.onVisualEffect = { visuals.append($0) }
        p.react(events: [Self.contact(.crash)], speedMps: 10, running: true)
        #expect(a.cues == [.crash])
        #expect(h.plays.count == 1 && h.plays[0].intensity == 0.6 && h.plays[0].seconds == 0.2)
        #expect(visuals.map(\.cue) == [.crash])
        p.setHapticsEnabled(false)
        p.react(events: [Self.contact(.wreck)], speedMps: 10, running: true)
        #expect(h.plays.count == 1)          // toggle off: no new haptic, sound still plays
        #expect(a.cues == [.crash, .wreck])
    }

    @MainActor @Test func systemOrInGameReduceMotionStripsVisuals() throws {
        for (inGame, system) in [(true, false), (false, true)] {
            let (p, _, _) = try Self.player(reduce: inGame, system: system)
            var visuals: [FeelVisualEffect] = []
            p.onVisualEffect = { visuals.append($0) }
            p.react(events: [Self.contact(.wreck)], speedMps: 0, running: true)
            #expect(p.reduceMotion)
            #expect(visuals.first?.shakeMetres == 0)
        }
    }

    @MainActor @Test func continuousLayersTrackSpeedAndRunPhase() throws {
        let (p, _, a) = try Self.player()
        p.react(events: [], speedMps: 48, running: true)
        p.react(events: [], speedMps: 10, running: false)
        #expect(a.continuous[0].running && a.continuous[0].high && abs(a.continuous[0].fraction - 0.8) < 0.001)
        #expect(!a.continuous[1].running && !a.continuous[1].high)
        p.setEffectsVolume(0.5)
        #expect(a.volume == 0.5)
    }

    @Test func placeholderSynthProducesAudibleBufferForEveryCue() throws {
        for cue in FeelCue.allCases {
            let buffer = try #require(PlaceholderSynth.buffer(PlaceholderSynth.spec(for: cue)))
            #expect(buffer.frameLength > 0)
            let samples = UnsafeBufferPointer(start: try #require(buffer.floatChannelData?[0]), count: Int(buffer.frameLength))
            #expect(samples.contains { abs($0) > 0.01 }, "\(cue) is silent")
            #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
        }
    }
}
