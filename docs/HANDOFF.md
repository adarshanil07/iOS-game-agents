# Handoff: producer session → next session
Owner: producer · Written 2026-12-19 because the user's usage is nearly spent and the studio may move to another Claude account and/or a MacBook Pro M5 Pro.

## How to resume
1. Open the repo in Claude Code (the producer role is set in `.claude/settings.json`).
2. Say: "Read docs/HANDOFF.md, docs/TASKS.md, docs/DECISIONS.md and docs/LESSONS.md, then continue Milestone 1 as producer."
3. First action: check the branches in "Waiting for review" below. Merge main into each, re-run `scripts/gate.sh`, then code-review (and security where noted) before merging. **Never merge without the gate**: twice today, two separately green branches failed together.

## Where we are
- Milestone 0 (concept + foundation): done, pushed.
- Milestone 1 (vertical slice: r1s1 A406 westbound from Charlie Brown's Roundabout, Nippy, Time Trial, traffic, cameras): 17 tasks merged on `main`. Left: the four in-flight tasks below, then T-031 integration, T-032 QA, release prep for **internal** TestFlight (D-P11).
- Main gate on last merge: PASS, 12 test bundles, ~264 tests.

## In flight when this was written (branch names)
| Task | What | Branch | State |
|---|---|---|---|
| T-024b | Traffic: oncoming carriageway, signals, sizes from data | `worktree-agent-a28cc8bf7925d1467` | Code review **approved**. After merging main, gate failed: `DrivingR1S1Tests` bot no longer reaches 4,500 m (traffic + driving integration). Fix round running; see final status below |
| T-026 | Scoring, Time Trial, economy (+ wire `RoadGraph.opposingRoads` into `TrafficRoadTags(opposing:)` once T-024b is on main) | `worktree-agent-ab26ed12e853d3ea4` | Running |
| T-027 phase 2 | RunSession, car/traffic USDZ, chase camera, effects, close-up Charlie Brown's screenshot | `worktree-agent-a4194e102e33597bf` | Running |
| T-042 | Credits UI test races the splash auto-close (gate flake) | `worktree-agent-a9200f0c468ea6a08` | Running |

Final status of each is appended at the bottom of this file as agents finish.

## Next tasks after those (all in docs/TASKS.md)
T-031 integration (platform-ui; long acceptance list of follow-ups collected from every review), T-032 QA, then release prep: app icon, privacy manifest, security full audit, release-manager archive for internal TestFlight. **Upload needs the user's explicit "go".**
Follow-up queue (not blocking the slice): T-020d, T-022b, T-023b, T-024c, T-036 sounds, T-040, T-041 (cross-machine determinism, before leaderboards).
Housekeeping: T-012 still shows `review` in TASKS but was committed long ago (1b6875d); confirm and mark done.

## Setup a new Mac needs
- Xcode 27.3 + iOS 27.3 simulators: "iPhone 17 Pro", "iPhone 17", "iPhone Air" (iPhone 16 sims are iOS 18 and can't run the app). Xcode signed in to the developer team.
- Copy by hand (never in git): `secrets/` (banned-names.txt used by the name audit, shop-names.md, apple-team-id.txt) and `Config/Signing.local.xcconfig` (or recreate it with the one-liner in `Config/Shared.xcconfig`).
- TfL key: not used yet.
- Faster-Mac idea (not built): this Mac runs Claude, the M5 runs builds over SSH via a remote mode in `scripts/gate.sh` (architect task). User needs Remote Login on the M5.

## Things only the user decides
- Upload to TestFlight ("go"); App Store Connect app record exists, bundle ID `com.adarshanil.londondrive`, team ID in `secrets/`.
- Before App Store submission (D-P15): ODbL contact line; trade mark search on the name; lawyer questions R-03, R-04.
- Whether to rewrite old pushed history containing real shop names (D-P09: left as is).

## Operating notes
- Max ~3 agents with builds at once on the 8 GB M2 (load flakes); more is fine on a bigger Mac.
- Agent worktrees sometimes start from an old commit: check `git merge-base` and merge main first.
- Gate SIM per parallel task: "iPhone 17 Pro", "iPhone 17", "iPhone Air".
- Disk: keep >5 GB free; the producer may clear Xcode build caches and finished worktree build folders (D-P07).

## Final status of in-flight tasks
(appended below)
- **T-026** (`worktree-agent-ab26ed12e853d3ea4`, 2660f4c): code review approved; security had 1 must (plausibility before bests/medals) — fixed in fix round 1 with RunPlausibility + tests; GameCore 100/100. Needs: quick security re-check of the must, architect adds "display-only" doc comment to SectionBest.bestPoints (CoreContracts), then merge (re-gate after merging main). Opposing-traffic wiring still pending T-024b.
- **T-027 phase 2** (`worktree-agent-a4194e102e33597bf`, 9aca79f): done per engineer, gate PASS (GameWorldTests 37/37), **not yet code-reviewed**. RunSession drives the real Simulation; USDZ car/traffic; chase camera; effects; tunnels. Producer look at T-027-charlie-browns.png: flyover deck with piers reads well; the roundabout junction looks fragmented (separate slip-road strips, no ring), and the large orange bars at road ends are unexplained (stop lines? barriers?) — ask in review. Perf while driving was 19 fps under heavy machine load (unrepresentative); needs material merging/instancing and a device pass. T-031 wiring steps are in docs/reports/T-027-gameplay-engineer.md.
- **T-042** (`worktree-agent-a9200f0c468ea6a08`, 7f15c73): splash test no longer races the auto-close (tolerant tap, still asserts exact OSM text); About test waits raised 10 s → 30 s. Gate PASS once. Acceptance "5 clean runs in a row" NOT yet met (machine was overloaded). Needs: 5-run proof on an idle machine, code review, merge. Small and low risk; worth merging early since it removes the main gate flake.
- **T-024b** (`worktree-agent-a28cc8bf7925d1467`, c889f66): code review approved. Fix round 1: root cause was the T-023 test bot ignoring traffic stopped at a red light; bot now yields, and the cam1/cam2 test is stricter (must reach routeLength − 60 m, past both cameras). TrafficAI unchanged. Gate: all bundles pass except the known credits UI race (LondonDriveUITests 2/3). **Not merged** because the gate wasn't fully green. Suggested order next session: merge T-042 (removes the flake) → re-gate and merge T-024b → T-026 (then wire opposing traffic) → review and merge T-027 phase 2 → T-031.
- Load note: the 40-vehicle traffic benchmark (0.5 ms) fails when several gates run at once (0.6 ms at load 13-27; 0.15 ms idle). Run final gates one at a time.

## Pushed
main and all four task branches were pushed to GitHub (origin) at the end of this session.
