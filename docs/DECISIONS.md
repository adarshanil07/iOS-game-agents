# Decisions
owner: technical-architect (tech) and producer (scope). Newest first.

## 2026-12-20 · D-A25 Simulation version stamps logs and ghosts; M2 fields encode only when non-default (technical-architect)
Context: the M2 dynamic model changes what every input sequence produces, so M1 input logs cannot re-simulate, but pinned digests and saved M1 ghosts must stay valid. Choice: `SimulationVersion.current` (1 now; 2 when T-095 lands) stored in `InputLog` and `GhostTrack`, absent = 1; `canResimulate`/`isCurrentPhysics` gate replay and plausibility. Every new field (`VehicleState.dynamics`, `PlayerInput.held`, `RunSetup.assists`, `simulationVersion`, route v2 keys) is omitted from the JSON at its old default. Why: no migration, no digest churn, old ghosts still play. Rules out: re-simulating logs across physics versions, and using M1 ghosts for leaderboard plausibility after M2.

## 2026-12-20 · D-A24 M2 driving = single-track dynamic model with data-driven assists; ranked uses one fixed assist set (technical-architect)
Context: D-P18 asks for arcade-realistic driving; M1 is a kinematic rail (no slip, weight or drift). Choice: bicycle model with tyre curve, friction circle, filtered load transfer and powertrain, 4 substeps per tick, kinematic blend below ~3 m/s; assists (steering, stability, traction, ABS, counter-steer) as named levels in `RunSetup.assists` with strengths in tuning; ranked runs use `DrivingAssists.rankedDefault` (= `.standard`, so ranked setups encode as before). Why: slip, drift and weight at ~40 flops per substep, tunable by the designer, deterministic. Rules out: a 4-wheel rigid body or RealityKit physics for rules (D-A05 stands), and per-player assists in ranked.

## 2026-12-20 · D-A23 Road edges are ordered bands in route data; one rule gives drivable, kerb, barrier and outer lines (technical-architect)
Context: M1 treats everything outside the lanes as a wall, so there is no verge, hard shoulder, kerb strike or real barrier, and the renderer guesses edges. Choice: route format 2 `RoadData.edges` (per side: edge line, bands outward, optional barrier), junction surface polygons, structures, barrier lines and a terrain grid, all optional; `drivableEdges` = lanes + taper + paved bands, `edgeLines` adds kerb/barrier/outer; `RoadQuerying.surface(at:)`/`barrier(near:)` answer physics from the same data. Grip per surface kind is tuning (`SurfaceTuning`), not in `SurfaceSample`, so RoadNetwork stays tuning-free. Loaders accept format 1 and 2 during M2. Why: one source of widths for pipeline, physics and meshes (extends D-A19). Rules out: renderer-only kerbs/verges, and physics deriving edges by summing lanes.

## 2026-12-20 · D-A22 DMath is a contract; no libm transcendentals on simulation paths (technical-architect)
Context: libm `sin`/`cos`/`atan2`/`exp` may differ by a bit across devices and OS versions, which breaks replays, ghosts and future Drive Together; M2 physics adds much more maths (T-041). Choice: `DMath` moved from GameCore to CoreContracts (GameCore keeps a typealias), the remaining call sites (RoadGraphBuilder, TrafficDirector spawning/joints/lane change, EnforcementGeometry, HUDSnapshot) switched, and `DeterminismLintTests` fails the gate on any libm transcendental in CoreContracts, RoadNetwork, TrafficAI, PoliceAI, Enforcement or GameCore. Why: cross-device bit-exactness at ~1e-11 accuracy. Rules out: `Foundation.sin`/`exp`/`pow` in simulation code; new functions go into `DMath` via the architect.

## 2026-12-20 · D-A21 iPad lists all four orientations, iPhone landscape only, one window (producer, technical-architect)
Apple TN3192 asks resizable apps to support all orientations and drop `UIRequiresFullScreen`, so the iPad lists all four and the key is not used; `UIApplicationSupportsMultipleScenes` is false (partial `Config/App-Info.plist`, merged by the build) because two windows would share one save file. Rules out: assuming a landscape shape in iPad layouts, and a second window.

