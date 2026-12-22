// Owner: platform-ui-engineer (T-074). Message slot, finish order, Reduce Motion, tutorial camera text.
import CoreContracts
import Foundation
import GameServices
import GameWorld
import Observation
import UIKit
import Testing
@testable import GameUI

@MainActor @Suite struct FeedbackTests {
    private func make(tutorial: Bool = false, hud: HUDSnapshot = .previewRunning)
        throws -> (RunViewModel, PreviewRunSession, SettingsModel, [String]) {
        let session = PreviewRunSession(hud: hud)
        let settings = SettingsModel(store: InMemorySaveStore())
        let model = RunViewModel(session: session, tuning: try TestData.tuning(), settings: settings, tutorialEnabled: tutorial,
                                 core: try TestData.config().core, firstRun: tutorial)
        return (model, session, settings, [])
    }
    private func nearMiss(_ points: Int) -> GameEvent {
        .nearMiss(.init(vehicle: VehicleID(1), gapMetres: 0.4, points: points, chain: 1, multiplier: 1))
    }
    private func contact(_ s: GameEvent.Contact.Severity) -> GameEvent {
        .contact(.init(severity: s, other: .barrier, relativeSpeedMps: 12, position: Vec3(0, 0, 0)))
    }
    private func hud(penalty: Double) -> HUDSnapshot {
        var h = HUDSnapshot.previewRunning; h.penaltySeconds = penalty; return h
    }
    private let ticket = Penalty(reason: .ticket("r1s1_cam1", .speeding), atTick: 5, timeSeconds: 5, coinFine: 100)

    @Test func nearMissShowsItsPointsFromTheEvent() throws {
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        s.emit([nearMiss(225)])
        #expect(m.message?.text == "+225 Near miss!" && m.message?.kind == .nearMiss)
        #expect(m.message?.seconds == m.tuning.feel.popupSeconds("nearMiss"))   // from feel.json
    }

    @Test func crashAndWreckShowTheTimeTheSimulationTookOff() throws {
        let base = hud(penalty: 2)
        let (m, s, _, _) = try make(hud: base); defer { withExtendedLifetime(m) {} }
        s.hud = hud(penalty: 4.5); s.emit([contact(.crash)])
        #expect(m.message?.text == "Crash +2.5 s")
        s.hud = hud(penalty: 10.5); s.emit([contact(.wreck), contact(.crash)])
        #expect(m.message?.text == "Wreck +6.0 s")
    }

    @Test func ticketShowsTimeAndCoinsFromThePenalty() throws {
        let (m, s, _, _) = try make(hud: hud(penalty: 0)); defer { withExtendedLifetime(m) {} }
        s.hud = hud(penalty: 5); s.emit([.cameraFlash("r1s1_cam1"), .ticket(ticket)])
        #expect(m.message?.text == "Speeding ticket +5.0 s \u{00B7} \u{2212}100 Coins")
        // A crash in the same tick is shown as the ticket would be: tickets outrank crashes, time is split out.
        #expect(Feedback.choose(events: [contact(.crash), .ticket(ticket)], penaltyDelta: 7, popups: m.tuning.feel, serial: 1)?.kind == .ticket)
    }

    private func driftEnd(_ o: GameEvent.DriftEnd.Outcome, _ pts: Int) -> GameEvent {
        .driftEnded(.init(outcome: o, score: DriftScore(points: pts, seconds: 2, distanceMetres: 20, peakAngleRadians: 0.5)))
    }

    @Test func bankedDriftWithSameTickPenaltyStaysBanked() throws {
        let (m, s, _, _) = try make(hud: hud(penalty: 0)); defer { withExtendedLifetime(m) {} }
        final class Box: @unchecked Sendable { var lines: [String] = [] }
        let box = Box(); m.announce = { box.lines.append($0) }
        s.hud = hud(penalty: 2); s.emit([driftEnd(.banked, 300), contact(.crash)])
        #expect(m.lastDriftEnd?.end.outcome == .banked)
        #expect(m.lastDriftEnd?.end.score.points == 300)
        #expect(box.lines.contains("Drift banked, 300 points"))
    }

