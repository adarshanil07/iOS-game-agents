// Owner: playtester-balancer (M2 balance check). Headless bot sweeps; writes CSV to docs/reports/sim/. Runs only with BALANCE_SIM=<part>
// (tt, drift, merge, all); a normal `swift test` skips it. Not part of the gate.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

private let simPart = ProcessInfo.processInfo.environment["BALANCE_SIM"] ?? ""
private func on(_ p: String) -> Bool { simPart == p || simPart == "all" }

private func simDir() -> URL {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return url.appendingPathComponent("docs/reports/sim")
}
private func write(_ name: String, _ lines: [String]) throws {
    try (lines.joined(separator: "\n") + "\n").write(to: simDir().appendingPathComponent(name), atomically: true, encoding: .utf8)
}

/// Autopilot with a lateral bias (weave) so near misses happen.
struct BiasBot {
    var base: AutopilotPort
    var biasAmplitude = 0.0, biasPeriod = 6.0
    var tick = 0
    init(road: RoadGraph, factor: Double, amplitude: Double) {
        base = AutopilotPort(road: road); base.cruiseFactor = factor; base.cruiseCap = 100; biasAmplitude = amplitude
    }
    mutating func input(_ state: RunState) -> PlayerInput {
        var i = base.input(state)
        tick += 1
        guard biasAmplitude > 0 else { return i }
        // Nudge the steering by a slow sine so the car drifts across its lane by about amplitude metres.
        let bias = biasAmplitude * DMath.sin(2 * DMath.pi * Double(tick) / 60 / biasPeriod)
        let steer = Double(i.steerQ) / 127 + 0.12 * bias
        i = PlayerInput(steer: steer, throttle: Double(i.throttleQ) / 255, brake: Double(i.brakeQ) / 255)
        return i
    }
}

@Suite struct BalanceM2Sim {
    struct Row { var csv: String }

    @Test(.enabled(if: on("tt")), .timeLimit(.minutes(120)))
    func timeTrialSweep() throws {
        let graph = try loadR1S1Graph()
        let bots: [(String, Double, Double)] = [("limit", 1.0, 0), ("pace", 1.55, 0), ("fast", 1.8, 0), ("weaver", 1.4, 1.2)]
        let cars: [CarID] = ["nippy", "saunter", "errand"]
        let seeds: [UInt64] = [1_406_001, 1_406_002, 1_406_003, 777, 4242, 90210]
        var rows = ["bot,car,seed,outcome,driven,final,medal,points,coins,nearMisses,longestChain,nmPoints,crashes,wrecks,tickets,resets,stallMax,stallAt,topSpeed,driftBanked,driftPoints,pen"]
        for (name, factor, amp) in bots { for car in cars { for seed in seeds {
            var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", car: car, seed: seed, vanSeed: 11), tuning: loadTuning(), road: graph)
            let start = try #require(graph.pose(on: LaneRef(road: RoadID("rt01"), lane: 1), atDistance: 0))
            sim.placePlayer(start, speedMps: 0)
            var bot = BiasBot(road: graph, factor: factor, amplitude: amp)
            var result: RunResult?
            var nmPoints = 0, resets = 0, driftBanked = 0, driftPts = 0
            var slow = 0, stallMax = 0, stallAt = 0
            for _ in 0..<(60 * 700) {
                let ev = sim.tick(bot.input(sim.state))
                for e in ev {
                    switch e {
                    case .nearMiss(let n): nmPoints += n.points
                    case .playerReset: resets += 1
                    case .driftEnded(let d): if d.outcome == .banked { driftBanked += 1; driftPts += d.score.points }
                    case .ended(let r): result = r
                    default: break
                    }
                }
                if case .running = sim.state.phase {
                    if sim.state.player.speedMps < 1 { slow += 1; if slow > stallMax { stallMax = slow; stallAt = Int(sim.state.route.distanceAlongMetres) } } else { slow = 0 }
                }
                if case .ended = sim.state.phase { break }
            }
            if result == nil { result = sim.makeResult(.quit) }
            let r = try #require(result)
            let pen = r.penalties.reduce(0.0) { $0 + $1.timeSeconds }
            rows.append("\(name),\(car.rawValue),\(seed),\(r.outcome),\(String(format: "%.1f", r.drivenSeconds)),\(String(format: "%.1f", r.finalSeconds)),\(r.medal?.rawValue ?? "none"),\(r.points),\(r.coinsEarned),\(r.stats.nearMisses),\(r.stats.longestChain),\(nmPoints),\(r.stats.crashes),\(r.stats.wrecks),\(r.stats.tickets),\(resets),\(String(format: "%.1f", Double(stallMax) / 60)),\(stallAt),\(String(format: "%.1f", r.stats.topSpeedMps)),\(driftBanked),\(driftPts),\(String(format: "%.0f", pen))")
            print("TT", rows.last!)
        } } }
        try write("M2-tt.csv", rows)
    }