## 2026-12-19 · D-P06 Foundation checkpoint approved (producer, delegated)
Approved docs/ARCHITECTURE.md and the starter project (T-003): gate PASS on iPhone 17 Pro, code-reviewer approve (after fix round 1), security-compliance approve. Min iOS 26.0. Vertical slice follows the architect's 4-wave plan (docs/reports/T-003-technical-architect.md) with at most 3 agents at once; order by critical path T-020 → T-022 → T-023 → T-026 → T-031.

## 2026-12-19 · D-P05 Real shop names leave the public repo; history left for the user (producer)
Security R-19: real shop names and the real-to-spin-off mapping are kept in git-ignored secrets/ from T-013 onward. Commit 76d4eeb (already pushed, public) still contains them in docs/reports/T-007-game-designer.md. Removing them from history needs a force push, which the producer must not do; the user decides in the morning whether to make the repo private and/or rewrite history.

## 2026-12-19 · D-A20 Gate runs bundles with timing tests one test at a time (technical-architect)
Context: the macOS gate step ran up to 116 tests at once, so a traffic benchmark that takes 0.12 ms alone could measure over its 0.5 ms limit. Choice: `scripts/gate.sh` runs every GameCore test bundle whose sources read a clock (today RoadNetworkTests and TrafficAITests) with `--no-parallel`, then all other bundles in parallel. The timed list is found by scanning the test sources, so a new benchmark is covered without editing the gate. Each run must report exactly the number of tests that `swift test list` gives for it, and zero tests fails, because `swift test` exits 0 when a filter matches nothing. Why: running everything serially added 33 to 40 s (budget 30 s). The simulator run is unchanged: the scheme already sets `parallelizable = NO` on every bundle, and its log shows one test at a time. Rules out: loosening limits or retrying, turning on parallel testing in the scheme while it holds benchmarks, and XCTest cases in GameCore (the count reads Swift Testing only, so they would fail the gate). It does not shield benchmarks from other programs on the Mac.

## 2026-12-19 · D-A19 Lane drops: a straight taper at the start of the narrower road (technical-architect)
Context: route roads are constant-width ribbons, so at 1750 m (5 to 3 lanes) and 3807 m (3 to 2) the outer lanes ended in a wall and a wreck. Choice: optional `RoadData.startTaper` (extra metres left and right, length), written by the pipeline, and one pure rule, `DrivableEdges` / `RoadData.drivableEdges(atDistance:)`, used by RoadNetwork, the pipeline and rendering. Suggested length 80 m.
- **Lane and distance in the taper:** the nearest real lane (so the outermost one) of the narrower road, with a larger `lateralOffset`; distance is the normal projection on the centre line. No new lanes: cameras, HUD and progress see the same road, and traffic never uses the extra surface. Rules about a lane's kind must ignore a car more than half a lane from its centre.
- **Contact:** the kerb normal leans forward by the taper slope (`RoadQuerying.taperNormal`). Slope is capped at 0.1 in the type, so contact is a scrape at any speed up to 60 m/s; at 30 m/s over 80 m it is about 1.4 m/s.
- **Side roads and junctions in the taper** add to the drivable surface (union; the nearest lane centre decides the road, as today). A solid prop, a building or the other carriageway inside the extra surface fails the map build: nothing is moved or shortened silently.
- **Opposing carriageway:** not now. Only AI follows it, on lane links. The field works for any role, so it is one condition in the pipeline later.
Rules out: curved tapers, tapers at a road's end, and summing lane widths to find a road's edge. Rejected: extending the dropped lane as a real lane (traffic, links and HUD would see it) and softening the wall contact (a car would still stop dead across its lane).

## 2026-12-19 · D-A18 GameUI reaches restart failures and sound stop through the protocols (technical-architect)
Context: T-031 wires the real run. `RunSession.restartError` was only on the concrete type, and `FeelPlaying` had no way to silence the engine loop on pause or to build sounds at load. Choice: `RunSessionDriving.restartError` (default nil for scripted sessions); `FeelPlaying.warmUp()` and `stopAll()` (both already on `FeelPlayer`). `restart()` keeps its setup, so each new Time Trial attempt builds a new session with a fresh `vanSeed` (D-P10). Why: GameUI stays testable with fakes. Rules out: casting to `RunSession` or `FeelPlayer` for these; `restart()` as "Drive again" in Time Trial.

