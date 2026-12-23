# HANDOFF (producer)

## NEXT SESSION: M3.2 (2026-12-23, D-P32). Do NOT upload m3.1.
Your phone check found 12 issues. All are planned in docs/TASKS.md "Milestone M3.2" (T-146..T-159). The design is done (GDD §13: grip like M1, walls and cars never pin you, cameras flash at the line, the GPS "Roodle" with Pip the pigeon (name still to be cleared by security), UK road markings) and so is the art direction (docs/ART_DIRECTION.md). No code has started.
Start order when you're back (each is ~1–3 h of Mac time with builds):
1. In parallel: T-147 walls/cars (GameCore Driving), T-146 cameras (Enforcement; enforcement.json keys first), T-151 engine crackle (GameServices).
2. Then: T-148 grip, T-152 building pop-in, T-149 roads, security clears Roodle, then T-150 GPS.
3. Then: T-156 lighting/tone mapping, T-154 flicker, T-153 traffic, T-157/T-158 sky and buildings, T-159 post-process spike.
4. Full QA, balance, performance, security, preflight, then freeze v0.3.1 as tag m3.2 for your upload.
Open question for you: the art budget is £0 (free assets). £20–80 of paid car and building models would give the biggest visual jump.

## M3 READY FOR YOUR PHONE CHECK, THEN UPLOAD: tag `m3.1`, branch `release/m3`, v0.3.0 build 3 (2026-12-23 08:30)
Passed: the full gate, the security audit ("ready"), QA (no must-fix; M2 bugs A, B and C fixed), balance (no blocker), and app-review-preflight **ready** on the simulator (iPhone 175 s and iPad 65 s with no crash, 0 debug strings). T-144 makes the game go silent instead of crashing when the audio service is stuck, which was the earlier preflight blocker.
Preflight couldn't tap through the screens, so check on your phone first (about 10 min):
1. `cd ~/Projects/ios-game-agents && git fetch && git checkout release/m3`
2. Open LondonDrive.xcodeproj, plug in your iPhone, pick it as the destination. Product > Scheme > Edit Scheme > Run > Build Configuration **Release**, then Run.
3. A fresh install drops you straight into the first run (the tutorial, by design). Play 2+ minutes and check: **sound** (engine follows revs, wind, skid when drifting; if it's silent, tell me, because it may be the new audio check misfiring), the camera tutorial, finishing to the results screen, pause and resume, Settings > Graphics Low vs High, Settings > Steering > Tilt, and the new icon on the home screen.
4. If all good: set the scheme back to Debug, then Product > Archive > Distribute > TestFlight Internal Only. Paste docs/store/testflight-M3-whats-new.txt. Then `git checkout main`.
5. If anything's wrong, tell me what you saw.

> **2026-12-23 05:00: M2 hotfix READY, tag `m2.1` on branch `release/m2` (v0.2.0 build 2, gate PASS, code review and security approve).** It fixes a privacy-manifest issue App Store Connect would flag (D-P30). Upload this one; the steps below are unchanged (`git checkout release/m2` now includes the fix). If you already uploaded build 1, upload build 2 as well and expire build 1 in TestFlight.

## M2 READY TO UPLOAD: tag `m2`, branch `release/m2`, v0.2.0 (build 511571), 2026-12-22
- The archive could not be signed on this Mac (keychain refuses non-interactive signing). Archive and upload it yourself in Xcode, about 5 minutes:
  1. `cd ~/Projects/ios-game-agents && git fetch && git checkout release/m2`
  2. Open LondonDrive.xcodeproj, then Product > Archive.
  3. Organizer: Distribute App > TestFlight Internal Only. Paste docs/store/testflight-M2-whats-new.txt as "What to test".
  4. Afterwards, `git checkout main`.
- Name audit on an unsigned build of the same code: security approved the upload (docs/reports/M2-hdr-audit-security.md). The one new hit is random bytes inside a sky image's pixel data, not text. The audit tool gets a fix in T-137.
- Version, build number, bundle id, encryption flag, icon and privacy manifest all checked OK.

### Freeze details: tag `m2`, branch `release/m2` (v0.2.0), 2026-12-22 06:09
- The final M2 gate passed on everything (every bundle green; the 9 skipped LondonDriveUITests are device-only).
- Upload is the USER's job (we never upload). If the archive is not there: open LondonDrive.xcodeproj on branch release/m2 (`git checkout release/m2`), then Product > Archive, then Distribute App > TestFlight Internal Only.
- "What to test" text: docs/store/testflight-M2-whats-new.txt.
- Device checks for you (they can't be done in the simulator):
  1. Cold launch, then start a run: no crash, and engine sound plays (T-131/D-P26).
  2. Drift feel and the drift pill showing banked or lost.
  3. Button steering in Settings > Steering.
  4. Medal pace: bots don't reach bronze (D-P27); tell us if it feels too hard.
- M2 known issues: Graphics Low and High look alike (T-136); edge-case HUD crowding at the largest control scale (T-133); no tilt steering yet (T-128).
- M3 continues on main (D-P25). release/m2 is never touched by M3.

# Handoff (producer) · updated 2026-12-21 00:40
Resume: read this, docs/TASKS.md, docs/DECISIONS.md (D-P18 = user's direction and defaults), docs/LESSONS.md; continue M2 as producer.
> **Scheduled resume note (02:58, unattended `claude -p`):** found ANOTHER producer session already active on this repo (committing T-113/T-114..T-116, D-P19, T-100 review on main since ~02:25). To avoid two producers running agents and gates at once, the scheduled run stood down after one task: its gameplay-engineer finished T-100 part 3 on branch t100-mesher (694fc58: main merged, D-P19 kerb count 5, start screenshot ok; **T-100-charlie-browns.png is still the splash screen**, retake with preset "Charlie close"; the "Charlie Brown's" launch arg loses its apostrophe and falls back to Start). Gate log build/logs/gate-20261221-023731.log shows TEST SUCCEEDED; the deciding pre-merge gate is not yet run. Both sessions edited the t100-mesher worktree at the same time, so check `git log` there before acting. Only one producer session should run at a time.

M1 build 509168 is on internal TestFlight. Nothing may be uploaded, bought or published; the user uploads builds from Xcode Organizer.

## On main (M3 in progress, 2026-12-22 11:40, all work merged and pushed, nothing in flight)
M3 done: T-134 building models, T-135 buildings placed on the route (quality-aware, LOD hysteresis, fallback to boxes), T-136 Graphics Low/High really differ, T-130/T-133 HUD fixes, T-120b traffic, T-137/T-137b name audit for HDR and USDZ, T-128 tilt steering, T-138 (the black capsule is the simulator's Dynamic Island, not a bug).
No worktrees are open except `.claude/worktrees/release-m2` (the M2 freeze; never put M3 work there).

## Next (M3 remaining, roughly 6–10 h)
1. Small: T-128b (tilt review shoulds), T-129 (tier and sensitivity into tuning), T-115 (debug screenshot camera).
2. ART_STYLE group 3: M3-C1 app icon and store screenshots refresh (art-audio), M3-C2 audio pass (art-audio). Plan these as tasks first.
3. M3 wrap-up: qa-engineer full pass, playtester-balancer, security-compliance full audit and name audit, app-review-preflight, then the release-manager bumps to 0.3.0 and freezes `release/m3` and tag `m3`. The user archives and uploads in Xcode.
## Rules of thumb
Max 2 gates at once on this 8 GB Mac; deciding gate alone. Agents stop at 80 turns: brief them to report early. Clear ~/Library/Developer/Xcode/DerivedData if disk < 4 GB.

## Update 2026-12-21: T-113
- T-113: MERGED to main (done).
- Still owed before merge:
  - 5 clean runs of the Credits/SliceFlow/Pause UI tests, plus the gate, on a quiet simulator, run after the T-100 gate has finished;
  - a splash screenshot;
  - code review: APPROVED (follow-up is T-114).
- Then merge it and delete build/ in that worktree.

## Update 2026-12-21 ~03:xx
- MERGED to main: T-097/T-097b and T-100 (road mesher v2). Gate PASS, review approved, pushed.
- RUNNING:
  - T-098 RoadNetwork v2: gameplay-engineer in its own worktree, gating on iPhone 17 Pro.
  - T-113 proof: build-runner doing 5 runs plus the gate on iPhone Air, in worktree agent-a23be682cc49429e6.
- If a run is lost, restart it from the T-098 spec in TASKS.md. The T-113 proof steps: 5 runs of Credits/SliceFlow/Pause, then the gate, then the splash screenshot.
- NEXT: T-101 traffic on v2 (after T-098), T-103, T-104, T-115, T-116, T-114, T-112, QA, then the archive for the user.
- T-098 code is committed at 2adc473 on branch worktree-agent-af0b01421bfb70c47. Two GameCore tests regressed. T-098b (qa-engineer) is resolving them in the same worktree, then gating, then review, then merge.
- ~04:00: T-113 MERGED. RUNNING:
  - T-098b (qa-engineer, worktree agent-af0b01421bfb70c47, iPhone 17 Pro);
  - T-107 lighting/sky/haze (gameplay-engineer, own worktree, iPhone Air);
  - T-117 sky HDRs + props (art-audio, own worktree).
- T-117 needs a security-compliance review before merge; T-107 needs code review plus screenshots.
- The old T-113 worktree agent-a23be682cc49429e6 may still hold a build-runner sleep. Remove it once idle.
- ~05:00: the disk filled at about 04:30 (three gates at once). It was cleaned, and gates are now QUEUED one at a time by a background shell, in this order:
  1. T-098+T-098b (review approved);
  2. T-117 (security approved);
  3. T-107 (fix round b410acc done; the must is fixed).
  Logs go to the scratchpad as <worktree>-gate.log. When one passes, merge it with --no-ff and remove its worktree.
- Bugs filed: T-118 (car pinned on the rt15 verge) and T-119 (merge hold).
- ~05:35: MERGED T-098 + T-098b (gate PASS; GameCore 158/160, where the 2 are known issues T-118/T-119) and T-117 (gate PASS, security approved). Pushed.
- RUNNING:
  - T-107 gate (queued shell, iPhone 17);
  - T-118 pinned car;
  - T-101 traffic v2;
  - T-116 visual fixes.
  Each of the three tasks is a gameplay-engineer in its own worktree, told NOT to run gate.sh. The producer gates each one in turn.
- ~07:00: MERGED T-107 (lighting). Gate queue (background shells, one at a time, logs in the scratchpad as <T>-gate.log):
  T-116 → T-118 → T-101 → T-122 → T-123.
  All of them have review/security approval:
  - T-122: security re-approved after the f44e4ef save-decode fix;
  - T-123: security approved.
  Merge each with --no-ff as it passes. Then T-124 (car wiring), T-103 (scoring/HUD), T-104 (settings), T-120, T-121. Then a combined gate on main, then QA, then the archive for the user.
- ~08:00: MERGED T-118, T-122. Gate queue: T-123 (running) → T-116 re-gate → T-103.
  Agents running:
  - T-101 fix round: traffic regressions after T-118, worktree agent-a85b355be9bb44ebe;
  - T-114: pause-menu flake, platform-ui;
  - T-104: settings, platform-ui.
  T-125 tuning is committed in the T-103 branch. D-P21 sets the merge hold at 4.5 s.
- ~09:00: the disk dropped to about 0.2 GB. Builds from 3 agents plus a gate filled it. The T-101 fix round stopped with uncommitted work, which I saved as WIP commit 3ba83ec. Its next step: measure merge holds at deadLaneFraction 0.5 over 13 seeds, delete ZZDebugTests.swift, then full swift test (see the T-101 report).
  Gate queue: T-103 (running) → T-104 → T-116 (third try) → T-127.
  T-124 (cars) and T-114 (pause) are still running. Do not start new builders until free space is above about 4 GB.
- ~11:00: the user said "keep going". MERGED so far today: T-104, T-116.
  Gate queue (serial, background shells): T-103 (running) → T-114 → T-124 → T-101 → T-127 (re-run; the first run had its macOS phase killed from outside).
  Code-only agents (no builds because of the disk): T-103b HUD, T-126 settings wiring, T-121 run wiring/IBL. Queue their gates after T-127.
  Then T-120 (traffic follow-ups, after T-101 merges), a combined gate on main, QA, then the archive for the user.
- ~12:00: all code work is reviewed and approved; only gates are left. Queue (serial): T-103 (running) → T-114 → T-124 → T-101 → T-127 → T-121 → T-126. Logs are in the session scratchpad.
  - T-126: settings wiring plus button steering, with security approved. Tilt is hidden (T-128).
  - T-121: geometryOrThrow plus IBL receivers (D-P23).
  - T-103b HUD has a must-fix pending: forward GameEvent.DriftEnd through RunViewModel. Start it after T-126 merges (shared file).
  - New tasks: T-128 tilt, T-129 tuning for the tier and sensitivity.
- ~14:40 PAUSED: the user is using the Mac. Nothing is running; no gate is queued (the waiting chains are gone).
  Merged today: T-103, T-125, T-114, T-101 (closes T-119), T-127, T-121, T-123/T-124.
  To resume, in order:
  1. T-120 (worktree agent-adbef3ec881de4d4c): gate FAIL on 1 test, TrafficFollowUp120Tests.swift:25-26 (rejected vs accepted spawn RNG state differs). Needs a fix round: the test's assumption or a real draw-order bug.
     Sweep results: deadLaneSpawnFraction 0.25 gives max hold 2.85 s, 0.5 gives 3.33 s (seed 777), 0.75 gives 2.17 s, with no hard contacts at any value. Designer to consider 0.75.
  2. T-126 (worktree agent-a265fbf08721a5ea5, head 9ade393, test compile errors fixed): re-gate.
  3. T-112 (worktree agent-a0901f4cdad0a0f6c, b55c155; code review and security approve): run `swift test --package-path tools/MapPipeline` once, then merge.
  4. T-103b (worktree agent-a9224adbbe004b7bc): must forward GameEvent.DriftEnd through RunViewModel after T-126 merges; review items are in the earlier notes.
  5. Combined gate on main, QA pass with screenshots (including a lit prop for T-121), then the archive for the user's TestFlight upload.