    @Test(.enabled(if: on("drift")), .timeLimit(.minutes(60)))
    func driftSweep() throws {
        // Empty straight road, 90 s runs. Pattern: handbrake duty cycle and steer square wave. Looks for the best points/s a bot can sustain.
        var rows = ["car,assist,pattern,steerAmp,halfPeriod,hbOn,hbOff,throttle,points,perSec,driftsBanked,driftsLost,longestDriftS,avgSpeed,resets,crashes,endSpeed"]
        let cars: [CarID] = ["nippy", "saunter", "errand"]
        let assistSets: [(String, DrivingAssists)] = [("standard", .standard), ("off", .off)]
        var patterns: [(String, Double, Double, Double, Double, Double)] = []   // name, amp, halfPeriod, hbOn, hbOff, throttle
        for amp in [0.6, 1.0] { for hp in [0.5, 1.0, 2.0, 4.0] { for thr in [0.6, 1.0] { patterns.append(("weave", amp, hp, 99, 0, thr)) } } }
        for on in [0.8, 1.5, 3.0] { for off in [0.5, 1.0] { patterns.append(("pulse", 1.0, 99, on, off, 1.0)) } }
        patterns.append(("hold", 0.5, 99, 99, 0, 1.0)); patterns.append(("hold", 1.0, 99, 99, 0, 1.0))
        for car in cars { for (aname, assists) in assistSets { for p in patterns {
            let setup = RunSetup(mode: .timeTrial, sections: [SectionID("t1s1")], car: car, ranked: false, seed: 7, gameClock: driveGameClock, vanSeed: nil, assists: assists)
            var sim = try runningSim(road: StraightRoad(lengthMetres: 200_000), setup: setup)
            var banked = 0, lost = 0, longest = 0.0, resets = 0, crashes = 0
            var speedSum = 0.0
            let ticks = 90 * 60
            for t in 0..<ticks {
                let s = Double(t) / 60
                var steer = 0.0, hb = false
                if sim.state.player.speedMps < 25 && s < 15 { steer = 0 }       // accelerate first
                else {
                    let u = s - 12 > 0 ? s - 12 : 0
                    if p.0 == "weave" { steer = (Int(u / p.2) % 2 == 0 ? 1 : -1) * p.1; hb = true }
                    else if p.0 == "pulse" { let cyc = p.3 + p.4; hb = u.truncatingRemainder(dividingBy: cyc) < p.3; steer = (Int(u / cyc) % 2 == 0 ? 1 : -1) * p.1 }
                    else { steer = p.1; hb = true }
                }
                let inp = PlayerInput(steer: steer, throttle: p.5, brake: 0, held: hb ? [.handbrake] : [])
                for e in sim.tick(inp) {
                    switch e {
                    case .driftEnded(let d): if d.outcome == .banked { banked += 1; longest = max(longest, d.score.seconds) } else { lost += 1 }
                    case .playerReset: resets += 1
                    case .contact: crashes += 1
                    default: break
                    }
                }
                speedSum += sim.state.player.speedMps
                if case .ended = sim.state.phase { break }
            }
            let pts = sim.state.score.points
            rows.append("\(car.rawValue),\(aname),\(p.0),\(p.1),\(p.2 == 99 ? 0 : p.2),\(p.3 == 99 ? 0 : p.3),\(p.4),\(p.5),\(pts),\(String(format: "%.1f", Double(pts) / 90)),\(banked),\(lost),\(String(format: "%.1f", longest)),\(String(format: "%.1f", speedSum / Double(ticks))),\(resets),\(crashes),\(String(format: "%.1f", sim.state.player.speedMps))")
        } } }
        try write("M2-drift.csv", rows)
    }

    @Test(.enabled(if: on("merge")), .timeLimit(.minutes(120)))
    func mergeSweep() throws {
        let merge = TrafficFairMergeTests()
        let seeds: [UInt64] = TrafficFairMergeSweepTests.seeds + [9137, 9274, 9411, 9548, 9685, 9822, 10_000, 10_500, 11_000, 11_500, 12_000, 13_000, 14_000]
        var rows = ["fraction,seed,startLane,holdS,hardContacts,contacts"]
        let fractions = (ProcessInfo.processInfo.environment["BALANCE_FRACTIONS"] ?? "0.0,0.25,0.4,0.5,0.6,0.75,1.0").split(separator: ",").compactMap { Double($0) }
        for fraction in fractions {
            for seed in seeds {
                var stall = 0.0
                var hard: [String] = []
                let c = try merge.carefulContacts(van: 11, traffic: seed, startLane: 0, deadLaneFraction: fraction, stallSeconds: &stall, hard: &hard)
                rows.append("\(fraction),\(seed),0,\(stall),\(hard.count),\(c.count)")
                print("MERGE", rows.last!)
            }
        }
        try write(ProcessInfo.processInfo.environment["BALANCE_FRACTIONS"] == nil ? "M2-merge.csv" : "M2-merge2.csv", rows)
    }
}