## 2026-12-19 · D-A17 GameEvent.cameraPassed says "went past", separate from the outcome (technical-architect)
Context: tutorial step 4 must complete after any van pass (GDD 4.6.1, D-42), but an unseen pass sends neither `cameraPassedLegally` nor a ticket, and the HUD warning going away is ambiguous (it also goes away when the player leaves the carriageway). Choice: additive `GameEvent.cameraPassed(CameraID)`, sent by Enforcement once per pass whatever the outcome, with no points, stats or feel cue; timing is in the case's doc comment. Leaving the van's carriageway does not send it by itself, because the nearest-road test flickers at junction mouths (r1s1_van4); the pass ends when the player is back on the carriageway at or past the van. Why: scoring and feel keep using `cameraPassedLegally` unchanged. Events are not part of `RunState`, saves or replays, so digests and old files are unaffected. Rules out: rewarding `cameraPassed`.

## 2026-12-19 · D-A16 Gate requires every test target to run and fails closed on its own summary (technical-architect)
Context: T-020b found the gate log looked as if GameServices tests were skipped; T-020b code review then found the per-bundle summary could print nothing (python3 crash, bad JSON) and still PASS, and that a `.testTarget(` written over several lines would be missed. Choice: `scripts/gate.sh` writes `build/gate.xcresult`, prints passed/total per bundle and fails if any `.testTarget` in `Packages/*/Package.swift` or the UI test bundle ran no tests; the summary must exit 0 and end with a `GATE-SUMMARY-OK` marker, else the gate fails; declarations are matched across lines (name: first) and the gate fails if the count of `.testTarget(` differs from the count of names read. Why: D-A10, a check that passes by doing nothing proves nothing. Rules out: new test targets not in the scheme, `.testTarget(` with `name:` not first, treating an empty summary as success.

## 2026-12-19 · D-A15 Route files ship as a folder reference; signing is an optional local include (technical-architect)
Context: T-020b needed `data/routes/*.route.json` in the app, and D-P12 keeps the Team ID out of the public repo. Choice: `data/routes` is a folder reference copied to `LondonDrive.app/routes/` (everything in the folder ships); `Config/Shared.xcconfig` keeps `DEVELOPMENT_TEAM =` and ends with `#include? "Signing.local.xcconfig"`, git-ignored via `*.local.xcconfig`. Why: adding a route never edits the project file; simulator builds and the gate work with no signing file, archives pick it up. Rules out: per-file route resources, a Team ID in any tracked file, a required signing include.

## 2026-12-19 · D-A14 HUDSnapshot reports the nearest traffic ahead (technical-architect)
Context: tutorial step 3 (T-028) points at the nearest car in front. Choice: `HUDSnapshot.nearestTrafficAheadMetres: Int?` (whole metres, plan view, centre to centre) and `nearestTrafficAhead: VehicleID?`; "ahead" = in front of the heading and within max(4 m, 0.5 x forward distance) to either side; computed in GameCore by the pure helper `HUDSnapshot.nearestTrafficAhead(of:in:)`. Why: the rule stays deterministic and testable; GameUI/GameWorld only read it. Rules out: GameUI or RealityKit measuring distances to decide tutorial state.

## 2026-12-19 · D-A13 RunSetup.vanSeed is separate from seed and encoded only when it differs (technical-architect)
Context: D-P10 makes the Time Trial van spot random per run while traffic stays comparable. Choice: `RunSetup.vanSeed: UInt64` (init param defaults to `seed`); encoded only when it differs from `seed`, decoded as `seed` when missing; `RunResult` and `GhostTrack` read it from `setup`; Enforcement seeds its own van generator from `vanSeed ^ placementSeedSalt`, never the traffic stream. Why: old saves decode unchanged and the pinned `DigestTests` digest stays valid; traffic depends on `seed` only. Rules out: deriving the van spot from the traffic seed in Time Trial, always writing `vanSeed`.

