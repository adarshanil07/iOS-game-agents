# M3 QA report (qa-engineer, 2026-12-23, main 21a5f5f, iPhone 17 only)
Lean pass: gate plus the opt-in M2QAPassUITests walkthrough (autopilot run, button steering, quality, pauses); shots copied to M3-*.png. The app is landscape and XCUIScreen saves frames rotated (harness quirk).

## 1. Automated
- PASS gate (on task/M3-qa, code identical to main): build ok, zero warnings. GameCore 152/152 timed + 305/305 rest; GameServices 75/75 before my test; GameUI 138, GameWorld 118, CoreContracts 74, RoadNetwork 71, TrafficAI 81, WorldAssets 5, Enforcement 36, PoliceAI 1. XCUITests: 8 ran, 13 opt-in skipped; LaunchSmoke, PauseUITests (20 pause/resume), SliceFlow (run to results, relaunch keeps progress), CreditsUITests all pass.
- ADDED: Packages/GameServices/Tests/GameServicesTests/SensitivityRangeFallbackTests.swift (inverted, zero, NaN, negative, default-outside range clamp like .fallback; min==max valid; SaveRepair with invalid range clamps to 0.5...2.0). 3 tests, 8 cases, pass. Branch task/M3-qa.
- NOT DONE: iPad run, performAccessibilityAudit, replay-fixture commit-note check, name audit and app-size delta. InputProcessor shares the SensitivityRange type, so it is covered by the same test.

## 2. Re-checks
- M2-BUG-A pads vs HUD: PASS on iPhone 17 (M3-button-steering, M3-hud-buttons, M3-midroute: speed, limit, gear, rev bar clear of pads). Largest Dynamic Type and iPad not checked.
- M2-BUG-B audio abort: PASS for the run (non-fresh launch, full autopilot run, no hang or abort, no LondonDrive .ips in DiagnosticReports). Cold boot is device-only.
- M2-BUG-C Low vs High: PASS, visibly different (High draws far more distant windowed buildings). M3-quality-low/high. Persistence of the choice after relaunch not checked.
- Coins and best time survive relaunch: PASS (602, 4:34.05). Pause 10x fast and background/return: PASS.
- Settings persistence: BLOCKED by M3-BUG-1. Tampered saves: unit tests only.
- Drift pill, Charlie Brown close look, medal mapping 165/185/215, T-138 drag-zone capsule: not run.

## 3. Walkthrough
- 3.1 Look: PARTIAL. Buildings have facades and windows, none floating or inside-out in the shots (M3-start-buildings, M3-late-route). Mid-route (M3-midroute) is sparse near the road: observation, compare with the design density. Charlie Brown's, flyover, close cars not captured.
- 3.3 HUD button mode PASS; drag mode not captured. 3.4 Settings and tilt fallback BLOCKED (M3-BUG-1).
- 3.5 Flow PASS: splash, menu, Time Trial, autopilot to results (4:34.05, 2,028 points, +602 coins, "No medal", correct since bronze is 215 s), Next, menu, relaunch. 3.6 Pause PASS (M3-pause).
- 3.7 icon and 3.8 log scan: not done.

## Verdict for m3
No open high or critical bug found. Open: M3-BUG-1 (low). Unverified: iPad, accessibility audits, icon, drag mode, tilt fallback, settings persistence, Charlie Brown LOD. Device-only list (plan section 4) untouched.