    @Test func lostDriftWithNearMissPointsStaysLostAndRepeatsChangeSerial() throws {
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        final class Box: @unchecked Sendable { var lines: [String] = [] }
        let box = Box(); m.announce = { box.lines.append($0) }
        s.emit([nearMiss(500), driftEnd(.lost, 300)])
        let first = m.lastDriftEnd
        #expect(first?.end.outcome == .lost)
        #expect(box.lines.contains("Drift lost"))
        s.emit([driftEnd(.lost, 300)])
        #expect(m.lastDriftEnd?.serial != first?.serial)
    }

    @Test func crashUnderAMoreImportantMessageIsStillAnnounced() throws {
        let (m, s, _, _) = try make(hud: hud(penalty: 0)); defer { withExtendedLifetime(m) {} }
        final class Box: @unchecked Sendable { var lines: [String] = [] }
        let box = Box(); m.announce = { box.lines.append($0) }
        s.hud = hud(penalty: 6); s.emit([contact(.wreck)])
        s.hud = hud(penalty: 8); s.emit([contact(.crash)])
        #expect(m.message?.kind == .wreck)                                        // the wreck keeps the slot
        #expect(box.lines == ["Wreck 6 seconds added", "Crash 2 seconds added"])  // but the crash is spoken
    }

    @Test func crashAndTicketInOneFrameBothKeepTheirOwnTime() throws {
        let (m, s, _, _) = try make(hud: hud(penalty: 1)); defer { withExtendedLifetime(m) {} }
        final class Box: @unchecked Sendable { var lines: [String] = [] }
        let box = Box(); m.announce = { box.lines.append($0) }
        // Several simulation ticks in one frame: a crash (2.0 s) and a ticket (5.0 s) raise the HUD penalty by 7.0 s.
        s.hud = hud(penalty: 8)
        let events = [contact(.crash), GameEvent.cameraFlash("r1s1_cam1"), .ticket(ticket)]
        let c = Feedback.candidates(events: events, penaltyDelta: 7)
        #expect(c.first { $0.kind == .crash }?.text == "Crash +2.0 s")
        #expect(c.first { $0.kind == .ticket }?.text == "Speeding ticket +5.0 s \u{00B7} \u{2212}100 Coins")
        s.emit(events)
        #expect(m.message?.text == "Speeding ticket +5.0 s \u{00B7} \u{2212}100 Coins")
        #expect(box.lines.contains("Crash 2 seconds added"))
        #expect(box.lines.contains("Speeding ticket 5 seconds added \u{00B7} minus 100 Coins"))
    }

    @Test func scrapeShowsNothingAndNoTimeMeansNoNumber() throws {
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        s.emit([contact(.scrape)])
        #expect(m.message == nil)
        s.emit([contact(.crash)])                       // penalty did not rise
        #expect(m.message?.text == "Crash")
    }

    @Test func newerOrMoreImportantReplacesButLessImportantDoesNot() throws {
        let (m, s, _, _) = try make(hud: hud(penalty: 0)); defer { withExtendedLifetime(m) {} }
        s.emit([nearMiss(100)]); let first = m.message?.serial
        s.emit([nearMiss(200)])
        #expect(m.message?.text == "+200 Near miss!" && m.message?.serial != first)       // newer replaces
        s.hud = hud(penalty: 2); s.emit([contact(.crash)])
        #expect(m.message?.kind == .crash)                                                  // more important replaces
        s.emit([nearMiss(300)])
        #expect(m.message?.kind == .crash)                                                  // less important waits
        s.hud = hud(penalty: 7); s.emit([contact(.wreck)])
        #expect(m.message?.kind == .wreck)
    }

    @Test func manyEventsInOneTickGiveOneMessageThatExpires() throws {
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        s.emit([nearMiss(100), nearMiss(150), nearMiss(225), nearMiss(90)])
        #expect(m.message?.text == "+90 Near miss!")
        let life = try #require(m.message?.seconds)
        m.frame(dt: life / 2); #expect(m.message != nil)
        m.frame(dt: life); #expect(m.message == nil)         // nothing queued behind it
    }

    @Test func pausedTimeDoesNotUseUpTheMessage() throws {
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        s.emit([nearMiss(100)]); m.pause()
        for _ in 0..<100 { m.frame(dt: 0.1) }
        #expect(m.message != nil)
    }

    @Test func penaltiesAreAnnouncedButNearMissesAreNot() throws {
        let (m, s, _, _) = try make(hud: hud(penalty: 0)); defer { withExtendedLifetime(m) {} }
        final class Box: @unchecked Sendable { var lines: [String] = [] }
        let box = Box(); m.announce = { box.lines.append($0) }
        s.emit([nearMiss(100)]); s.emit([nearMiss(120)])
        #expect(box.lines.isEmpty)
        s.hud = hud(penalty: 2); s.emit([contact(.crash)])
        #expect(box.lines == ["Crash 2 seconds added"])
    }