## 2026-12-19 · D-A12 FeelPlaying exposes reduce-motion and effects-volume setters (technical-architect)
Context: GameUI settings must reach haptics/audio feel through the protocol, not the concrete type. Choice: `FeelPlaying` gains `setReduceMotion(_:)` and `setEffectsVolume(_:)` (already on `FeelPlayer`). Why: settings stay testable with a fake. Rules out: GameUI depending on `FeelPlayer` directly.

## 2026-12-19 · D-A11 Camera vans carry a placement; level type mobileSpeed is an alias (technical-architect)
Context: D-P08 adds a parked mobile camera van on a design spot. Choice: `CameraData.placement: VanPlacement?` (`verge` | `sideRoadMouth`), default nil and omitted from JSON when nil; `CameraType(levelType:)` maps `mobileSpeed` to `.mobileVan`, decoding accepts both, encoding always writes `mobileVan`. Why: additive, existing route files keep identical bytes; one canonical name in output. Rules out: a second camera type for the same van, placement inferred in GameWorld.

## 2026-12-19 · D-A10 Checks fail closed; contracts validate on decode (technical-architect)
Context: T-003 code and security review found the name audit passing when it scanned nothing, `Digest.of` returning 0 on encode failure, and synthesised decoding bypassing `TickRate`/`PlayerInput` invariants. Choice: the audit exits 2 on a missing/empty list, unreadable or missing paths, no paths or no files, and scans folders recursively as bytes (UTF-8 and UTF-16); `Digest` encodes non-finite floats as strings and traps on any other failure, with a pinned digest test; `TickRate` and `PlayerInput` validate in `init(from:)`; ids encode as plain strings; outcome timers count whole ticks. Why: a check that can pass by doing nothing proves nothing (LESSONS [all]). Rules out: `try?` with a default in any check, digest or loader.

## 2026-12-19 · D-A09 Real names live only in git-ignored secrets/ (technical-architect)
Context: the repo is public; security T-003 M2/M3. Choice: the banned real-name list and the real-to-spin-off mapping live only in `secrets/banned-names.txt` (`Name` or `Name => Spin-off` per line), the audit default; audit output names list entries by number, not name; route `destination*` tags are rewritten to spin-off names or dropped, and dropped entirely when the builder has no list; POIs (`shop`, `amenity`, `craft`, `office`, `tourism`) are never classified as highways. Why: a public list mapping real shops to spin-offs is evidence of intent (R-07), and sign text is still a shop name in the app. Rules out: the list in `docs/`, `data/`, tests or CI logs; keeping raw destination text.

## 2026-12-19 · D-A08 Competitive switch is a compile condition (technical-architect)
Context: GDD 5.1 needs one build-time flag with no remote config. Choice: `NINE_PLUS_BUILD` compile condition set through `COMPETITIVE_CONDITION` in `Config/App.xcconfig`, read once in the App target into `FeatureFlags`, passed down. All Game Center code lives in `App/Competitive/`, every file wrapped in `#if !NINE_PLUS_BUILD` (the only folder allowed to `import GameKit`); `BuildFlags.leaderboards()` returns `DisabledLeaderboards` in 9+, and `AppServices.slice` forces `DisabledLeaderboards` whenever the flag is off. Why: the 9+ binary then contains no Game Center code and links no GameKit (checked: the 9+ build has no `CompetitiveServices` symbols; QA adds an `otool -L` check once GameKit is used); packages stay testable with both values injected. Rules out: Info.plist or remote toggles, per-player settings, Game Center code in packages.

## 2026-12-19 · D-A07 Map pipeline is an offline Swift tool sharing the app's schema (technical-architect)
Context: a new road must be data, not code; real shop names must never reach the bundle. Choice: `tools/MapPipeline` (Mac-only SwiftPM tool depending on CoreContracts) runs fetch (Overpass, optional TfL with key from Keychain `tfl-app-key`) → allow-list tag sanitiser → build → `data/routes/<section>.route.json` → name audit. Why: one schema for tool and game; allow-list beats deny-list for names; no Python/Node dependencies. Rules out: runtime OSM loading, map tiles, any third-party map SDK, merging TfL features into OSM features.