@Suite struct BalanceM2Trace {
    @Test(.enabled(if: on("trace")), .timeLimit(.minutes(20)))
    func trace() throws {
        let graph = try loadR1S1Graph()
        let cases: [(String, Double, Double, CarID, UInt64)] = [("pace", 1.55, 0, "nippy", 777), ("pace", 1.55, 0, "saunter", 777), ("weaver", 1.4, 1.2, "saunter", 777)]
        var lines: [String] = []
        for (name, factor, amp, car, seed) in cases {
            var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", car: car, seed: seed, vanSeed: 11), tuning: loadTuning(), road: graph)
            sim.placePlayer(try #require(graph.pose(on: LaneRef(road: RoadID("rt01"), lane: 1), atDistance: 0)), speedMps: 0)
            var bot = BiasBot(road: graph, factor: factor, amplitude: amp)
            for t in 0..<(60 * 120) {
                let ev = sim.tick(bot.input(sim.state))
                let p = sim.state.player
                for e in ev { switch e { case .contact, .playerReset, .ticket, .wrongWayPrompt, .resetOffered: lines.append("\(name) \(car.rawValue) t=\(t) EVENT \(e)"); default: break } }
                if t % 120 == 0 { lines.append("\(name) \(car.rawValue) t=\(t/60)s d=\(Int(sim.state.route.distanceAlongMetres)) v=\(String(format: "%.1f", p.speedMps)) pos=(\(Int(p.pose.position.x)),\(Int(p.pose.position.z))) yaw=\(String(format: "%.2f", p.pose.yaw)) surf=\(p.dynamics?.surfaceFront.rawValue ?? "?")/\(p.dynamics?.surfaceRear.rawValue ?? "?") pts=\(sim.state.score.points) side=\(sim.state.route.onSideRoad) ww=\(sim.state.route.wrongWay) lim=\(sim.state.route.speedLimitMph)") }
                if case .ended = sim.state.phase { break }
            }
        }
        try write("M2-trace.txt", lines)
    }
}

@Suite struct BalanceM2Drift2 {
    /// Closed loop: handbrake kick for `kick` s with full steer, then steer = sign * gain * slip/20deg (counter-steer), throttle `thr`, handbrake optional hold.
    @Test(.enabled(if: on("drift2")), .timeLimit(.minutes(30)))
    func closedLoop() throws {
        var rows = ["car,assist,sign,gain,kick,thr,holdHB,biasSteer,points,perSec,banked,lost,driftPts,longestS,avgSpeed,avgSlipDeg,contacts,resets,endSpeed"]
        for car in ["nippy", "saunter", "errand"] as [CarID] { for (an, assists) in [("standard", DrivingAssists.standard), ("off", DrivingAssists.off)] {
            for sign in [1.0, -1.0] { for gain in [0.0, 1.0, 3.0] { for kick in [0.4, 0.8] { for thr in [0.3, 0.6, 1.0] { for bias in [0.0, 0.5, 1.0] {
                let setup = RunSetup(mode: .timeTrial, sections: [SectionID("t1s1")], car: car, ranked: false, seed: 7, gameClock: driveGameClock, vanSeed: nil, assists: assists)
                var sim = try runningSim(road: StraightRoad(laneCount: 16, lengthMetres: 1_000_000), setup: setup)
                var banked = 0, lost = 0, longest = 0.0, contacts = 0, resets = 0, driftPts = 0
                var speedSum = 0.0, slipSum = 0.0, n = 0
                for t in 0..<(60 * 40) {
                    let s = Double(t) / 60
                    var steer = 0.0, hb = false
                    let v = sim.state.player.speedMps
                    let slip = sim.state.player.dynamics?.slipAngleRear ?? 0
                    if s < 12 || (v < 20 && s < 14) { steer = 0 }
                    else if s < 12 + kick { steer = 1; hb = true }
                    else { steer = max(-1, min(1, bias + sign * gain * slip / (20 * DMath.pi / 180))) }
                    let inp = PlayerInput(steer: steer, throttle: s < 12 ? 1 : thr, brake: 0, held: hb ? [.handbrake] : [])
                    for e in sim.tick(inp) { switch e {
                        case .driftEnded(let d): if d.outcome == .banked { banked += 1; driftPts += d.score.points; longest = max(longest, d.score.seconds) } else { lost += 1 }
                        case .contact: contacts += 1
                        case .playerReset: resets += 1
                        default: break } }
                    if s >= 12 { speedSum += sim.state.player.speedMps; slipSum += abs(slip) * 180 / DMath.pi; n += 1 }
                }
                let pts = sim.state.score.points
                rows.append("\(car.rawValue),\(an),\(sign),\(gain),\(kick),\(thr),0,\(bias),\(pts),\(String(format: "%.1f", Double(pts) / 28)),\(banked),\(lost),\(driftPts),\(String(format: "%.1f", longest)),\(String(format: "%.1f", speedSum / Double(max(n, 1)))),\(String(format: "%.1f", slipSum / Double(max(n, 1)))),\(contacts),\(resets),\(String(format: "%.1f", sim.state.player.speedMps))")
            } } } } } }
        }
        try write("M2-drift2.csv", rows)
    }
}

@Suite struct BalanceM2NearMiss {
    @Test(.enabled(if: on("nm")), .timeLimit(.minutes(60)))
    func hunter() throws {
        let graph = try loadR1S1Graph()
        var rows = ["car,seed,hunt,outcome,final,points,nearMisses,longestChain,nmEvents,nmPoints,maxNmPoints,meanNmPoints,tierNear,tierClose,tierRazor,crashes,wrecks,tickets,topChainMult,medal"]
        for car in ["nippy", "errand"] as [CarID] { for seed in [1_406_001, 777, 4242, 90210] as [UInt64] { for hunt in [0.0, 1.0] {
            var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", car: car, seed: seed, vanSeed: 11), tuning: loadTuning(), road: graph)
            sim.placePlayer(try #require(graph.pose(on: LaneRef(road: RoadID("rt01"), lane: 1), atDistance: 0)), speedMps: 0)
            var bot = BiasBot(road: graph, factor: 1.3, amplitude: 0)
            var result: RunResult?
            var nm: [GameEvent.NearMiss] = []
            var maxMult = 1.0
            for _ in 0..<(60 * 500) {
                var inp = bot.input(sim.state)
                if hunt > 0 {
                    let p = sim.state.player.pose, v = sim.state.player.pose.yaw
                    let f = (x: -DMath.sin(v), z: -DMath.cos(v)), r = (x: -f.z, z: f.x)
                    var best: (ahead: Double, lat: Double)?
                    var blocked = false
                    for o in sim.state.vehicles where o.id != sim.state.player.id {
                        let dx = o.pose.position.x - p.position.x, dz = o.pose.position.z - p.position.z
                        let ahead = dx * f.x + dz * f.z, lat = dx * r.x + dz * r.z
                        if ahead > -2, ahead < 30, abs(lat) < 2.0 { blocked = true }
                        if ahead > 0, ahead < 30, abs(lat) >= 2.0, abs(lat) < 4.6, o.speedMps < sim.state.player.speedMps + 12 {
                            if best == nil || ahead < best!.ahead { best = (ahead, lat) }
                        }
                    }
                    if let b = best, !blocked {
                        let want = 2.3 * (b.lat > 0 ? 1 : -1)
                        let err = b.lat - want        // positive: need to move toward it (right is positive lateral)
                        let s = Double(inp.steerQ) / 127 + max(-0.5, min(0.5, 0.25 * err))
                        inp = PlayerInput(steer: s, throttle: sim.state.player.speedMps < 36 ? 0.8 : 0, brake: 0)
                    }
                }
                let ev = sim.tick(inp)
                maxMult = max(maxMult, sim.state.score.chainMultiplier)
                for e in ev { switch e { case .nearMiss(let n): nm.append(n); case .ended(let r): result = r; default: break } }
                if case .ended = sim.state.phase { break }
            }
            if result == nil { result = sim.makeResult(.quit) }
            let r = try #require(result)
            let pts = nm.map(\.points)
            let tn = nm.filter { $0.gapMetres > 0.5 }.count, tc = nm.filter { $0.gapMetres <= 0.5 && $0.gapMetres > 0.25 }.count, tr = nm.filter { $0.gapMetres <= 0.25 }.count
            rows.append("\(car.rawValue),\(seed),\(hunt),\(r.outcome),\(String(format: "%.1f", r.finalSeconds)),\(r.points),\(r.stats.nearMisses),\(r.stats.longestChain),\(nm.count),\(pts.reduce(0, +)),\(pts.max() ?? 0),\(pts.isEmpty ? 0 : pts.reduce(0, +) / pts.count),\(tn),\(tc),\(tr),\(r.stats.crashes),\(r.stats.wrecks),\(r.stats.tickets),\(maxMult),\(r.medal?.rawValue ?? "none")")
            print("NM", rows.last!)
        } } }
        try write("M2-nearmiss.csv", rows)
    }
}