    @Test func idleFramesWithTheMessageSlotDoNotNotify() throws {
        final class Counter: @unchecked Sendable { var n = 0 }
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        s.emit([nearMiss(100)])
        let c = Counter()
        for _ in 0..<20 {                                 // 20 frames, 0.16 s: well inside the message's life
            withObservationTracking { _ = m.message; _ = m.showsFinishBanner; _ = m.showsResults; _ = m.tutorialPrompt }
                onChange: { c.n += 1 }
            m.frame(dt: 1 / 125)
        }
        #expect(c.n == 0)
    }

    // MARK: Finish

    @Test func finishSavesFirstThenShowsBannerThenResults() throws {
        let (m, s, settings, _) = try make(); defer { withExtendedLifetime(m) {} }
        final class Box: @unchecked Sendable { var lines: [String] = [] }
        let box = Box(); m.announce = { box.lines.append($0) }
        let coinsBefore = settings.owner.save.coins
        s.result = .previewFinished
        s.emit([.ended(.previewFinished)])
        #expect(settings.owner.save.coins > coinsBefore)           // saved at once
        #expect(settings.owner.save.bests.first?.bestFinalSeconds == RunResult.previewFinished.finalSeconds)
        #expect(m.showsFinishBanner && !m.showsResults)             // banner first, no card yet
        #expect(m.summary?.isNewBest == true)
        #expect(box.lines.first?.hasPrefix("Finished. Time 2:25.37") == true)
        // Leaving or ending the run during the banner changes nothing and pays nothing twice.
        let saved = settings.owner.save
        m.leave(); s.emit([.ended(.previewFinished)])
        #expect(settings.owner.save == saved)
        m.endFinishBanner(); m.endFinishBanner()
        #expect(!m.showsFinishBanner && m.showsResults)
        #expect(box.lines.count == 1)
    }

    @Test func outOfTimeAndQuitHaveNoBanner() throws {
        var late = RunResult.previewFinished; late.outcome = .outOfTime
        let (m, s, _, _) = try make(); defer { withExtendedLifetime(m) {} }
        s.result = late; s.emit([.ended(late)])
        #expect(!m.showsFinishBanner && m.showsResults)
        var quit = RunResult.previewFinished; quit.outcome = .quit
        let (m2, s2, _, _) = try make(); defer { withExtendedLifetime(m2) {} }
        s2.result = quit; s2.emit([.ended(quit)])
        #expect(!m2.showsFinishBanner && !m2.showsResults)
    }

    @Test func bannerLengthComesFromFeelJson() throws {
        let t = try TestData.tuning()
        #expect(t.feel.finishBannerSeconds == t.feel.events["finish"]?.slowMoSeconds)
        #expect(t.feel.popupSeconds("crash") == 1.6 && t.feel.popupSeconds("wreck") == 1.6 && t.feel.popupSeconds("cameraFlash") == 1.6)
    }