## 2026-12-19 · D-A06 Saves are a Codable file with HMAC, not SwiftData (technical-architect)
Context: slice saves Coins, best times and settings; security needs integrity checks and per-field repair. Choice: `save.json` envelope with HMAC-SHA256 (Keychain key), atomic write + backup, versioned migrations. Why: tiny data, deterministic encoding, easy tamper checks and tests. Rules out: SwiftData/CloudKit sync in v1.

## 2026-12-19 · D-A05 Arcade kinematic driving in GameCore; no RealityKit physics for rules (technical-architect)
Context: ghosts, replays and later Game Center races need determinism. Choice: fixed 60 Hz GameCore simulation, seeded per-subsystem RNG streams, own collision; RealityKit only renders and animates. Ghosts store poses (10 Hz) plus input logs; races share the seed and sync snapshots. Why: testable, replayable, frame-rate independent. Rules out: physics-engine handling, lockstep multiplayer across OS versions.

## 2026-12-19 · D-A04 Traffic, police and enforcement are separate SwiftPM targets (technical-architect)
Context: T-003 acceptance requires separate testable modules. Choice: TrafficAI, PoliceAI, Enforcement and RoadNetwork targets inside the GameCore package, each seeing only CoreContracts (`TrafficModel`, `PoliceModel`, `EnforcementModel`, `RoadQuerying`), each with its own test target and the `StraightRoad` fake. Why: parallel work on separate paths, tests without the full game. Rules out: AI code reaching into Simulation internals.

## 2026-12-19 · D-A03 Classic project file with folder-synchronized groups; JSON format deferred (technical-architect)
Context: the user was asleep, so the project was created from the command line, not Xcode's New Project window. Choice: `LondonDrive.xcodeproj` (objectVersion 77) with folder-synchronized `App/` and `UITests/`, local packages as package folders, settings in `Config/*.xcconfig`, shared scheme listing every package test target. Xcode 27.3 could convert to the JSON format, but converting without opening Xcode is untested and `scripts/gate.sh` looks for `*.xcodeproj`. Revisit when the user opens the project in Xcode. Rules out: build settings in the project file, per-file project entries.

## 2026-12-19 · D-A02 Neutral identifiers (technical-architect)
Bundle id `com.adarshanil.londondrive`, target/scheme `LondonDrive`, product ids `com.adarshanil.londondrive.<name>`, leaderboard ids `lb.*` (GROWTH 1.2). The working title appears only as the home-screen display name (`APP_DISPLAY_NAME` in `Config/App.xcconfig`, one line to change) and in a prototype label.

## 2026-12-19 · D-A01 Minimum iOS 26.0; gate simulator iPhone 17 Pro (technical-architect)
Context: target hardware iPhone 13+; Xcode 27.3 with only iOS 26.1 and 18.2 simulator runtimes installed. Choice: iOS/iPadOS 26.0. Why: `MeshInstancesComponent` (traffic, buildings, props), RealityView post-processing and the Declared Age Range API with no availability forks; iOS 26 runs on iPhone 11 and later. Consequence: the gate runs on `SIM="iPhone 17 Pro"` (parallel: "iPhone 17", "iPhone Air"); the iPhone 16 simulators (iOS 18.2) cannot run the app. Rules out: iOS 18/17 players (small share by a 2027 launch).

## 2026-12-19 · D-P04 Concept checkpoint approved (producer, delegated)
Approved docs/GDD.md, docs/MONETIZATION.md, docs/GROWTH.md and docs/SECURITY.md (T-001 to T-011) with the recommended defaults: sections at 1:1 scale, M11 J5 southbound, Shake the Tail, 13+ with competitive switch, spin-off shops, 7-day calendar, no ATT, AdMob behind the R-01 hard stop, Slip Away as internal working title only. Still open (not blocking Foundation): T-012 achievement renames and 9+ event fill; map data marked verified:false needs a map-data check before art; trade mark searches by the user before any public use of a name; lawyer questions R-03, R-04, Drive Together Online Safety Act (pre-launch).

## 2026-12-19 · D-P03 Cross-document differences resolved (producer, delegated)
From GDD §11 and T-008:
- Leaderboard ids use `lb.st.*` (Shake the Tail), per security T-008; no id contains the working title.
- Achievement "Slipped Away" renamed "Clean Getaway"; "Charlie's Champion" and "Houdini on Wheels" renamed (Peanuts/HOUDINI marks); launch event is "North Circular Challenge". Real place name "Charlie Brown's Roundabout" stays as a place name only.
- Competitive switch: 13+ build has Game Center challenges and leaderboards on. A 9+ build turns off leaderboards, Game Center challenges and races; in-game daily/weekly items are called "Goals" with no ranking, sharing or friend ghosts, and there are no competition events (SECURITY §4a).
- Weekly board period starts at launch day 00:00 UTC (GDD 7b), not Monday.
- Hidden achievements: the 2 marked H. Double-decker achievement: "Drive 5 km in the double-decker" in any mode.
- Weekly rewards depend only on the player's own result, never on rank.
- MONETIZATION follows the user decisions (13+, no ATT, Shake the Tail) and the starter-pack car is The Zing.
- Economy differences under 5% (X-11) accepted; tuning JSON is the source of truth.

## 2026-12-19 · D-P02 Repo stays public; push after each milestone (user)
The user chose to keep github.com/adarshanil07/ios-game-agents public and to push after each milestone. TfL key lives in the macOS Keychain (service `tfl-app-key`), never in git; agents never print or read it, only the map import script uses it.

## 2026-12-19 · D-P01 User delegates checkpoint approvals overnight (producer)
The user asked the producer to approve all checkpoints using the recommended defaults, log each decision here, and not stop to ask. Scope: GDD, MONETIZATION, GROWTH, ARCHITECTURE, police and car designs, shop list, Charlie Brown's screenshot. Not covered: any App Store / TestFlight upload or submission, purchases, account sign-ups, trade mark filings, changing repo visibility. Every decision below marked "(delegated)" can be reopened by the user.


## 2026-12-19 · D-P07 Disk cleared; producer may clear build caches (user)
The disk filled overnight and stopped all builds. With the user's go-ahead the producer deleted Xcode DerivedData, the repo's and worktrees' `build/` and `.build/` folders, and unavailable simulators (3 GB → 17 GB free). From now on the producer may clear Xcode build caches and finished tasks' build folders without asking. Other apps' caches (Spotify, VS Code, CocoaPods, pip) are left alone.

## 2026-12-19 · D-P08 r1s1 speed cameras: westbound with a mobile camera van (user, option A)
T-021 found that both real fixed cameras on r1s1 (OSM nodes 256248047, 1430128087) enforce eastbound only. The user chose to keep r1 westbound from Charlie Brown's Roundabout. The two real cameras stay in the data on the eastbound carriageway and flash AI traffic only. The slice's player-facing enforcement is a parked, clearly marked mobile speed-camera van at a seeded design position on the r1s1 westbound carriageway (`source: design`, `illustrative: true`); the two real OSM cameras stay on the eastbound carriageway and never enforce the player. The van's spot is drawn from the run seed out of at least 3 design candidate spots chosen from road geometry only (security option 1, no rule change; the first-run tutorial may use a fixed seed). It enforces the posted OSM limit, uses a fictional livery, and no copy claims a real camera. Conditions: docs/reports/T-020-T-021-security-compliance.md §3. GDD §6.1 (r1s1 ≈ 5.3 km) and §9.1 item 5 are updated in T-033.

## 2026-12-19 · D-P09 Repo stays public; commit 76d4eeb history left as is (user)
The user accepted the remaining risk in D-P05: the repo stays public and the pushed commit that holds real shop names is not rewritten.

## 2026-12-19 · D-P10 Time Trial van spot is random per run (producer)
security-compliance rejected a fixed Time Trial van spot (trafficSeed) under SECURITY rule 8. The producer chose per-run van seeds (no rule change): the van has its own generator, so traffic and times stay comparable; the van seed is saved with the run result and ghost. A fixed spot would need the user to approve a rule 8 exception.