    @Test func feelJsonWithoutAPopupDurationFailsLoading() throws {
        func decode(_ json: String) throws -> FeelPopupTuning { try JSONDecoder().decode(FeelPopupTuning.self, from: Data(json.utf8)) }
        let good = #"{"events":{"nearMiss":{"popupSeconds":0.8},"crash":{"popupSeconds":1.6},"wreck":{"popupSeconds":1.6},"cameraFlash":{"popupSeconds":1.6},"finish":{"slowMoSeconds":1.0}}}"#
        _ = try decode(good)
        #expect(throws: DecodingError.self) { try decode(good.replacingOccurrences(of: #""crash":{"popupSeconds":1.6},"#, with: #""crash":{},"#)) }
        #expect(throws: DecodingError.self) { try decode(good.replacingOccurrences(of: #","finish":{"slowMoSeconds":1.0}"#, with: "")) }    }

    @Test func restartClearsMessageAndBanner() throws {
        let (m, s, _, _) = try make(tutorial: true); defer { withExtendedLifetime(m) {} }
        s.emit([nearMiss(100)]); s.emit([.ended(.previewFinished)])
        #expect(m.message == nil)                                   // the run is over: slot cleared
        s.result = nil
        #expect(m.restartSameRun())
        #expect(!m.showsFinishBanner && m.message == nil)
    }

    // MARK: Reduce motion, tutorial, labels

    @Test func reduceMotionIsSystemOrInGame() throws {
        let (_, _, settings, _) = try make()
        #expect(!settings.reduceMotion(system: false))
        #expect(settings.reduceMotion(system: true))
        settings.values.reduceMotion = true
        #expect(settings.reduceMotion(system: false))
    }

    private func promptAtCameraStep(_ hud: HUDSnapshot) throws -> (String?, String?) {
        let (m, s, _, _) = try make(tutorial: true, hud: hud); defer { withExtendedLifetime(m) {} }
        s.emit([.go, nearMiss(100)])
        for _ in 0..<40 { m.frame(dt: 0.5) }              // gas done, steer times out, near miss seen
        return (m.tutorial.activeStep?.id, m.tutorialPrompt)
    }

    @Test func tutorialCameraStepOnlyTellsToSlowDownWhenOver() throws {
        let under = try promptAtCameraStep(.previewRunning)      // 45 mph under a 50 limit
        #expect(under.0 == "camera")
        #expect(under.1 == HUDFormatting.tutorialCameraNeutral)
        let over = try promptAtCameraStep(.previewSpeeding)      // 65 mph
        #expect(over.0 == "brake")                                // over the limit near the camera: step 4b
        #expect(over.1 == (try TestData.tuning().tutorial.step("brake")).prompt)   // its prompt from tutorial.json
        #expect(over.1 != HUDFormatting.tutorialCameraNeutral)
    }

    @Test func neutralCameraTextDoesNotTellToSlowDown() {
        #expect(HUDFormatting.tutorialCameraNeutral.lowercased().contains("slow") == false)
    }
}

@MainActor @Suite struct DriftPillFollowUpTests {
    private func make() throws -> (RunViewModel, PreviewRunSession) {
        let session = PreviewRunSession(hud: .previewRunning)
        let m = RunViewModel(session: session, tuning: try TestData.tuning(), settings: SettingsModel(store: InMemorySaveStore()),
                             tutorialEnabled: false, core: try TestData.config().core, firstRun: false)
        return (m, session)
    }
    private let end = GameEvent.driftEnded(.init(outcome: .banked, score: DriftScore(points: 300, seconds: 2, distanceMetres: 20, peakAngleRadians: 0.5)))
    final class Box: @unchecked Sendable { var lines: [String] = [] }

    @Test func driftEndAndRunEndInOneBatchBothRegisterAndSpeakInOrder() throws {
        let (m, s) = try make(); defer { withExtendedLifetime(m) {} }
        let box = Box(); m.announce = { box.lines.append($0) }
        s.result = .previewFinished
        s.emit([end, .ended(.previewFinished)])
        #expect(m.lastDriftEnd?.end.score.points == 300)
        #expect(m.result != nil)
        #expect(box.lines.count == 2 && box.lines[0] == "Drift banked, 300 points" && box.lines[1].hasPrefix("Finished."))
    }

    @Test func speechIsQueuedNotInterrupting() {
        let a = QueuedSpeech.attributed("Drift lost")
        #expect(a.string == "Drift lost")
        #expect(a.attribute(.accessibilitySpeechQueueAnnouncement, at: 0, effectiveRange: nil) as? Bool == true)
    }

    @Test func pauseClearsTheFlashSoARebuiltHUDDoesNotReplayIt() throws {
        let (m, s) = try make(); defer { withExtendedLifetime(m) {} }
        m.announce = { _ in }
        s.emit([end])
        #expect(m.lastDriftEnd != nil)
        m.pause()
        #expect(m.lastDriftEnd == nil)
    }

    @Test func staleNoticeIsNotFreshAndFinishedFlashClearsOnlyItsOwnSerial() throws {
        let (m, s) = try make(); defer { withExtendedLifetime(m) {} }
        m.announce = { _ in }
        s.emit([end])
        let n = try #require(m.lastDriftEnd)
        #expect(n.isFresh())
        #expect(!n.isFresh(now: n.at + .seconds(2)))
        m.driftFlashFinished(serial: n.serial + 1)
        #expect(m.lastDriftEnd != nil)
        m.driftFlashFinished(serial: n.serial)
        #expect(m.lastDriftEnd == nil)
    }
}