## 2026-12-19 · D-P11 Slice goes to internal TestFlight (user)
The user wants the vertical slice on TestFlight once it passes QA. Internal testing only (the user's own team; no App Review). The upload itself still needs the user's explicit "go" at that moment (D-P01 excludes uploads). Prerequisites the user does: App Store Connect app record for bundle ID com.adarshanil.londondrive, agreements accepted, Xcode signed in to the developer team, TestFlight app on the iPhone.

## 2026-12-19 · D-P12 Apple Team ID kept out of the public repo (producer)
The user supplied the Apple Developer Team ID. It is not a secret, but the repo is public, so it lives in git-ignored `secrets/apple-team-id.txt`. The architect wires signing through a git-ignored `Config/Signing.local.xcconfig` (DEVELOPMENT_TEAM) that is optional for simulator builds; release-manager uses it for archives. The App Store Connect app record and internal tester group exist (user, D-P11).

## 2026-12-19 · D-P13 Ownership exceptions recorded (producer)
T-022 edited Packages/GameCore/Tests/CoreTestSupportTests/StraightRoadTests.swift and, in its fix round, Packages/GameCore/Sources/Enforcement/VanPlacement.swift (Time Trial vans only on timeTrialSections). Both were directed by the producer to fix a main-branch break between T-025 and T-035; reviewed and approved.

## 2026-12-19 · D-P14 T-023 ownership exception; determinism scope for the slice (producer)
T-023 changed Packages/GameCore/Tests/GameCoreTests/SimulationTests.swift (one line, r1s1 → t1s1) because Simulation now builds the real CameraEnforcer; no assertion changed. For the slice, replays are deterministic on the same machine; cross-machine determinism (needed before leaderboards) is T-041.

## 2026-12-19 · D-P15 Before App Store submission (tracked, not for internal TestFlight) (producer)
security-compliance (T-039): the Data licences screen must add the ODbL 4.6 line "processed map data available on request: <contact>" before submission; the user chooses the contact address. The store listing must carry the OSM and OGL credits (growth-liveops). The old short OSM line in the route file must be gone (T-020d). UITests/CreditsUITests.swift (written in T-039) is adopted by qa-engineer (T-042).

## 2026-12-19 · D-P16 Internal TestFlight upload approved, with conditions (user)
The user approved uploading the Milestone 1 build of `com.adarshanil.londondrive` to TestFlight, for internal testers only, once the gate, QA (T-032) and the full security audit all pass. Not covered: external testing, App Review, App Store submission, or uploading with any of those checks failing.

## 2026-12-20 · D-P17 OPEN: App Store signing with the API key is NOT approved (producer)
STOP for T-056: do not use `-allowProvisioningUpdates` with the API key, in any step or test, and do not add it to scripts/testflight.sh. This overrides the fix round 2 brief, items 1, 3 and 5. Export cannot sign without it on this Mac, so the question waits for the user. Allowed now: brief items 2 and 4 with their tests, and the docs. Then report back.

## 2026-12-20 · D-P18 Milestones 2 and 3 direction (user: "defaults")
M1 build 509168 is on internal TestFlight (uploaded by the user from Xcode Organizer, option (a) signing; D-P17 closed for that path). The user asked for a huge step up in graphics (closely following the real A406 and other brief routes) and gameplay (car physics, roads, everything). Defaults accepted: art budget £0 (free, licence-cleared assets only; nothing bought); driving style arcade-realistic (Forza Horizon / NFS: real weight and grip, forgiving); producer approves checkpoints with recommended defaults and logs them here (as D-P01); push after each milestone; continue after usage resets; work on the M2 Mac; next TestFlight upload is done by the user. Order: M2 = road geometry + driving feel + gameplay depth, with art research and style guide in parallel; M3 = graphics pass. Reference photos only from openly licensed sources (e.g. Geograph, Mapillary, Wikimedia Commons) and only as reference, never traced or shipped unless the licence allows and it is credited.
