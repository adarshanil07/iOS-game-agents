# Task board
owner: producer. Format: see CLAUDE.md. Newest milestone at the top.

## Milestone 1 — Vertical slice (r1s1 Time Trial)
Full acceptance for each task: docs/reports/T-003-technical-architect.md (same id), plus the extra lines below. Gate SIM per task given in the brief. Max 3 agents at once.

## T-020 Map pipeline: fetch and build r1s1
owner: gameplay-engineer · status: done
paths: tools/MapPipeline/Sources/map-pipeline/**, tools/MapPipeline/Sources/MapPipelineCore/Build/**, tools/MapPipeline/Sources/MapPipelineCore/Fetch/**, tools/MapPipeline/Sources/MapPipelineCore/Audit*, tools/MapPipeline/Tests/MapPipelineCoreTests/**, data/routes/**
depends: T-003
spec: docs/ARCHITECTURE.md §7.2, §8; docs/GDD.md §3.2, §4.2, §6.1
acceptance:
- As in the architect report T-020
- Replace the real chain example (banned entry #6) in MapPipeline tests and code comments with the made-up "A&Z" (security S1)

## T-024 Traffic AI
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**
depends: T-003
spec: docs/GDD.md §4.3, data/tuning/traffic.json
acceptance:
- As in the architect report T-024

## T-028 GameUI app frame, controls and HUD
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/**, Packages/GameUI/Tests/GameUITests/**, App/** (not App/Competitive/**)
depends: T-003
spec: docs/GDD.md §3.3, §3.5, §3b, §4.8, §9.1 items 3, 7, 8, 11
acceptance:
- As in the architect report T-028

## T-021 Map-data verification for r1s1
owner: game-designer · status: done
paths: data/levels/r1_a406_westbound.json, data/tuning/modes.json, data/tuning/hud.json, docs/reports/T-021-game-designer.md
depends: none
acceptance:
- As in the architect report T-021
- hud.json gains the tritanopia warning/ok colour pair (from T-028 review) so GameUI reads it from data

## T-030 Slice art
owner: art-audio · status: done
paths: Packages/WorldAssets/Sources/WorldAssets/Resources/**, docs/CREDITS.md
depends: T-003
acceptance:
- As in the architect report T-030; £0 budget; security-compliance reviews every asset
- docs/CREDITS.md has an OpenStreetMap (ODbL) row (security T-020 must 3)

## T-020c T-020 fix round: camera matching, hardening, r1s1 rebuild (done on the T-020 branch)
owner: gameplay-engineer · status: done
paths: tools/MapPipeline/Sources/map-pipeline/**, tools/MapPipeline/Sources/MapPipelineCore/Build/**, tools/MapPipeline/Sources/MapPipelineCore/Fetch/**, tools/MapPipeline/Sources/MapPipelineCore/Audit*, tools/MapPipeline/Tests/MapPipelineCoreTests/**, data/routes/**
depends: T-020, T-021, T-033
spec: docs/reports/T-020-code-reviewer.md shoulds 1-3; docs/reports/T-020-T-021-security-compliance.md §1 musts 1-2
acceptance:
- Cameras match their own OSM way (incl. opposite carriageway) using osmWay/carriageway/enforcesPlayerRoute from LevelInput; build throws if an enforcesPlayerRoute:false camera would land on a route road; a test proves it
- Van candidate spots from level data are carried into the route file
- `build` audits its own output and deletes it and fails on any banned-name hit; a test proves it
- Fetch never caches an empty or error Overpass answer; a test proves it
- failsClosedWithoutBannedList uses a valid temp repo and asserts the banned-list error
- r1s1.route.json rebuilt from the T-021/T-033 level data (length ≈5273 m, start node 256243573, van placed); audit 0 hits; deterministic

## T-020b Bundle route files; ARCHITECTURE banned example → "A&Z"; HUDSnapshot gains nearest traffic ahead (m) for tutorial step 3 (from T-028)
owner: technical-architect · status: done
paths: LondonDrive.xcodeproj, Config/**, scripts/gate.sh, docs/CREDITS.md (OSM date only), docs/ARCHITECTURE.md, Packages/GameCore/Sources/CoreContracts/**, Packages/*/Package.swift
depends: T-020
acceptance:
- Route files bundled; HUDSnapshot nearest traffic ahead (m)
- The change that first bundles data/routes/*.route.json fills the real OSM extract date in docs/CREDITS.md (security blocks the placeholder)
- ARCHITECTURE.md:178 and Provenance.attributions emit the SECURITY rule 5 OSM string word for word (docs/reports/T-030-security-compliance.md)
- Signing: optional git-ignored Config/Signing.local.xcconfig sets DEVELOPMENT_TEAM from secrets/apple-team-id.txt; simulator gate still passes without it (D-P12)
- scripts/gate.sh runs every package's tests (GameServices tests were skipped in T-029); GameServices depends on WorldAssets (sounds)
- Contracts: van CameraData gains a placement field (verge | sideRoadMouth) (T-020 re-review)
- Contracts: FeelPlaying gains setReduceMotion and setEffectsVolume
- Contracts: run config, run result and ghost carry a vanSeed (UInt64) separate from trafficSeed; camera type mobileVan maps from level type mobileSpeed (T-033 notes)

## T-022 Road network
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/RoadNetwork/**, Packages/GameCore/Tests/RoadNetworkTests/**, Packages/GameCore/Tests/CoreTestSupport/**
depends: T-020
acceptance:
- As in the architect report T-022
- RoadGraph conforms to RoadQuerying with non-optional startPose (construction throws on an empty route); StraightRoad start pose matches its start line

## T-025 Speed cameras: fixed (AI traffic) and mobile van (player)
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/Enforcement/**, Packages/GameCore/Tests/EnforcementTests/**
depends: T-003, T-033
spec: docs/GDD.md §9.1 item 5, DECISIONS D-P08
acceptance:
- As in the architect report T-025
- Fixed cameras only enforce their own carriageway (`carriageway` in level data); r1s1 cam1/cam2 never flash the westbound player; a test proves it
- The mobile van (spot drawn from its own van seed out of the level's candidates; enforcement.json vanSeedSource: Time Trial fresh per run, saved with result and ghost) enforces the player
- Traffic is identical when only the van seed differs; a test proves it with the same rules and values from tuning; a test proves a flash above the limit and none below

## T-033 Camera van design, traffic sizes, r1s1 text fixes (on the T-021 branch; T-021 merges after this)
owner: game-designer · status: done
paths: docs/GDD.md, data/levels/r1_a406_westbound.json, data/levels/routes.json, data/tuning/traffic.json, data/tuning/enforcement.json, data/tuning/hud.json, docs/reports/T-021-game-designer.md, docs/reports/T-033-game-designer.md
depends: T-021
spec: DECISIONS D-P08; T-021 report "next task"
acceptance:
- GDD §9.1 item 5 and a short van section: what the van looks like, how it warns, its limit and tolerance; GDD §6.1 says r1s1 ≈ 5.3 km
- r1s1 level data lists at least 3 van candidate spots on the westbound carriageway (distance along route, side), chosen from road geometry only, method recorded; `type: mobileSpeed`, `source: design`, `illustrative: true`, no osmNode (security report §3 conditions 1-5)
- Fix every shortened "Charlie Brown's Roundabout" (route name, r1s1 section name, keyPoints[1], GDD) as listed in docs/reports/T-020-T-021-security-compliance.md §2
- traffic.json gains sizesMetres for every vehicle type, accelMps2 and laneOwnershipThreshold
- Section names never shorten "Charlie Brown's Roundabout"
- All JSON valid; security-compliance approves the van wording
- T-021 review shoulds 1-4 and the routes.json so_i_r1_02 fix (docs/reports/T-021-code-reviewer.md)

## T-029 Saves and feel
owner: platform-ui-engineer · status: done
paths: Packages/GameServices/Sources/GameServices/**, Packages/GameServices/Tests/GameServicesTests/**
depends: T-003
acceptance:
- As in the architect report T-029, plus ARCHITECTURE §9 binding rules (backup restore re-signs without a tamper message; failed Keychain read never creates a new key or overwrites the save)

## T-023 Driving and contact
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Sources/GameCore/Math/**, Packages/GameCore/Sources/GameCore/Tuning/**, Packages/GameCore/Sources/GameCore/Simulation.swift, Packages/GameCore/Tests/GameCoreTests/Driving*, Packages/GameCore/Sources/Enforcement/** (review shoulds only)
depends: T-022, T-024, T-025
spec: GDD §4.1, §4.2; cars.json, world.json, controls.json reverse
acceptance:
- As in the architect report T-023
- Simulation constructs the real TrafficDirector(tuning:mphToMps:tags:) (T-024 note 1)
- Simulation builds the real CameraEnforcer(tuning:mphToMps:road:run:) (throws), calls updateTraffic(_:) before step, applies ticket penalties once and the first-run no-fine rule; VanRunInfo.vanSeed fed from the T-020b contract vanSeed (T-025 report)
- Test on the real r1s1 route: cam1/cam2 never flash the westbound player
- Road queries: pass the vehicle's real pose.y to cover/locate (never 0); RoutePosition.lateralMetres is from the carriageway centre, not a lane offset (T-022 review)
- T-025 review shoulds (Enforcement paths allowed for these only): skip cameras far from the player each tick; unroll the tuple-array literal in EnforcementGeometry.segment; keep pass state on a locate blip (no second ticket)
- CameraEnforcer: a van pass with speeding but sight blocked on every speeding tick is "unseen" (GDD 4.6.1, D-42): no cameraPassedLegally, no points
- Simulation zeroes the coin fine on the first run and acts on endsRun / breaksChain; traffic invariance across van seeds tested at Simulation level

## T-024b Traffic: opposing carriageway, signals and slice gaps
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**
depends: T-024, T-022
spec: docs/GDD.md §4.3, §9.1 item 4 (full traffic rules on both carriageways)
acceptance:
- Traffic on the opposing carriageway; traffic obeys signals on r1s1; any other §4.3 rule the slice needs, each with a test
- Vehicle sizes read from traffic.json once the designer adds them

## T-027 World rendering and RunSession (perf spike first; Charlie Brown's screenshot)
owner: gameplay-engineer · status: done
depends: T-020, T-023
- Phase 1 (meshes + perf spike + DEBUG preview) merged (gate PASS, 219 tests). Phase 2 after T-023: RunSession, chase camera, effects, car and traffic models from WorldAssets (USDZ, not boxes), textures, tunnel/underpass ground and trench walls
- Producer review of phase-1 screenshot: roads, buildings and roundabout read correctly but the roundabout is a distant flat ring and the flyovers aren't visible. The approval screenshot must frame Charlie Brown's Roundabout and its flyovers close-up, with the debug overlay and the RootView HUD hidden
- Phase 1 review shoulds (do first in phase 2): wrap WorldPreviewView/WorldPreviewModel in #if DEBUG; parapet outer-face hint uses right*sign only (RouteGeometry.swift:245); duplicate building ids don't trap (RouteGeometry.swift:219); preview load uses .task {} not an uncancelled Task; assert worst-case visible triangles at the Charlie Brown's preset; lane-line z-fighting; RealityKit-side build test

## T-026 Scoring, Time Trial and economy
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/GameCore/Scoring/**, Packages/GameCore/Sources/GameCore/Modes/**, Packages/GameCore/Sources/GameCore/Economy/**, Packages/GameCore/Sources/GameCore/Simulation.swift, Packages/GameCore/Tests/GameCoreTests/{Scoring,Modes,Economy}*
depends: T-023, T-025
spec: GDD §4.4, §4.5, §4.8 Time Trial, §5; scoring.json, modes.json, economy.json, enforcement.json ticketEffectByMode
acceptance:
- As in the architect report T-026
- Clean Licence limits derive from the unrounded limit time (242.6 s), not estimatedLimitTimeSeconds 243 (T-037 review)
- Do not re-add Time Trial crash/wreck/reset penalties: T-023 Simulation already records them
- Simulation passes RoadGraph.opposingRoads into TrafficRoadTags(opposing:) so oncoming traffic appears (T-024b); an r1s1 test proves oncoming vehicles exist

## T-031 Slice integration (also: BuildLabel to top-leading and DEBUG-only; world sky/clear colour; pedal accessibility-action test; security checks settings persistence with T-029; HUDFormatting reads the tritanopia pair from hud.json, see T-021 review; build SaveLimits from tuning (GameServices SaveLimits gains a per-section minimum-time map, see docs/reports/T-035-game-designer.md); pass the Keychain service string to KeychainSaveKeyStore; call FeelPlayer.warmUp() at load; credits: decode route attributions per file and show loadFailed on the splash; unit tests for a failing folder and a malformed route file (T-039 reviews); SynthFeelAudio reads feel.json placeholderSynthMix; Time Trial passes a fresh random vanSeed in RunSetup; pass Simulation(firstRun:) for the first-launch run; tutorial step 4 completes after an unseen van pass (needs a contract event from the architect if none fits, D-42); TutorialController wires the camera step to the first player-carriageway camera/van (T-035 review); neutral wording for repaired save fields; T-029 re-review shoulds (loopsNeedRestart only from reset/interruption paths; reset lastHeat in stopAll); settings live in the save, not UserDefaults; see T-029 reports)
owner: platform-ui-engineer · status: done
depends: T-026, T-027, T-028, T-029

## T-032 Slice QA
owner: qa-engineer · status: done (pass for internal TestFlight)
depends: T-031
acceptance:
- As in the architect report T-032
- Tests: speedCeilingMps ≥ top speed × engine factor × boost (cars.json, boost.json); tutorial firstRun.mobileVanCandidateId equals the level's firstRunCandidateId (T-035 review)
- WorldAssets test: every file in Resources has exactly one manifest entry and vice versa (T-030 review)
- CoreTestSupport Fixtures.swift:17 uses Provenance.osmAttribution (T-020b note)
- Tests: RunSetup.vanSeed round trip and replay digest stability; mobileSpeed alias decodes to mobileVan; HUD nearest-traffic-ahead corridor (T-020b review)
- Pause works on 20 of 20 taps, with and without heavy load, on the merged build (T-067)
- The traffic queue where rt14's lane ends can be seen early enough to react at 50 mph (T-063)
- The speed-camera van's stripe is checked close up; the 9+ build and the Release build both run; load time is measured
- The deciding gate runs with nothing else on the Mac, and no test app is killed or restarted

## Milestone 0 — Concept and foundation
Input: docs/BRIEF.md. Concept checkpoint (user approves GDD, MONETIZATION, GROWTH, name) comes before T-003 starts.

## T-001 Game design document
owner: game-designer · status: done
paths: docs/GDD.md, data/tuning/**, data/levels/**, docs/reports/T-001-game-designer.md
spec: docs/BRIEF.md (all sections)
acceptance:
- docs/GDD.md follows docs/templates/GDD.md and every rule is testable
- Covers controls, all 5 modes (Drive Together as design-only), scoring, penalties, progression, cars list, police heat 1-5, camera types, side-road rule
- States the section-vs-scale choice for routes 1 and 2 and the M11 J5 direction assumption (checked against OpenStreetMap junction layout)
- Starting values for every number live in data/tuning/*.json, none in the GDD prose only
- Defines the vertical slice scope exactly (BRIEF §13.5)
- The user approves it

## T-002 Monetization plan
owner: monetization-strategist · status: done
paths: docs/MONETIZATION.md, docs/reports/monetization-research.md
depends: T-001 (reconcile with draft before checkpoint)
spec: docs/BRIEF.md#9-monetisation-monetization-strategist-researches-and-refines
acceptance:
- Research cites 5+ comparable games with sources
- Store item list with prices, ad placements with frequency caps, analytics events
- Works with a 9+ rating and the UK Children's Code: no personalised ads for under-18s, age approach stated, no loot boxes, no spend nudges
- Names the ad network(s) recommended and why (third-party SDK: needs security-compliance sign-off)
- The user approves it

## T-004 Growth plan and name shortlist
owner: growth-liveops · status: done
paths: docs/GROWTH.md, docs/store/**, docs/reports/T-004-growth-liveops.md
depends: T-001 (draft)
spec: docs/BRIEF.md#10-multiplayer-later-plan-now, docs/BRIEF.md#11-name
acceptance:
- Game Center plan: leaderboards per route and mode, achievements, challenges, future multiplayer activities
- 5 name proposals, each with App Store search check and trade mark check (UK IPO, EUIPO, USPTO), none close to "Lose Them"
- The user approves the plan and picks a name

## T-005 Early compliance review of the brief
owner: security-compliance · status: done
paths: docs/SECURITY.md, docs/reports/T-005-security-compliance.md
spec: docs/BRIEF.md §3, §6, §7, §8, §9 (plus §4 for age rating)
acceptance:
- Verdict (ok / ok-with-conditions / block) for: OSM + OGL data use, camera data, fictional cars, fictional police force, real independent shop names, chain lookalikes, ads + children's privacy + ATT, 9+ rating with a police-evasion mode
- Rules art-audio and game-designer must follow before any art is made
- Open risks listed in docs/SECURITY.md

## T-003 Architecture, contracts and starter project
owner: technical-architect · status: done
paths: docs/ARCHITECTURE.md, docs/DECISIONS.md, docs/reports/T-003-technical-architect.md, App/**, Packages/**, UITests/**, Config/**, tools/**, *.xcodeproj, *.xcworkspace, .gate-scheme, .gitignore
depends: T-001, T-005, Concept checkpoint
spec: docs/BRIEF.md#13-first-steps (step 4), docs/GDD.md
acceptance:
- Map pipeline (OpenStreetMap to RealityKit) is data-driven: a new road is data, not code
- Traffic AI, police AI and camera/enforcement system are separate, testable modules
- Deterministic physics/race state suitable for later Game Center multiplayer and ghosts
- Plans Declared Age Range and PermissionKit (parental consent) support, and consent-revocation handling with no own server (docs/SECURITY.md R-05)
- Leaderboards, challenges and races behind one feature switch so a 9+ build is possible later (BRIEF producer decisions)
- Map import strips real shop and brand names (OSM name/brand/operator tags on shops and amenities) before data reaches the app (docs/SECURITY.md rules 10-11b)
- Bundle ID, Game Center and product IDs are neutral and never contain the working title (e.g. com.adarshanil.londondrive); leaderboard IDs use lb.st.* for Shake the Tail
- Ad SDK sits behind a GameServices protocol so it can be swapped or removed; security-compliance re-checks AdMob (R-01) at the pinned version
- Starter app launches an empty RealityView scene on the simulator
- scripts/gate.sh passes
- security-compliance has reviewed the architecture
- The user approves it

## T-006 Compliance follow-up: shop spin-offs and camera data sources
owner: security-compliance · status: done
paths: docs/SECURITY.md, docs/reports/T-006-security-compliance.md
depends: T-005
spec: docs/BRIEF.md "Producer decisions" (shops, age rating, tracking), docs/GDD.md#11-open-questions-for-the-user (Q5)
acceptance:
- SECURITY.md art and content rules updated for the shop spin-off decision, 13+ rating and no-ATT decision
- Verdict on using TfL (or other UK open data) red-light, bus-lane and box-junction camera locations: licence, attribution text
- Verdict on the "Slip Away", "Shake the Tail" and "Out of Sight" mode names

## T-007 GDD revision with the user's decisions
owner: game-designer · status: done
paths: docs/GDD.md, data/tuning/**, data/levels/**, docs/reports/T-007-game-designer.md
depends: T-001, T-004, T-006
spec: docs/BRIEF.md "Producer decisions", docs/SECURITY.md, docs/GROWTH.md
acceptance:
- Every BRIEF producer decision reflected; no remaining 9+, wheel, ATT or real-shop-name rules
- Mode renamed to Shake the Tail; title Slip Away
- Shop list per route as spin-off slots (type, position, building); real names only in docs/reports, never in data/
- Camera plan: OSM speed cameras; other cameras illustrative; TfL layers as optional data source
- Adds routesFinished and metresDrivenByCar stats and data/tuning/events.json per docs/GROWTH.md
- GDD §11 open questions closed or updated; all JSON valid

## T-008 Compliance answers for the growth plan
owner: security-compliance · status: done
paths: docs/SECURITY.md, docs/reports/T-008-security-compliance.md
depends: T-004, T-006
spec: docs/GROWTH.md §6
acceptance:
- Answers to the 5 questions in docs/GROWTH.md §6 (incl. whether daily/weekly goals count as contests for the age rating)
- Notes on the "Slip Away" working title risk and what must happen before public use

## T-009 Align growth plan with GDD and security answers
owner: growth-liveops · status: done
paths: docs/GROWTH.md, docs/store/**, docs/reports/T-009-growth-liveops.md
depends: T-007, T-008
spec: docs/DECISIONS.md D-P03, docs/GDD.md#11, docs/SECURITY.md (rules 20-25, §4a)
acceptance:
- GDD §11 items X-1 to X-8 and X-6 resolved per D-P03; no lb.sa ids, no "Slip Away" mode name, no Charlie Brown / Houdini titles
- Achievement list matches data/tuning/achievements.json ids and triggers

## T-010 Align monetization plan with user decisions
owner: monetization-strategist · status: done
paths: docs/MONETIZATION.md
depends: T-007
spec: docs/DECISIONS.md D-P03, docs/BRIEF.md producer decisions
acceptance:
- GDD §11 X-9 and X-10 resolved: 13+, no ATT, Shake the Tail, starter car The Zing, prices unchanged
- Item and price list matches data/tuning/economy.json names

## T-011 GDD: final competitive-switch rules
owner: game-designer · status: done
paths: docs/GDD.md, data/tuning/modes.json, data/tuning/challenges.json
depends: T-007, T-008
spec: docs/DECISIONS.md D-P03, docs/SECURITY.md §4a
acceptance:
- GDD 5.1 and JSON state 13+ and 9+ behaviour exactly as D-P03; X-8 closed
- GDD §11 table marks each X item as resolved by D-P03

## T-012 Mirror achievement renames and 9+ event fill
owner: game-designer · status: review
paths: data/tuning/achievements.json, data/tuning/events.json, docs/reports/T-012-game-designer.md
depends: T-009, T-011
spec: docs/GROWTH.md (achievement table, live-ops calendar), docs/SECURITY.md rule 23-24, §4a
acceptance:
- ach.first_escape "Clean Getaway", ach.escapes_25 "Vanishing Act", ach.gold_all_r1 "North Circular Gold" (ids unchanged)
- events.json defines what a 9+ build shows in the weeks of the competition events ev_launch and ev_a12_showdown
- Non-compete events use a non-contest appStoreEventType so a 9+ submission is valid
- security-compliance clears the three new names (light check)

## T-013 Move real shop names out of the public repo; fix A12 event card
owner: game-designer · status: done
paths: docs/reports/T-007-game-designer.md, data/tuning/events.json, secrets/**
depends: T-012
spec: docs/SECURITY.md R-19, docs/reports/T-003-security-compliance.md (MUST 2, MUST 6)
acceptance:
- Real shop names and the real-to-spin-off mapping live only in secrets/shop-names.md and secrets/banned-names.txt (one name per line), git-ignored
- docs/reports/T-007-game-designer.md keeps slot ids and shop types only
- ev_a12_showdown cardText is "Time trial on the A12, Redbridge to Mile End."

## T-035 Save limits in tuning; T-033 review shoulds; tutorial van step
owner: game-designer · status: done
paths: data/tuning/economy.json, data/tuning/progression.json, data/tuning/modes.json, data/tuning/enforcement.json, data/tuning/tutorial.json, docs/reports/T-007-game-designer.md, docs/GDD.md
depends: none
spec: docs/reports/T-029-platform-ui-engineer.md "needs from others" 1; T-033 code review shoulds (below)
acceptance:
- Coins cap, XP cap (well above anything earnable; over-cap resets to 0) and minimum physical run time per section in tuning; JSON valid (docs/reports/T-029-security-compliance.md)
- enforcement.json mobileVan.modes includes timeTrial (or documents the timeTrialSections override)
- GDD 4.6.1 covers van4 at a side-road mouth (30° from the service road)
- tutorial.json step 4 triggers on the first camera on the player's carriageway (the van), first run locked to r1s1_van1
- T-007 catalogue so_i_r1_02 is a Turkish-style takeaway

## T-036 Slice sounds (engine, tyres, camera flash, UI)
owner: art-audio · status: todo
paths: Packages/WorldAssets/Sources/WorldAssets/Resources/**, docs/CREDITS.md, Assets/Source/**, docs/reports/T-030-art-audio.md
depends: T-030
acceptance:
- £0, own-made or CC0 sounds for the feel.json slice events, listed in CREDITS; security-compliance approves

## T-038 Clean Licence: van pass with blocked sight
owner: game-designer · status: done
paths: docs/GDD.md, data/tuning/enforcement.json, data/tuning/scoring.json
depends: none
spec: T-025 review follow-up
acceptance:
- GDD states whether a van pass with the player speeding but sight blocked counts as cameraPassedLegally for Clean Licence scoring

## T-020e Gate fails closed on summary parse errors; ARCHITECTURE decisions
owner: technical-architect · status: done
paths: scripts/gate.sh, docs/ARCHITECTURE.md, docs/DECISIONS.md (D-A entries only)
depends: T-020b
spec: T-020b code review shoulds 1-2
acceptance:
- gate.sh fails (not PASS) when the per-bundle summary cannot be parsed or python3 exits non-zero; demonstrated once by a forced parse failure
- Test targets found across multi-line .testTarget( declarations, or the single-line rule written in ARCHITECTURE §14
- D-A entries for the T-020b contract changes in docs/DECISIONS.md

## T-039 In-app credits and data licences
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/**, Packages/GameUI/Tests/GameUITests/**, App/** (not App/Competitive/**)
depends: T-020b
spec: docs/SECURITY.md rule 5; docs/reports/T-020b-security-compliance.md blocker 1; docs/CREDITS.md
acceptance:
- Splash credits shown at least 5 s or until dismissed; Settings > About > Data licences lists Provenance.attributions plus the static rule 5 lines (OSM, Crown copyright/OGL, fonts)
- Camera-position note from GDD (illustrative cameras) in About
- UI test finds the exact Provenance.osmAttribution text; screenshot of the About screen; security-compliance approves

## T-044 Integration contracts: camera-passed event, bestPoints comment, app icon setting
owner: technical-architect · status: done
paths: Packages/GameCore/Sources/CoreContracts/**, Packages/GameCore/Tests/CoreContractsTests/**, Config/App.xcconfig, docs/ARCHITECTURE.md, docs/DECISIONS.md, plus any exhaustive `switch` over GameEvent that must gain the new case to compile
depends: T-026
spec: docs/GDD.md D-42 (tutorial step 4 completes after an unseen van pass), docs/reports/T-026-security-compliance.md
acceptance:
- A GameEvent tells observers the player went past a player-carriageway camera or van whatever the outcome (or an existing signal is documented as enough); it carries no points or feel cue
- SectionBest.bestPoints has the security-compliance "display only" comment word for word
- ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon set; gate passes before and after the icon lands

## T-045 App icon
owner: art-audio · status: done
paths: App/Assets.xcassets/**, Assets/icon/**, docs/CREDITS.md, docs/reports/T-045-art-audio.md, docs/reports/screens/T-045-*
depends: -
spec: docs/GDD.md (look, player car), docs/SECURITY.md (names, marks)
acceptance:
- Original 1024 px opaque icon made from our own drawing code; £0; no real brand, logo, road-sign artwork, transport mark or car badge; no text
- Reads clearly at 60 px; asset catalog compiles with no warnings; security-compliance approves

## T-046 Emit cameraPassed; Time Trial traffic seed in tuning; traffic despawn and T-024c
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/{Enforcement,TrafficAI}/**, Packages/GameCore/Sources/GameCore/Tuning/**, Packages/GameCore/Tests/{EnforcementTests,TrafficAITests,GameCoreTests}/**, docs/reports/T-046-gameplay-engineer.md
depends: T-044, T-047
spec: docs/reports/T-044-technical-architect.md, docs/TASKS.md#T-024c
acceptance:
- GameEvent.cameraPassed emitted exactly as the T-044 report says, with the tests it lists
- Tuning exposes modes.json seeds.trafficSeedBySection; a missing or invalid seed for a Time Trial section fails the load
- All T-024c acceptance bullets

## T-047 Time Trial traffic seed in modes.json; GDD van-pass wording
owner: game-designer · status: done
paths: data/tuning/modes.json, docs/GDD.md, docs/reports/T-047-game-designer.md
depends: T-044
acceptance:
- modes.json gains seeds.trafficSeedBySection with the values from data/levels, same numbers
- GDD 4.6.1 wording matches the T-044 rule for when a van pass ends

## T-048 Route heights are continuous (0.8 m step rt02 -> rt03)
owner: gameplay-engineer · status: done
paths: tools/MapPipeline/**, data/routes/r1s1.route.json, Packages/GameCore/Tests/RoadNetworkTests/**, docs/reports/T-048-gameplay-engineer.md
depends: T-020
spec: docs/reports/T-027-gameplay-engineer.md (follow-ups), docs/ARCHITECTURE.md (map pipeline)
acceptance:
- Linked road ends on every carriageway of r1s1 meet within 0.05 m in height; the pipeline guarantees it and a test on the shipped file proves it
- Plan positions, ids, lengths in plan, cameras, vans, signals and attribution unchanged; name audit still passes; gradients stay drivable (12% or less)

## T-051 Side-road bridges must clear the carriageway
owner: gameplay-engineer · status: done
paths: tools/MapPipeline/**, data/routes/r1s1.route.json, Packages/GameCore/Tests/RoadNetworkTests/**, docs/reports/T-051-gameplay-engineer.md
depends: T-048
acceptance:
- No road surface crosses the player's or the opposing carriageway with a height gap between 0.3 m and 5 m; a test on the shipped route proves it (found: sd23124794_450555149_b 1.30 m and sd556736878_34966128_f 1.51 m over rt14; 2.06 m and 0.65 m over op130751517)
- The player's route, medal distances, cameras, vans and signals are unchanged; cut side roads end in a closure the player can see

## T-052 DEBUG autopilot reaches the finish
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Run/RunSession.swift, Packages/GameWorld/Tests/GameWorldTests/**, docs/reports/T-052-gameplay-engineer.md
depends: T-027
acceptance:
- With the DEBUG autopilot a full r1s1 run through RunSession ends .finished within the time cap; a headless test proves it
- It stays on the route (no closed slip roads) and yields to traffic and red lights; nothing of it is in a Release build

## T-057 Lane drops taper instead of ending in a wall: contract
owner: technical-architect · status: done
paths: Packages/GameCore/Sources/CoreContracts/**, Packages/GameCore/Tests/CoreContractsTests/**, docs/ARCHITECTURE.md, docs/DECISIONS.md, docs/reports/T-057-technical-architect.md
depends: T-052
spec: docs/reports/T-052-gameplay-engineer.md (lane scan). r1s1 drops: 1750 m rt08->rt09 5->3 lanes, 3807 m rt14->rt15 3->2 lanes
acceptance:
- One shared, pure rule gives the drivable left and right edge of a road at any distance, including a taper after a lane drop; physics and rendering both use it
- Old route files, saves and pinned digests still decode; roads without a drop are unchanged

## T-058a Lane drops taper: driving and route data
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/{RoadNetwork,GameCore/Driving}/**, Packages/GameCore/Tests/{RoadNetworkTests,GameCoreTests}/**, tools/MapPipeline/**, data/routes/r1s1.route.json, data/tuning/world.json (only the key laneDropTaperMetres = 80), docs/reports/T-058a-gameplay-engineer.md
depends: T-057
spec: docs/reports/T-057-technical-architect.md, call sites 1 to 3
acceptance:
- Holding any lane straight on through both r1s1 lane drops at 22 and 30 m/s gives only scrapes, never a crash or wreck, and the car keeps moving; merging within the taper gives no contact
- The lane scan covers the full length of every road except the end of the last one (rt20); there, a car in every lane finishes the run before it reaches the end of the road
- Only rt09 and rt15 change in the route file

## T-058b Lane drops taper: rendering
owner: gameplay-engineer (second copy) · status: done
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/GameWorldTests/**, docs/reports/T-058b-gameplay-engineer.md, docs/reports/screens/T-058-*
depends: T-057, T-043; screenshots need T-058a's route file
spec: docs/reports/T-057-technical-architect.md, call site 4
acceptance:
- The visible tarmac and kerbs match drivableEdges within 0.1 m; roads without a taper give the same mesh as before
- Screenshots from the driver's seat at both drops; traffic there does not visibly jump sideways (report it if it does)
- printsBuildMetrics is removed or made a real test

## T-059 Gate times the benchmarks without other tests competing
owner: technical-architect · status: done
paths: scripts/gate.sh, docs/ARCHITECTURE.md, docs/DECISIONS.md, docs/reports/T-059-technical-architect.md
depends: none
spec: measured 2026-12-19 on merge/m1-b: dual-road benchmark alone passes 3/3; whole TrafficAI bundle in parallel 0.39 to 0.60 ms; whole bundle serial 0.147 ms. Limit 0.5 ms
acceptance:
- Timing tests run with no other test in the same process competing for the CPU; every test still runs and any failure still fails the gate
- No timing bound, assertion or test is loosened, skipped or retried until green; a benchmark that is too slow still fails the gate (shown by a temporary change)
- The gate fails if the benchmark step matches zero tests; the gate is at most about 30 s slower

## T-055 Security audit before internal TestFlight
owner: security-compliance · status: done (internal TestFlight approved on 7450c91; repeat after any change outside docs/)
paths: docs/reports/T-055-security-compliance.md
depends: T-031 (final delta check after it merges)
acceptance:
- Full audit of the code, data, assets and privacy manifest for an internal TestFlight build; musts block the upload (D-P16)
- Final pass on the exact commit and the built .app, including the name audit

## T-056 Internal TestFlight build and upload
owner: release-manager · status: review (script done; signing waits for the user, upload not run)
paths: scripts/testflight.sh, docs/release/**, docs/reports/T-056-release-manager.md
depends: T-031, T-032, T-043, T-052, T-055
acceptance:
- One script archives Release, signs with the API key in secrets/, checks the archive and only uploads when told to explicitly
- Upload happens only after the producer confirms the gate, QA and the security audit passed on that commit (D-P16); internal testers only

## T-049 Vehicle lamps sit proud of the body (flicker)
owner: art-audio · status: done
paths: Assets/Source/gen_assets.py, Packages/WorldAssets/Sources/**/*.usdz, docs/reports/T-049-art-audio.md
depends: T-030
acceptance:
- Head and tail lamps no longer share a plane with the body on any vehicle; nothing else in the models changes

## T-043 Junction surfaces: continuous roundabout and no kerbs across junctions
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/GameWorldTests/RouteGeometryTests.swift, docs/reports/T-043-gameplay-engineer.md, docs/reports/screens/T-043-*
depends: T-027
spec: docs/GDD.md §9.1 (Charlie Brown's Roundabout), docs/reports/T-027-code-reviewer.md
acceptance:
- Roads that meet at a junction share a continuous surface: no gaps, squared-off ends or overlapping edges visible at Charlie Brown's
- No kerb or lane line crosses the drivable surface inside a junction; a test on the real r1s1 route proves it
- Rendering only: route data, driving and contact behaviour unchanged; triangle and draw budgets still met
- New close-up Charlie Brown's screenshot, compared with T-027-charlie-browns.png

## T-050 Camera pass and traffic review follow-ups (T-046 review)
owner: gameplay-engineer · status: todo
paths: Packages/GameCore/Sources/Enforcement/**, Packages/GameCore/Tests/{EnforcementTests,TrafficAITests,GameCoreTests}/**
depends: T-046
acceptance:
- A legal van pass after a detour off the carriageway still sends cameraPassedLegally (markPassed keyed on lastRouteDistance, CameraEnforcer.swift:129)
- A fixed-camera crossing on a tick with no located road still reports the pass and its ticket (CameraEnforcer.swift:100)
- Stagger test checks the director, not its own arithmetic (TrafficFollowUpTests)
- Test: modes.json trafficSeedBySection equals trafficSeed in data/levels

## T-053 Junction gap filling (T-043 follow-up, not in the slice)
owner: gameplay-engineer · status: todo
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/GameWorldTests/**
depends: T-043
acceptance:
- No green notches or square road ends where roads meet at an angle; kerbs end neatly at gore points; lane lines continue through merges (seen in T-043 screenshots)
- Re-scoped out of T-043 by the producer: the player passes Charlie Brown's on the flyover, and kerbs no longer cross any road

## T-022b Road network review follow-ups
owner: gameplay-engineer · status: todo
paths: Packages/GameCore/Sources/RoadNetwork/**, Packages/GameCore/Tests/RoadNetworkTests/**
depends: T-022
spec: T-022 code review shoulds 1-4 (in the producer's summary below)
acceptance:
- onRouteCarriageway gated on surface offset; test with a point 20 m off the road
- Stop lines: no silent drop of a second signal on one road; nearest line ahead of the car is returned; test on r1s1
- SpatialGrid guards non-finite positions (returns nil, never traps)
- Tests: remove the tautology and vacuous expect; stacked-road locate test proving y disambiguation; routePosition(start).routeYaw == startPose.yaw; locate perf bound ≈20 µs
- findOpposing constants move to data (designer adds them) or are documented

## T-040 Coasting deceleration in cars.json; traffic medianAllowanceMetres
owner: game-designer · status: todo
paths: data/tuning/cars.json, data/tuning/traffic.json, docs/GDD.md
depends: T-023
spec: docs/reports/T-023-gameplay-engineer.md note 2
acceptance:
- traffic.json gains medianAllowanceMetres (12 m now in code; where oncoming traffic appears) (T-024b review)
- cars.json gains coastDecelMps2 (engine braking when no pedal) per car, with the reason in GDD §4.1; JSON valid

## T-023b Driving review follow-ups (per-tick cost, tests)
owner: gameplay-engineer · status: todo
paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Sources/GameCore/Simulation.swift, Packages/GameCore/Tests/GameCoreTests/Driving*, Packages/GameCore/Sources/Enforcement/CameraEnforcer.swift
depends: T-023
spec: T-023 code review shoulds 2-5 (producer summary below)
acceptance:
- No per-tick allocation for the vehicle list (kept merged buffer, no re-sort each tick); vehicles farther than ≈10 m skipped before building footprint boxes; a benchmark test
- verticalFovDegreesAtTopSpeed vs half-angle: fixed or commented as intended
- Off-road re-entry within the active radius: comment + test for the kept pass state
- surfaceHeight test: the car stays on its own deck on a flyover/underpass of r1s1

## T-041 Cross-machine determinism: DMath in CoreContracts; traffic tags behind the contract
owner: technical-architect · status: todo
paths: Packages/GameCore/Sources/CoreContracts/**, docs/ARCHITECTURE.md
depends: T-023
spec: T-023 code review shoulds 1 and 6
acceptance:
- DMath (sin/cos/atan2) lives in CoreContracts; ARCHITECTURE states the rule "no Foundation trig on simulation paths"; follow-up task lists the call sites to switch (EnforcementGeometry, TrafficDirector+Spawning, RoadGraphBuilder)
- Traffic tags reachable through RoadQuerying (no `as? RoadGraph` cast in Simulation)
- Replay digest test documented as same-machine until the switch lands

## T-042 Credits UI test race (gate flake)
owner: qa-engineer · status: done
paths: UITests/CreditsUITests.swift
depends: T-039
spec: T-039 code review should 1
acceptance:
- testSplashShowsOSMAttributionAndDismisses no longer races the 5 s auto-dismiss (tolerant tap like test 2, then assert the root title, or a launch argument that disables auto-close in UI tests); exact OSM text still asserted; passes 5 runs in a row

## T-024c Traffic review follow-ups (signals, per-tick cost)
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**
depends: T-024b
spec: T-024b code review shoulds 1-3, 5 and benchmark note
acceptance:
- Amber stop decel capped at comfortableBrake (GDD "comfortable"); end-to-end amber test: room → stops at the line, too close → goes through
- Signal lookup skips far signals / caches the index (no cars × signals string compare per tick)
- Opposing full scans staggered by slot; lane-width sums cached
- Benchmark second case on DualRoad (oncoming + a signal) at 40 cars within the existing 0.5 ms bound (do not loosen)
- Opposing anchor can't jump to a crossing road: test on the real r1s1 graph (with T-026's integration test)
- Side-road cars despawn by distance even when the player cannot be located on a road (drop `!frames.isEmpty`, TrafficDirector+Spawning.swift:53), with a test (T-026 wiring review)

## T-020d Map pipeline finish-targeting edge cases (before route 2 import)
owner: gameplay-engineer · status: todo
paths: tools/MapPipeline/Sources/MapPipelineCore/Build/**, tools/MapPipeline/Tests/MapPipelineCoreTests/**
depends: T-020
spec: docs/reports/T-020-code-reviewer.md "Verify fix round 2"
acceptance:
- Shoulds 1-2 and the follow-ups fixed, each with a test; r1s1 output unchanged (byte-identical)
- Underpass cover zones: rt17 is missing while rt16 and rt18 are covered; check and fix (T-022 note)
- Pipeline sets CameraData.placement and uses CameraType(levelType:)
- Pipeline writes Provenance.osmAttribution (SECURITY rule 5 string) instead of the short credit (LevelInput.swift:158), then rebuild; a test that every bundled route file's attributions contain Provenance.osmAttribution; r1s1 length test points at 5289.78 m
- Two r1s1 through-streets are side roads from both ends so the 200 m block never applies (sd184799116_209249_b + sd22560443_450555145_f; sd38197307_450555153_b + sd456803103_12091914708_f): fix classification (T-023 report)
- Rebuild r1s1 after the designer moves r1s1_van4 atM to ≈4979 (side-road mouth, T-037 report); check vans still sit correctly
- Security sign-off should: a fixed camera with no enforcesPlayerRoute flag fails the build (no `?? true`); camera carriageway checked against route direction

## T-037 r1s1 level metres match the route file (WGS84)
owner: game-designer · status: done
paths: data/levels/r1_a406_westbound.json, data/tuning/modes.json, docs/GDD.md, docs/reports/T-037-game-designer.md
depends: T-020
spec: docs/reports/T-020c-gameplay-engineer.md (road starts; level used haversine, pipeline WGS84, ≈+0.34%)
acceptance:
- r1s1 lengthMetres, lanesByStretch, speedLimitChanges atM, abeamRouteM and van detection zones match the route file's road starts (≈5290 m)
- Van atM values stay unchanged (they are placed from the start line; no route rebuild needed)
- Medal times and minPhysicalSeconds re-derived if their formula uses length; JSON valid

## T-034 Remove real shop/brand names from older docs (public repo)
owner: security-compliance · status: done
paths: docs/ARCHITECTURE.md, docs/reports/T-003-technical-architect.md, docs/reports/T-005-security-compliance.md, docs/reports/T-012-game-designer.md, docs/SECURITY.md
depends: none (producer authorises security-compliance to edit these docs for this purpose only)
spec: docs/reports/T-020-T-021-security-compliance.md §1 should
acceptance:
- Real names replaced with spin-off ids or generic words; audit over docs/ (excluding screenshots) gives 0 hits
- SECURITY.md gains: leaderboards never submit values read from the save

## T-060 Lane taper follow-ups
owner: gameplay-engineer · status: todo (not blocking the internal TestFlight build)
paths: Packages/GameCore/Sources/{RoadNetwork,GameCore/Driving}/**, Packages/GameCore/Tests/**, tools/MapPipeline/**
depends: T-058a
spec: T-058a and T-057 code reviews, 2026-12-20
acceptance:
- taperNormal picks by distance, then segment index, then the taper rule, so the result never depends on visit order; a test covers a tie at a bend
- Finish-line waiver tests: freeRoam still hits the end wall, a long car (Decker), a reversing and a spinning car, and the last road piece is never shortened
- A barrier hit scans for a taper once per tick; tests cover rt15's normal, and no normal near the ends of rt08 and rt14
- The pipeline fails on an edge crossing a taper, counts prop radius, and throws when a lane drop's road ends do not meet; the decoder's taper length check allows 1e-6 m of rounding

## T-061 Version stamp on run logs and ghosts
owner: technical-architect · status: todo (must land before ghosts or leaderboards ship)
paths: Packages/GameCore/Sources/CoreContracts/**, docs/DECISIONS.md
depends: none
spec: T-058a code review: road or rules changes make an old run log replay differently
acceptance:
- Run logs and ghosts carry a rules and route-data version; a mismatch is refused with a clear reason

## T-062 Gate timing scan follow-ups
owner: technical-architect · status: todo (not blocking)
paths: scripts/gate.sh, docs/ARCHITECTURE.md
depends: T-059
spec: T-059 code review, 2026-12-20
acceptance:
- The clock scan also covers test-support sources; the gate fails if any scheme has parallelizable = "YES"

## T-063 Traffic keeps its line across road joints
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/{TrafficAITests,GameCoreTests}/**, tools/MapPipeline/**, data/routes/r1s1.route.json (lane links only), docs/reports/T-063-gameplay-engineer.md
depends: T-058a
spec: docs/reports/T-058b-gameplay-engineer.md (lane links): vehicles step 3.65 m (rt08->rt09) or 1.8 m (rt14->rt15) sideways in one tick
acceptance:
- No vehicle on r1s1 moves sideways faster than in a normal lane change at any route joint, drops and widenings included; a test scans a whole run
- A car in a lane that ends moves over only when there is room for it, and never into the player; no vehicle vanishes in view
- Traffic step time stays under its 0.5 ms bound

## T-064 Start line: road and scenery behind the car
owner: gameplay-engineer · status: todo (cosmetic, not blocking)
paths: tools/MapPipeline/**, data/routes/r1s1.route.json, Packages/GameWorld/Sources/GameWorld/Geometry/**
depends: T-058b
spec: docs/reports/screens/T-031-tutorial.png: the road begins under the car, with grass and an empty blue area beside it
acceptance:
- At the start the tarmac runs at least 30 m behind the car and no empty area is visible from the driving camera; the start position and distances do not change

## T-065 Save safety before anyone outside the team plays
owner: platform-ui-engineer · status: todo (blocks external TestFlight, not internal)
paths: Packages/GameServices/Sources/**, Packages/GameUI/Sources/**, matching Tests/**
depends: T-031
spec: docs/reports/T-055-security-compliance.md B6, C1, C2, C3, C5
acceptance:
- A temporary read error never leads to a good save being overwritten; a test proves it
- The save is flushed when the app goes to the background; ghost file names are checked before loading
- The app type name behind audit entry 10 is renamed and the exception removed from scripts/testflight.sh

## T-066 Bundle and scene settings before external testing
owner: technical-architect · status: todo (blocks external TestFlight, not internal)
paths: Config/**, *.xcodeproj, data bundling
depends: none
spec: docs/reports/T-055-security-compliance.md B1, B5
acceptance:
- One window only on iPad, so two save owners cannot share a file
- Shipped tuning files carry no internal notes or unused files

## T-067 HUD redraws only on change; pause, results and save message fixes
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/**, UITests/**, docs/reports/T-067-platform-ui-engineer.md
depends: T-031
spec: T-031 code review, 2026-12-20
acceptance:
- HUDView and ControlsView bodies are not re-run when nothing they show has changed; a test or measurement gives the rate before and after
- Pause works on every one of 20 taps in a UI test, with and without heavy CPU load; UI tests wait until Pause can be tapped
- A run whose loading ends while the app is not active starts paused
- "Not counted" shows only for a rejected run; the save failure message is true

## T-068 Audio session starts without blocking the main thread
owner: platform-ui-engineer · status: done
paths: Packages/GameServices/Sources/GameServices/Feel/**, Packages/GameServices/Tests/GameServicesTests/**, docs/reports/T-068-platform-ui-engineer.md
depends: T-031
spec: gate on merge/m1-d, 2026-12-20: runtime warning "This method can lead to UI unresponsiveness if called on the main thread" in all 4 UI tests (FeelOutputs.swift:169 and 214)
acceptance:
- No UI test shows the warning; sound still starts, and resumes after an interruption
- Pause, quit and leaving the app while audio is still starting never leave sound playing

## T-069 Traffic joint follow-ups
owner: gameplay-engineer · status: todo (not blocking internal TestFlight)
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/**
depends: T-063
spec: T-063 code review, 2026-12-20
acceptance:
- Two next roads at the same point are chosen by smaller turn, and a bend of up to about 60 degrees still carries on
- A car held at a lane end always gets going again without leaving view; a test proves there is no deadlock
- Tests cover wrong headings, no candidates, the turn limit and dead-end removal
Known issue until then: a short queue can form where a lane ends (rt14)

## T-070 Balance pass on the Milestone 1 slice
owner: playtester-balancer · status: done
paths: docs/reports/T-070-playtester-balancer.md
depends: T-063
acceptance:
- Simulated drivers of several skill levels over r1s1, many seeds: finish rate, times against the medal times, crashes, tickets, Coins per run
- Any soft-lock, unfair crash or impossible medal is reported with its seed and place; tuning changes are proposed, not made

## T-071 Medal times a player can reach on r1s1
owner: game-designer · status: done
paths: data/tuning/modes.json, data/tuning/economy.json, docs/GDD.md, docs/reports/T-071-game-designer.md
depends: T-070
spec: docs/reports/T-070-playtester-balancer.md F1 (0 of 344 runs earned a medal)
acceptance:
- On r1s1 a careful clean run earns bronze, a quick clean run silver, and gold needs a very good run; breaking the limit is never the only way to a medal
- The formula no longer assumes average speeds above the road's limit; the GDD says the same as the data

## T-072 Traffic merges fairly where a lane ends
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/{TrafficAITests,GameCoreTests}/**, docs/reports/T-072-gameplay-engineer.md
depends: T-063, T-070
spec: docs/reports/T-070-playtester-balancer.md F2 and docs/reports/sim/T-070-r1s1-lanedrop-trace.txt
acceptance:
- A merging car never moves into the side of the player or cuts in with less room than it would give other traffic, also across a road joint; it waits or slows instead
- Traffic brakes for a slow or stopped player ahead, also across a road joint, and does not hit a player who was already there
- A careful driver on seed 1406001 gets no traffic-caused crash at 3.8 km for any of 10 van seeds; over 8 traffic seeds, stalls there of over 4 s fall well below the 55% measured
- Traffic step time stays under its 0.5 ms bound; no pinned digest changes without an explanation

## T-073 Balance re-check after fair merging and new medals
owner: playtester-balancer · status: done
paths: docs/reports/T-073-playtester-balancer.md, docs/reports/sim/T-073-*
depends: T-071, T-072
acceptance:
- The T-070 sweep repeated on the combined build: medals per driver type, traffic-caused crashes, stalls, places with new trouble
- Says whether a driver who keeps to the limits can win gold on seed 1406001

## T-074 Show what happened: finish, near-miss, penalty and medal moments
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/**, Packages/GameUI/Tests/**, docs/reports/T-074-platform-ui-engineer.md, docs/reports/screens/T-074-*
depends: T-032 part A (QA-A2, QA-A3, QA-A4)
spec: docs/GDD.md section 8 (near miss, crash, wreck, camera flash, finish, medal, new personal best) and 9.1 item 9
acceptance:
- Near miss shows its points; a crash, wreck and ticket each show the time (and Coins) lost, from the event or tuning values, never hard-coded
- The finish shows a chequered banner with the time before the results card; a medal and a new best get a short entrance
- Each has its Reduce Motion version and is announced or labelled for VoiceOver; nothing covers the pedals, pause or the road centre
- The tutorial tells a driver to slow down only when over the limit; "Driven" reads as a time
- The HUD still does not redraw when nothing changed (T-067 tests stay green)

## T-075 World side of the feel table
owner: gameplay-engineer · status: todo (not blocking the first internal build)
paths: Packages/GameWorld/Sources/**, Packages/GameWorld/Tests/**
depends: T-074
spec: docs/GDD.md section 8; FeelPlayer.onVisualEffect has no listener in the app
acceptance:
- Camera shake, FOV kicks, finish slow-mo, crash puffs and sparks, with Reduce Motion versions; numbers from feel.json
- Run time and the simulation are not changed by slow-mo

## T-076 Kerb and road edge gap where a lane is added
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/**
spec: docs/reports/T-032-qa-engineer.md QA-A1
acceptance:
- The road edge and kerb are continuous at every lane add on r1s1; screenshots before and after

## T-077 Holes in the ground and walls at the underpass
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/**, docs/reports/T-077-gameplay-engineer.md, docs/reports/screens/T-077-*
depends: T-043, T-058
spec: docs/reports/screens/T-077-before-*.png (found by the producer, run clock 3:37, 3:42 and 3:52)
acceptance:
- No sky shows through the ground, verge, road joint or retaining wall anywhere on r1s1, seen from the chase camera in any lane
- A test finds such holes by itself over the whole route (fails on the old code), so they cannot come back
- Load time, draw calls and triangle counts stay within the existing limits; T-076 (kerb edge where a lane is added) fixed in the same pass

## T-078 Ground mesh follow-ups
owner: gameplay-engineer · status: todo (cosmetic, not blocking)
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/**
depends: T-077
spec: docs/reports/T-077-gameplay-engineer.md follow-ups; docs/reports/screens/T-077-after2-clock-3-53.0.png (small speck of sky where the wall ends on the central strip)
acceptance:
- The speck at 3:53 is closed; edges of neighbouring ground tiles share vertices (test); side and junction roads are covered by the gap test
- trenchWallEndsMeet counts only the joints it really compares (T-077 round 2 review)

## T-079 Large-text and iPad layout polish
owner: platform-ui-engineer · status: todo (minor, not blocking)
paths: Packages/GameUI/Sources/**, Packages/GameUI/Tests/**
spec: docs/reports/T-032-qa-engineer.md MIN-C1 to MIN-C4
acceptance:
- Results card labels are not cut off at accessibility-large; messages and the penalty badge do not touch; every Settings row can be reached
- On iPad the menu and pause card use the space; the results card is centred

## T-080 Memory is not returned after a run
owner: performance-engineer · status: todo (major; before external testers, not blocking internal)
paths: Packages/GameWorld/Sources/**, Packages/GameUI/Sources/**, Packages/*/Tests/**, docs/reports/T-080-performance-engineer.md
spec: docs/reports/T-032-qa-engineer.md BUG-C-MEM (81, 97, 113, 128, 144 MB in the menu after 5 runs, Debug, simulator; leaks finds 29 KB)
acceptance:
- What is kept is named and proven; the menu footprint after 10 runs stays within 10 MB of the footprint after the first
- A test proves that a finished or abandoned run's session and scene are released

## T-081 iPad settings that App Store Connect accepts
owner: technical-architect · status: done
paths: Config/**, App/*.plist, LondonDrive.xcodeproj/**, docs/ARCHITECTURE.md, docs/DECISIONS.md, docs/reports/T-081-technical-architect.md, docs/reports/screens/T-081-*
depends: T-055 part 3 (ITMS-90474 risk); takes the one-window point over from T-066
spec: docs/reports/T-055-security-compliance.md Part 3 and B1; Apple TN3192 (UIRequiresFullScreen is deprecated from iPadOS 26)
acceptance:
- The built Info.plist lists all four orientations for iPad and landscape only for iPhone; no UIRequiresFullScreen
- UIApplicationSupportsMultipleScenes is false
- On an iPad simulator the app runs in portrait and landscape, and after turning during a run; the iPhone stays landscape
- No other Info.plist key changes

## T-082 Comfort in portrait on iPad
owner: gameplay-engineer · status: todo (minor, not blocking)
paths: Packages/GameWorld/Sources/**, Packages/GameUI/Sources/**, their Tests
depends: T-081
spec: docs/reports/T-081-technical-architect.md and its code review
acceptance:
- The road ahead is as wide in portrait as it needs to be to see both neighbouring lanes; steering feels the same in both orientations

# Milestone 2: roads and driving (D-P18). Plan: docs/reports/T-092-technical-architect.md §5, docs/reports/T-090-game-designer.md

## T-093 Contracts M2a + M2b (C1-C7, C9; DMath move; route formatVersion 2)
owner: technical-architect · status: done
paths: Packages/GameCore/Sources/CoreContracts/**, the call-site files listed in T-092 C1, docs/ARCHITECTURE.md, docs/DECISIONS.md (D-A entries only)
depends: T-092
spec: docs/reports/T-092-technical-architect.md §4 (C1-C7, C9); absorbs T-041 and T-096
acceptance:
- C1-C7 and C9 exist as additive contract changes; DMath lives in CoreContracts and all listed call sites use it
- Route loader accepts formatVersion 1 and 2; a test decodes a v2 sample and the existing r1s1 v1 file
- ARCHITECTURE §5.3, §7, §8 updated; gate passes with no test weakened

## T-106 Material library: PBR textures, shared materials, facade atlas
owner: art-audio · status: done
paths: Packages/WorldAssets/Sources/WorldAssets/Resources/**, Assets/Source/**, docs/CREDITS.md, docs/reports/T-106-art-audio.md
depends: T-091
spec: docs/ART_STYLE.md; docs/reports/T-092-technical-architect.md §3
acceptance:
- CC0 (or credited CC-BY) PBR sets for asphalt, worn asphalt, concrete, kerb, verge/grass, steel barrier, brick and render facades, glass; 1k max, ASTC-ready; every file in CREDITS with URL and licence
- Total added size under 60 MB; manifest lists each material and its intended use
- Name audit clean; security-compliance approves licences

## T-112 Name audit scans image metadata only (blocks next TestFlight verify)
owner: release-manager · status: done
paths: the Audit.swift used by scripts/testflight.sh and its tests, scripts/testflight.sh (allowlist clause only)
depends: T-106
spec: docs/reports/T-106-security-compliance.md F1
acceptance:
- Audit reads only image metadata (JPEG APPn/COM, PNG tEXt/iTXt/zTXt, KTX key/value), not compressed pixels; a test proves a banned word in a JPEG COM segment is caught and random pixel bytes are not
- The .png allowlist clause in testflight.sh is removed; *.jpg is never allowlisted by entry number
- code-reviewer and security-compliance approve

## T-095 Vehicle dynamics: arcade-realistic single-track model (absorbs the T-094 spike)
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Sources/GameCore/Tuning/CoreTuning.swift, Packages/GameCore/Tests/GameCoreTests/Driving*, docs/reports/T-095-*.md
depends: T-093
spec: docs/GDD.md §12 (M2 driving), docs/reports/T-090-game-designer.md §1-2, docs/reports/T-092-technical-architect.md §1
acceptance:
- Single-track model with tyre slip curves, weight transfer, gears, handbrake, ABS/TC/stability assists from tuning; 4 substeps per 60 Hz tick; deterministic (DMath only; lint passes)
- Each starter car meets the GDD targets (0-60, top speed, 70-0 braking, lateral g, drift entry) in headless tests, within ±10%
- Collisions are impulse-based (scrape vs crash), kerbs and verges change grip, barriers stop the car without tunnelling at 70 mph
- The r1s1 bot still completes the route; SimulationVersion bumped to 2 (architect signs off); M1 replays are handled per C9
- A debug overlay (DEBUG only) shows slip angles, assists firing and speed

## T-097 Map pipeline v2: whole junctions, scenery roads, edges, structures
owner: gameplay-engineer · status: done
paths: tools/MapPipeline/** (not sanitiser files), data/routes/**, docs/reports/T-097-*.md
depends: T-093
spec: docs/reports/T-092-technical-architect.md §2; docs/GDD.md §12 roads; RouteDataV2 contracts
acceptance:
- r1s1 rebuilt as formatVersion 2: the whole Charlie Brown's roundabout ring and its slip roads, paired carriageways, scenery roads that don't end in slabs, junction polygons, edge bands (shoulder, kerb, verge, barrier, central reservation), structures (flyover, underpass) and terrain
- Checks against OSM for each feature in GDD §12 roads; name audit fails closed as before; attribution present
- A route render check: the pipeline writes a top-down PNG of r1s1 to docs/reports/screens/T-097-r1s1-topdown.png

## T-100 Road mesher v2 (junction surfaces, edge bands, structures, terrain) within the draw budget
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Tests/GameWorldTests/{RouteGeometry,JunctionSurface}*, docs/reports/T-100-*.md, docs/reports/screens/T-100-*
depends: T-097 (branch t100-mesher starts from it)
spec: docs/reports/T-092-technical-architect.md §2-3; GDD §12 roads; docs/ART_STYLE.md; Resources/Materials manifest (T-106)
acceptance:
- Meshes r1s1 v2: junction polygons, cross-section sweep (shoulder, kerb, verge, barrier, reservation), flyover decks and piers, underpass walls, terrain; closes T-076/T-078 gaps
- Worst-case draw estimate at every RunSession preset ≤ 150 (merge materials per tile; no test loosened); triangles within budget
- Uses T-106 PBR materials where a loader exists, else flat colours matching ART_STYLE
- Close-up screenshot of Charlie Brown's with UI hidden, looked at and described in the report

## T-099 Handling tuning keys for constants in the new driving model
owner: game-designer · status: done
paths: data/tuning/cars.json, data/tuning/controls.json, docs/reports/T-099-game-designer.md
depends: T-095 review
acceptance:
- Keys exist for every constant listed in the T-095 review item 7 plus gearbox, drift, steerBoostAtSpeed, trafficMassKg, with values equal to today's code defaults unless the GDD says otherwise
- Dead keys crashSpeedRetainedFraction and crashSpinSeconds removed or marked; drift-entry target window decided (sign off or change)

## T-098 RoadNetwork v2: edges, junction surfaces, surface/barrier queries; lane offsets at corners
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/RoadNetwork/**, Packages/GameCore/Tests/RoadNetworkTests/**, Packages/GameCore/Sources/TrafficAI/TrafficDirector+LaneChange.swift, Packages/GameCore/Tests/TrafficAITests/**, docs/reports/T-098-*.md
depends: T-095, T-097, T-100
spec: docs/reports/T-092-technical-architect.md §2, §5 (T-098); CoreContracts RouteDataV2, Subsystems surface(at:)/barrier(near:)
acceptance:
- RoadNetwork reads v2 edges and junction polygons; implements surface(at:) and barrier(near:) (incl. BarrierKind.island); graph routes through junction polygons
- Offset lane lines are mitred/arc-filled at corners: a test asserts the max step between consecutive samples of every offset lane on r1s1 stays under a bound (the rt06 d=256.6 11.8° kink no longer jumps 0.7 m); TrafficAI's limitedSideways cap never fires on r1s1 in a 5-minute sim (count it)
- limitedSideways threshold comment/constant agree (100 m vs "over a metre"), with a 2-5 m move test (T-095 review shoulds)
- DrivingKerbTests through-street count: already done under D-P19 (5)

## T-113 Splash credits "Continue" sometimes not hittable in UI tests (recurring gate flake)
owner: platform-ui-engineer (screen) + qa-engineer (test) · status: done
paths: the splash credits view in Packages/GameUI (Credits*), UITests/CreditsUITests.swift, UITests/SliceFlowTests.swift, UITests/PauseUITests.swift (launch helper only)
depends: -
spec: docs/reports/T-042-*.md (earlier race fix)
acceptance:
- Root cause found ("Activation point invalid": button off-screen/behind scroll view or mid-animation); fixed in the view and/or a shared launch helper that waits for hittable
- CreditsUITests, SliceFlowTests and PauseUITests pass 5 gate runs in a row with another build running

## T-114 Remaining UI tests launch past the splash
owner: platform-ui-engineer (screens) + UITests · status: done
paths: UITests/SliceQAUITests.swift, UITests/DeviceCheckQAUITests.swift, UITests/LaunchSmokeTests.swift, UITests/UITestHelpers.swift (move helpers out of PauseUITests.swift; folder-synced group, check that no xcodeproj edit is needed)
depends: T-113
spec: docs/reports/T-113-platform-ui-engineer.md
acceptance:
- Every UI test that needs the menu launches through `launchPastSplash`, or has a written reason why it is race-safe
- The `-holdSplash` flag is documented in the list of launch arguments
- NEW: SliceFlowTests.swift:33 "pause menu did not open" failed in 2 of the last 4 gates (T-107 first gate, T-116). Find the root cause (a tap lost under load or during the countdown? main thread starved by the heavier world?) and fix it in GameUI if it is a real bug: a player's pause tap must never be lost.
- The UI tests pass 3 times in a row on a quiet simulator

## T-115 Screenshot camera for any spot on the route (DEBUG)
owner: platform-ui-engineer · status: todo
paths: App/**, Packages/GameUI/Sources/GameUI/Debug/**
depends: T-100
spec: docs/reports/T-100-gameplay-engineer.md (item 5)
acceptance:
- In DEBUG, `-worldPreview <preset>` opens GameWorldView straight away at that preset, without loading a run. Release ignores the flag.
- Two launches with different presets give two different poses. Screenshots of Start, Charlie Brown's and Flyovers are saved to docs/reports/screens/T-115-*.png.

## T-116 Visual fixes seen in the T-100 shots
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/WorldAssets/Sources/WorldAssets/Resources/Materials/materials_manifest.json (tint only; art-audio confirms)
depends: T-100
spec: docs/ART_STYLE.md
acceptance:
- The road no longer ends in a hard straight edge behind the start line: it runs on, or fades out, past the camera's view distance.
- The grass tint is toned down to the muted UK verge green from ART_STYLE, and a before/after screenshot shows it.
- From T-107: check in a device or simulator capture that streamed props (Run/PropStreamer.swift:47) and tiles get the sky IBL. Unity's wrapper docs suggest the receiver applies to descendants, but there is no Apple statement. If not, add ImageBasedLightReceiverComponent where they spawn (performance-engineer owns Run/).
- Review shoulds from T-100: JunctionSurfaceMesher.swift:17/:33 asserts in DEBUG, or a test proves, that every island hole gets bridged. Callers throw away partial geometry when :64 is cancelled.

## T-098b Resolve the two GameCore tests T-098 regressed, and add the r1s1 cap probe
owner: qa-engineer · status: done
paths: Packages/GameCore/Tests/GameCoreTests/**, docs/reports/T-098b-qa-engineer.md (on branch worktree-agent-af0b01421bfb70c47)
depends: T-098
spec: docs/reports/T-098-gameplay-engineer.md; docs/GDD.md (lane drop, fair merge)
acceptance:
- DrivingLaneDropTests: the verge classification at the rt14 3.8 km drop is checked against the data. The test keeps its intent (no soft-lock for a lane-holder) with a meaningful bound.
- TrafficFairMergeTests: the cause of seed 31337 and seed 555 is found. A bound is re-pinned only if the run is still fair; otherwise a source fix goes back to the engineer.
- The r1s1 limitedSideways probe counts 0 firings over 300 s on seeds 1-3.

## T-117 Sky HDRs + street furniture props (ART_STYLE M3-A2 + the sky half of M3-A3)
owner: art-audio · status: done
paths: Assets/Source/sky/**, Assets/Source/props/**, Packages/WorldAssets/Sources/WorldAssets/Resources/Sky/**, Packages/WorldAssets/Sources/WorldAssets/Resources/Props/**, docs/CREDITS.md (rows for this task only), docs/reports/T-117-art-audio.md
depends: T-106
spec: docs/ART_STYLE.md §Lighting, §5 M3-A2, palette
acceptance:
- Sky, delivered FIRST and committed on its own. Files: Resources/Sky/sky_overcast.hdr (kloofendal_overcast_puresky, 1k) and Resources/Sky/sky_clear.hdr (kloofendal_48d_partly_cloudy_puresky, 1k). CC0, with checksums recorded and CREDITS rows.
- Props:
  - lighting column, W-beam barrier piece, concrete barrier piece, direction-sign pole, camera pole, 4 trees, 3 hedges or shrubs, bin, bollard;
  - USDZ, Y up, 1 unit = 1 m, pivot at the base, one material each, within the ART_STYLE §4 triangle caps;
  - every licence is CC0 or written by our own scripts. Nothing is bought.
- Assets: Resources/Props/props_manifest.json lists each prop's file, triangle count, licence and source. Renders are saved to docs/reports/screens/T-117-props.png.
- security-compliance approves the licences.

## T-107 Lighting, sky, haze (ART_STYLE M3-A3)
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Look/** (new), Packages/GameWorld/Tests/GameWorldTests/Look*, Packages/GameWorld/Sources/GameWorld/Run/RunWorldView.swift (one call site that attaches Look), docs/reports/T-107-gameplay-engineer.md, docs/reports/T-107-look-proposal.json
depends: T-100, T-106, T-117 (sky files; until they land, use a procedural gradient fallback)
spec: docs/ART_STYLE.md §Lighting, §Fog and distance, §palette
acceptance:
- One sun, a DirectionalLight at about 40° elevation in warm white. Shadows reach about 60 m around the player, for the player car and nearby buildings only.
- IBL comes from the sky HDR when it is present, with a fallback otherwise. The visible sky shows zenith #8FB4DC fading to horizon haze #D5DCE2.
- Distance haze on the shared road, ground and building materials: it starts at about 250 m and is full at 700 m, unless RealityKit cannot do it, in which case the report says so with the reason.
- The road reads mid-grey and the grass is muted (#6F8A55 verge). Nothing looks toy-bright.
- Draw calls stay ≤150 at the Start, Charlie Brown's and Flyovers presets. The frame-time cost is measured on the simulator and noted.
- Look values are proposed in docs/reports/T-107-look-proposal.json for the designer to move to data/tuning/look.json.
- Screenshots T-107-start.png and T-107-midroute.png have no HUD.

## T-118 BUG-T098b-1: player car pinned on the rt15 left verge beside the side road (high)
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Sources/RoadNetwork/** (edge/side-road block only), Packages/GameCore/Tests/GameCoreTests/Driving*
depends: T-098
spec: docs/reports/T-098b-qa-engineer.md §1
acceptance:
- At (-3428.9, -1172.06) on rt15 at d≈119 m, steering, braking and reversing all move the car within 1 s.
- The withKnownIssue in `heldLeftLaneOnRt14IsNotPinned` is removed and the test passes.
- A sweep test drives along each r1s1 left and right edge and finds no other pins.
- T-098 review shoulds: surface(at:) line bands use the mitred offset (RoadGraph+Surface.swift:114,148); junction height/normal checked for sloped junctions (:60-70); test for the barrier normal when the car is exactly on the line (RoadGraphBuilder+V2.swift:70-72).

## T-119 BUG-T098b-2: ending-lane driver held up to 5.6 s at the 3.8 km lane drop (medium)
owner: game-designer (ruling) then gameplay-engineer (TrafficAI) · status: done
paths: docs/GDD.md (ruling), Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/GameCoreTests/TrafficFairMerge*
depends: T-098, T-101
spec: docs/reports/T-098b-qa-engineer.md §2
acceptance:
- The designer sets the maximum fair hold for a merging player.
- TrafficAI lets the player merge within that hold on all tested seeds.
- The withKnownIssue in `carefulDriverInTheEndingLaneMerges` is removed.
- STATUS 2026-12-21: mostly resolved by T-118. 46/48 seeds are held at most 3.8 s. The open item is BUG-T119-1 (low): seeds 11329 (4.2 s) and 13795 (4.4 s), kept as withKnownIssue. The designer rules on 4.5 s vs a TrafficAI fix (docs/reports/T-119-qa-engineer.md).

## T-101 Traffic on v2 roads: junction polygons, roundabout entry/exit, merges on new lanes
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**, docs/reports/T-101-gameplay-engineer.md
depends: T-098
spec: docs/reports/T-092-technical-architect.md §5 (T-101); docs/GDD.md traffic section
acceptance:
- Traffic routes through junction polygons via RoadGraph junction(at:), and through the Charlie Brown's roundabout with entry give-way and exit selection, with no overlaps or stalls. A seeded 5-minute r1s1 test shows 0 car-car overlaps and 0 stalls over 10 s.
- Merges use the new lane data. Lane-ending traffic merges before the taper in a test.
- The step-time budget test still passes: under 0.5 ms with 40 vehicles.
- Do NOT touch GameCoreTests/TrafficFairMerge*: T-119 follows after this task.

## T-120 Traffic follow-ups from the T-101 review
owner: gameplay-engineer (source) + qa-engineer (GameCoreTests) · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**, Packages/GameCore/Tests/GameCoreTests/TrafficR1S1Overlap*
depends: T-101, T-118
spec: docs/reports/T-101-gameplay-engineer.md
acceptance:
- Find the root cause of the over-cap lane change at rt19 249 m (lateral offset across a yaw/mitre change). Measure the offset along the yaw-continuous lane normal, then put the sideways allowance back to 1.2, or justify 1.5 with the cause written down.
- Tests:
  - a rejected spawn leaves the RNG state unchanged;
  - the reverse-direction joint spawn block;
  - the merge test passes without relying on the maxSidewaysStep change.
- A 5-minute r1s1 overlap and stall test in GameCoreTests (snippet in the T-101 report): 0 overlaps, 0 stalls over 10 s, seeds 1-6.
- From the T-101 fix-round review:
  - re-run isVisible on the relocated (escape) spawn pose, so cars cannot pop in view (Spawning.swift:128-136);
  - move deadLaneFraction into data/tuning (designer), with the measurements at 0.25 and 0.75 written down;
  - fix the stale comment and the playerBeside/move doc, and name the margins;
  - rule on seed 777 (1.6 vs 1.5 m/s scrape);
  - check that replay fixtures survive the change in vehicle-ID order.
- The T-101 report says roundabout give-way is DEFERRED: traffic is on the route and opposing carriageways only (R-SIDE-3), and junction(at:) is not on RoadQuerying.

## T-121 Run wiring: callers use geometryOrThrow; IBL reaches streamed props and tiles
owner: performance-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Run/**, Packages/GameWorld/Sources/GameWorld/Preview/WorldPreviewModel.swift
depends: T-107, T-116
spec: docs/reports/T-116-gameplay-engineer.md, docs/reports/T-107-gameplay-engineer.md
acceptance:
- RunSession.swift:91 and WorldPreviewModel.swift:37 call geometryOrThrow and never mount partial geometry.
- Streamed props (PropStreamer.swift:47) and tiles get the sky IBL. A screenshot shows a lit prop, or ImageBasedLightReceiverComponent is added where they spawn.

## T-122 Contracts M2c: C8 events, C10 settings save, C11 render quality, C12 HUD
owner: technical-architect · status: done
paths: Packages/GameCore/Sources/CoreContracts/**, Packages/GameWorld/Sources/GameWorld/Contracts/**, Packages/GameCore/Tests/CoreContractsTests/**, docs/ARCHITECTURE.md, docs/DECISIONS.md
depends: T-095
spec: docs/reports/T-092-technical-architect.md §4 (C8, C10, C11, C12)
acceptance:
- C8: GameEvent.kerbStrike, driftStarted/driftEnded(score data), Contact.Other.barrier(kind).
- C10: PlayerSettings graphicsQuality, steeringPreset and assists, with a v→v+1 save migration and a test.
- C11: RenderQuality plus setQuality(_:). RenderSpace gains pitch/roll.
- C12: HUDSnapshot gear, rpmFraction and driftScore?.
- All additive and source-compatible. Existing consumers compile unchanged, or the architect updates the call sites listed in the report.

## T-123 Car models: 3 player cars + 7 traffic types (ART_STYLE M3-B1)
owner: art-audio · status: done
paths: Assets/Source/cars/**, Packages/WorldAssets/Sources/WorldAssets/Resources/Vehicles/**, Packages/WorldAssets/Sources/WorldAssets/Resources/manifest.json (Vehicles entry only), docs/CREDITS.md (rows for this task), docs/reports/T-123-art-audio.md, docs/reports/screens/T-123-*.png
depends: T-117
spec: docs/ART_STYLE.md §5 M3-B1, §4 budgets, palette
acceptance:
- Player cars (3) and traffic (hatch, saloon, estate, van, lorry, bus, cab) at 2k to 4k triangles each. Fictional designs with no real badges or grilles. Clear-coat palette.
- Wheels are separate nodes named wheel_fl/fr/rl/rr. Lamps use emissive materials named lamp_*.
- USDZ files are Y up, 1 m units, with the pivot at ground centre. Every licence is CC0 or own work.
- WorldAssetsTests pass. A contact-sheet render is saved. security-compliance approves.

## T-103 Gameplay depth: drift and near-miss scoring, kerb/surface penalties, HUD gear/rpm/drift
owner: gameplay-engineer (GameCore) then platform-ui-engineer (HUD) · status: done
paths: Packages/GameCore/Sources/GameCore/Scoring/**, Packages/GameCore/Tests/GameCoreTests/Scoring*, Packages/GameWorld/Sources/GameWorld/Run/RunSession.swift (redlineRpm pass-through only, agreed with performance-engineer), then Packages/GameUI/Sources/GameUI/HUD/**
depends: T-122
spec: docs/GDD.md §12 (M2 scoring), docs/reports/T-122-technical-architect.md (C8, C12)
acceptance:
- Drift: driftStarted and driftEnded are emitted, and a banked or lost score follows the GDD and tuning values. Near-miss scoring is in place. Kerb strikes and surface use apply the GDD penalties.
- A golden-digest test proves the run digest is unchanged when there is no drift.
- The HUD shows gear, an rpm bar and the drift score. A screenshot is saved.

## T-104 Settings: assists, steering preset, graphics quality; save v2 repair
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/Settings/**, Packages/GameServices/Sources/GameServices/Saves/**, Packages/GameServices/Tests/GameServicesTests/Save*
depends: T-122
spec: docs/reports/T-122-technical-architect.md (C10, C11), docs/GDD.md settings
acceptance:
- The settings screen shows an assists preset (casual/standard/pro), a steering preset and graphics quality. Each change persists, and graphics quality calls setQuality.
- SaveRepair clamps or repairs unknown steeringPreset, sensitivity and assist values. Tampered saves cannot crash the game or enable a forbidden assist. Tests cover both.
- T-104 must merge before, or together with, any task that passes steering sensitivity into input. That code clamps non-finite or ≤0 values too (security, T-122: Int(nan) traps).
- A screenshot is saved.

## T-124 Wire the new car models: vehicle map, wheel spin and steer, lamps, body pitch/roll (T-109 scope)
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Vehicles/** (new; VehicleSync moves here with performance-engineer's agreement), Packages/GameWorld/Sources/GameWorld/**/SceneModels.swift, Packages/GameWorld/Tests/GameWorldTests/Vehicle*
depends: T-123, T-122
spec: docs/reports/T-123-art-audio.md (wiring), docs/reports/T-092-technical-architect.md T-109, C11 BodyAttitude
acceptance:
- The 4 new models are mapped: estate→traffic_estate, blackCab→traffic_cab, and CarID saunter/errand to their models.
- Wheel nodes spin with speed and the front wheels steer. Brake lights and lamps light up. The body pitches and rolls via BodyAttitude.
- MaterialMerge is skipped for the player and near cars.
- Work on top of branch worktree-agent-a8de2a70e2052e813 (T-123). Its gate fails only on VehicleMergeTests.swift:55, where the expectedTriangles pin still holds the old box-car counts. Re-pin it to the new models' counts (a legitimate asset change), keep the bounds checks, and merge T-123 and T-124 together.
- Draw calls stay ≤150 at every preset. Screenshots T-124-*.png show no HUD.

## T-126 Wire settings into the live game: save limits from controls.json, graphics quality, steering sensitivity
owner: platform-ui-engineer · status: done
paths: App/**, Packages/GameUI/Sources/GameUI/{RunViewModel,RootView,GameConfig,InputProcessor}.swift, Packages/GameUI/Tests/GameUITests/{Settings*,Input*,Run*}
depends: T-104, T-114
spec: docs/reports/T-104-platform-ui-engineer.md (NOTES: not wired)
acceptance:
- GameConfig.saveLimits() passes steeringSchemes and sensitivityOptions from controls.json.
- QualityApplier.apply runs at run start and whenever the setting, the thermal tier or Reduce Motion changes.
- The code that passes sensitivity into input clamps non-finite or ≤0 values. A test feeds it NaN.
- A screenshot shows the effect of the Low and High settings.
- T-104 review shoulds:
  - a test pins the midpoint snap (SaveSupport.swift:112);
  - pickers show a selection for off-list values, or load SteeringOptions from tuning (GameplaySettingsSection.swift:30);
  - rename the test at SettingsGameplayTests.swift:53.
- Security (T-104):
  - with empty sensitivityOptions, clamp to 0.5...2.0, with a test;
  - input code re-clamps sensitivity;
  - never call Int() on unchecked floats;
  - sensitivity stays out of ranked validity, or is recorded in RunSetup;
  - a NaN/1e308 input test.

## T-127 Make the traffic step-time perf tests robust to machine load
owner: qa-engineer · status: done
paths: Packages/GameCore/Tests/TrafficAITests/TrafficFollowUpTests.swift, Packages/GameCore/Tests/TrafficAITests/TrafficDeterminismTests.swift, docs/reports/T-127-qa-engineer.md
depends: -
spec: D-A20 (timing tests), docs/LESSONS.md
acceptance:
- The stepTimeWithFortyVehicles* tests still fail if the code really gets slower (prove it with a deliberate 2x slowdown in a scratch run, not committed), but they pass while other builds run. Take the best of N repeats rather than the mean, keep the 0.5 ms bound, and document why.
- They fail in 0 of 3 swift test runs while a parallel `swift build` runs.

## T-103b HUD: gear, rev bar, drift score
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/{HUDViews,HUDFormatting}.swift, Packages/GameUI/Tests/GameUITests/HUD*
depends: T-103 (GameCore), T-122
spec: docs/GDD.md §12.5.1 and the HUD section; CoreContracts HUD.swift (C12)
acceptance:
- The HUD shows the current gear, an rpm bar from rpmFraction (with a redline zone), and the live drift score while drifting (banked or lost feedback when the drift ends).
- VoiceOver labels are present. Reduce Motion is respected. No per-frame allocations in the views.
- A screenshot is saved (taken later, in the gate phase, if the disk is tight).

## T-128 Tilt steering (CoreMotion)
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/{InputProcessor,ControlsView}.swift, Packages/GameUI/Sources/GameUI/Settings/SteeringOptions.swift, Packages/GameUI/Tests/GameUITests/Input*
depends: T-126
spec: data/tuning/controls.json `tilt`; docs/GDD.md controls
acceptance:
- Tilt drives steering through CoreMotion only while a run is active. It stops on pause and in the background. A missing gyro falls back to drag. "Tilt" goes back into the picker.
- No new permission prompt: Core Motion device motion needs none on iOS. Security confirms.

## T-129 Move the device-tier heuristic and the sensitivity range into tuning
owner: game-designer (keys) then platform-ui-engineer · status: done
paths: data/tuning/controls.json, data/tuning/graphics.json (new, designer), Packages/GameUI/Sources/GameUI/Settings/QualityApplier.swift, Packages/GameUI/Sources/GameUI/InputProcessor.swift, Packages/GameServices/Sources/GameServices/Saves/SaveSupport.swift
depends: T-126
acceptance:
- sensitivityRange and the device-tier rule (an allowlist by device model, with a memory fallback) come from tuning. There is one source shared by InputProcessor and SaveRepair.

## T-120b Traffic: the measured items left over from T-120 (they need a build)
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**, Packages/GameCore/Tests/GameCoreTests/Traffic*
depends: T-120
spec: docs/reports/T-120-gameplay-engineer.md, D-P24
acceptance:
- rt19 249 m lateral offset: measure along the yaw-continuous lane normal. Put the sideways allowance back to 1.2, or justify 1.5 with the cause written down. The merge test then passes without relying on the maxSidewaysStep change.
- Seed 777 is root-caused and either fixed or kept as withKnownIssue with the cause (D-P24).
- Replay and traffic fixtures checked after the escape-visibility spawn drops (regenerate them if they shifted, with a note).
- Make the T-120 RNG-invariant test sturdier: count draws with a counting RNG around only the spawn call (review of 857f769).
- Review shoulds:
  - trim the 0.25 and 0.75 sweep to about 5 seeds;
  - the r1s1 stall rule excludes legitimate signal and yield queues.

## T-130 HUD drift-pill follow-ups (T-103b review)
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/{HUDViews,RunViewModel}.swift, Packages/GameUI/Tests/GameUITests/{Feedback*,HUD*}
depends: T-103b
acceptance:
- A test covers a drift end and .ended arriving in one batch.
- onAppear does not replay a stale flash after the HUD is rebuilt on pause (clear or age-check lastDriftEnd).
- Two announcements in one frame (drift end plus "Finished") are queued, not cut off.

## T-131 Audio start-up must not abort when the audio server is slow
owner: platform-ui-engineer · status: done
paths: Packages/GameServices/Sources/GameServices/Feel/FeelOutputs.swift (the audio code lives here; there is no Audio/ folder), Packages/GameServices/Tests/GameServicesTests/Audio*
spec: docs/ARCHITECTURE.md (audio service)
acceptance:
- AVAudioEngine setup (outputNode, start) runs off the launch path, or is deferred and retried. An RPC timeout or start failure leaves the game silent but running, never SIGABRT.
  Evidence: 8 simulator crash reports, 2026-12-22 00:22-00:27, AVAudioEngineImpl::GetOutputNode -> AURemoteIO::Cleanup -> _ReportRPCTimeout.
- A test with a fake engine that throws on start: the audio service reports unavailable, and the app flow continues.

## T-132 M2-BUG-A: button-steering pads cover the speedometer, limit sign and gear
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/{ControlsView,HUDViews}.swift, Packages/GameUI/Tests/GameUITests/{HUD*,Controls*}, UITests/M2QAPassUITests.swift (screenshot only)
depends: T-126, T-103b
spec: docs/reports/M2-qa-report.md (M2-BUG-A), screenshot docs/reports/screens/M2-T-126-button-steering.png
acceptance:
- In buttonSteer mode, no HUD element (speedometer, limit sign, gear, rev bar) overlaps the LEFT/RIGHT pads or their hit areas, on iPhone 17 and the smallest supported iPhone, in landscape and with the largest Dynamic Type the HUD supports.
- Drag mode layout is unchanged.
- The pads stay large and reachable by the left thumb, and the pedals (right side) are unchanged.
- Screenshot docs/reports/screens/T-132-button-steering.png.

## T-133 Button-mode HUD at the largest control scale and Dynamic Type (T-132 review shoulds)
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/{ControlsView,HUDViews}.swift, Packages/GameUI/Tests/GameUITests/{Controls*,HUD*}
depends: T-132
acceptance:
- At control scale 1.4 and 375 pt landscape height with a two-line message, the lifted cluster does not overlap the message slot. Cap the cluster's scale in button mode, or clamp the message slot.
- The pads' bottom padding uses SteerPadLayout (ControlsView.swift:37), and a test compares the real cluster-plus-clearance against the message slot's bottom.

# Milestone 3: buildings, scenery and polish (D-P25: work on main; release/m2 stays frozen)

## T-134 Buildings and facades (ART_STYLE M3-B2)
owner: art-audio · status: done
paths: Assets/Source/buildings/**, Packages/WorldAssets/Sources/WorldAssets/Resources/Buildings/**, Packages/WorldAssets/Sources/WorldAssets/Resources/manifest.json (Buildings entries only), docs/CREDITS.md (rows for this task only), docs/reports/T-134-art-audio.md
spec: docs/ART_STYLE.md M3-B2 and §4 (tri caps)
acceptance:
- Facade atlas sets for semi-detached brick housing, terrace, retail shed, industrial unit and flats. Gabled and hipped roof kit. 3 LODs each. No brand or shop text (name audit clean).
- CC0 or licence-cleared only, with CREDITS rows. Every file name is unique (WorldAssets flattens Resources). Manifest entries are present (ManifestCoverageTests).
- Renders in docs/reports/screens/T-134-*.png. Security review (assets).

## T-135 Place buildings and props along the route (ART_STYLE M3-B3)
owner: gameplay-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/World/**, Packages/GameWorld/Sources/GameWorld/Run/PropStreamer.swift, Packages/GameWorld/Tests/GameWorldTests/{World*,Prop*}
depends: T-134
acceptance:
- OSM building footprints are extruded with the T-134 facades and roofs, with LOD by distance. Street furniture is placed by instancing. Draw calls and triangles stay under the §4 targets (measured).
- Before and after screenshots at Charlie Brown's and mid-route.

## T-136 Graphics Low and High must look different (M2-BUG-C)
owner: performance-engineer · status: done
paths: Packages/GameWorld/Sources/GameWorld/Look/**, Packages/GameWorld/Sources/GameWorld/Run/RunSession.swift (quality hooks only), Packages/GameWorld/Tests/GameWorldTests/{Look*,Quality*}
spec: docs/reports/M2-qa-report.md M2-BUG-C; CoreContracts C11 render quality
acceptance:
- Low turns off or reduces shadows, haze and prop density, and lowers the render scale. High turns them on. Applying mid-run takes effect within 1 s.
- Paired screenshots show a visible difference, with frame-time numbers for both.

## T-137 Name audit: parse Radiance .hdr (scan the header, skip the RLE pixel data)
owner: release-manager · status: done
paths: tools/MapPipeline/Sources/MapPipelineCore/Audit.swift, tools/MapPipeline/Tests/MapPipelineCoreTests/ImageMetadataAuditTests.swift
spec: docs/reports/M2-hdr-audit-security.md (7 tests specified); same rules as T-112
acceptance:
- The Radiance header and any trailing bytes are scanned; RLE scanlines are not. A malformed file is scanned raw.
- The M2 build's sky_clear.hdr no longer hits, and a header comment containing the placeholder word does hit.
- code-reviewer and security-compliance approve.

## T-137b Name audit: look inside USDZ (zip) entries and use the image parsers on embedded images
owner: release-manager · status: done
paths: tools/MapPipeline/Sources/MapPipelineCore/Audit.swift, tools/MapPipeline/Tests/MapPipelineCoreTests/ImageMetadataAuditTests.swift
depends: T-137
spec: T-134 security review: 88 raw 2-character hits inside JPEG scan data that the USDZ files embed byte for byte. A raw scan of .usdz would fail testflight.sh for M3.
acceptance:
- The USDZ (stored zip) is walked by its central directory. Embedded JPEG, PNG, KTX and HDR files go through the metadata parsers; USDA/USDC text and other entries are scanned raw. Malformed zips are scanned raw, and entry counts and sizes are bounded.
- The T-134 building USDZ files give 0 hits. A placeholder word in a USDA customLayerData inside a USDZ is caught.

## T-138 Solid black capsule at the left edge in a run (seen in T-136-high-b.png)
owner: qa-engineer (repro), then platform-ui-engineer · status: done
paths: (repro only) docs/reports/T-138-qa-engineer.md, docs/reports/screens/T-138-*.png
spec: docs/reports/screens/T-136-high-b.png. The left edge shows an opaque black vertical capsule where T-136-low-b.png shows the translucent drag-steer zone.
acceptance:
- Reproduce on main, or show it cannot be reproduced: which screen, which steering scheme, which quality and which moment (the drag-hint animation?).
- If it reproduces, a fix task follows with the owner's paths.

## T-128b Tilt review shoulds
owner: platform-ui-engineer · status: done
paths: Packages/GameUI/Sources/GameUI/ControlsView.swift, Packages/GameUI/Sources/GameUI/RootView.swift (inject only), Packages/GameUI/Tests/GameUITests/Input*
depends: T-128
spec: T-128 code review (docs/reports/T-128-platform-ui-engineer.md)
acceptance:
- CoreMotionSource.deviceHasMotion uses one cached CMMotionManager (static), not a new one per call
- onTermination is set before startDeviceMotionUpdates
- steeringOptions are injected from controls.json, so tuning is honoured; a test proves a non-default value reaches runTilt

## T-140 Audio pass: engine, tyre, wind and ambience loops (ART_STYLE M3-C2)
owner: art-audio · status: done
paths: Assets/Source/audio/**, Packages/WorldAssets/Sources/WorldAssets/Resources/Audio/**, docs/CREDITS.md, docs/reports/T-140-art-audio.md
depends: T-131
spec: docs/ART_STYLE.md group 3 (M3-C2); docs/GDD.md audio section
acceptance:
- Engine loops at 3+ rpm bands (seamless loops, the same pitch reference), tyre squeal/skid loop, wind/road-noise loop, ambient traffic bed; each CC0 or another licence the security list allows, recorded in docs/CREDITS.md with its source URL
- A manifest (audio_manifest.json) marks each clip positional or flat, its loop points and its target loudness (normalised to -16 LUFS ±1 for loops)
- File names are unique in WorldAssets (resources are flattened); the total added size is ≤ 6 MB (AAC/CAF)
- The name audit gives 0 hits on the new files

## T-139 App icon refresh (ART_STYLE M3-C1, icon half)
owner: art-audio · status: done
paths: Assets/icon/**, App/Assets.xcassets/AppIcon.appiconset/**, docs/CREDITS.md, docs/reports/T-139-art-audio.md
depends: T-140 (shares docs/CREDITS.md)
spec: docs/ART_STYLE.md group 3 (M3-C1)
acceptance:
- A 1024 px icon in the new M3 look (the car on the A406 flyover silhouette), light, dark and tinted variants, no text, no real brand marks
- Readable at 60 px; a preview sheet is saved to docs/reports/screens/T-139-icon-sheet.png

## T-140b Wire the T-140 audio clips into the engine
owner: platform-ui-engineer · status: done
paths: Packages/GameServices/Sources/GameServices/Feel/**, Packages/GameServices/Tests/GameServicesTests/Feel*, docs/reports/T-140b-platform-ui-engineer.md
depends: T-140, T-131
spec: docs/reports/T-140-art-audio.md (wiring section); docs/GDD.md audio
acceptance:
- Load the wz_* clips and audio_manifest.json from the WorldAssets bundle. Engine bands crossfade by rpm with rate pitch of about ±15%; tyre skid volume follows rear slip; wind follows speed; the traffic bed stays flat and quiet
- The T-131 rules still hold: lazy/off-main start, isRunning guards, SilentFeelAudio under -uiFreshSave, and no engine in GameServices tests (fakeStart seam)
- A missing clip falls back to the current synth; tests cover the crossfade weights, the slip and speed mapping, and the fallback

## T-141 Real rear slip for the skid audio (after M3)
owner: technical-architect (HUDSnapshot field), then platform-ui-engineer · status: todo
paths: CoreContracts HUDSnapshot (architect); Packages/GameServices/Sources/GameServices/Feel/FeelPlayer.swift
depends: T-140b
spec: docs/reports/T-140b-platform-ui-engineer.md
acceptance:
- HUDSnapshot exposes rear slip from RunState.player.dynamics.slipAngleRear; FeelPlayer.driftSlipStandIn is removed; a test proves the skid gain follows the real slip
- (T-140b review shoulds) FeelPlayer ContinuousKey includes a slip step, so skid onset doesn't lag at steady speed; SynthFeelAudio uses the manifest band rpm rather than defaultBandRpm

## T-142 Release code has no UserDefaults reads (M3 security B1, same fix as the M2 hotfix 6b16d2f)
owner: platform-ui-engineer · status: done
paths: Packages/GameServices/Sources/GameServices/Feel/FeelOutputs.swift
depends: T-140b
spec: docs/reports/M3-security-audit.md B1; docs/DECISIONS.md D-P30
acceptance:
- The uiFreshSave read sits inside #if DEBUG, and Release always uses the real audio; no Release UserDefaults read remains in Packages/*/Sources or App

## T-143 Trace the hunter-sweep wreck (nippy, seed 90210), new in M3
owner: gameplay-engineer · status: done
paths: Packages/GameCore/Tests/GameCoreTests/** (repro test); a fix path to be named after tracing
depends: T-120b
spec: docs/reports/M3-balance.md (watch item)
acceptance:
- A deterministic repro test for the wreck; the root cause is named; a fix or an accepted-risk decision follows
result: the player BOT overshoots the rt08→rt09 lane drop (8 m look-ahead) and hits the barrier; traffic is not at fault and there is no game bug. The repro test (env-gated) is on branch task/T-143-repro (3019282) and merges with the next gated GameCore task. Optional bot fix: a speed-scaled look-ahead in AutopilotPort.

## T-144 Audio start must never abort the app (follow-up to M3 preflight B1)
owner: platform-ui-engineer · status: done
paths: Packages/GameServices/Sources/GameServices/Feel/**, Packages/GameServices/Tests/GameServicesTests/Feel*
depends: T-140b
spec: docs/reports/M3-preflight.md B1 and its addendum
acceptance:
- If the audio server is unresponsive (RPC timeout), the app keeps running silently instead of aborting: investigate AVAudioSession activation first, a configuration-change/mediaServicesWereReset path, and building the graph only after the session is active
- If the device check in D-P31 shows a crash, this becomes P0 before any upload

# Milestone M3.2: phone-check feedback (D-P32)

## T-145 M3.2 design: grip, walls, cameras, GPS, roads
owner: game-designer · status: done
paths: docs/GDD.md, data/tuning/cars.json, data/tuning/hud.json, data/tuning/world.json, data/tuning/controls.json
depends: -
spec: docs/DECISIONS.md#D-P32
acceptance:
- New GDD section "13. M3.2" covers: M1-like grip (no slide from steering alone at any speed, slides only from drift input or handbrake), wall contact (glance keeps a stated share of speed, never pinned), speed camera trigger point (flash only when the car crosses the camera's line), GPS (original name, layout on iPhone and iPad, turn banner, mini-map, ETA, camera and police alerts, how it fits the existing HUD), road look targets (UK marking types and widths per road class)
- Tuning values for the above live in the JSON files listed; each new key is named in the GDD

## T-146 Speed cameras flash before the car reaches them
owner: gameplay-engineer · status: todo
paths: Packages/GameCore/Sources/Enforcement/**, Packages/GameCore/Tests/GameCoreTests/Enforcement*, Packages/GameWorld/Sources/GameWorld/Effects/**
note: T-145 lead: the van tickets anywhere within detectionRangeMetres (150 m) before it. Designer (game-designer, small follow-up) adds enforcement.json mobileVan.measureAt "vanLine", lineCrossToleranceMetres 2.0, propToTriggerLineMaxMetres 1.0 (GDD 13.3) before this task starts
depends: -
spec: docs/GDD.md#46-road-cameras-and-offences-enforcementjson-positions-in-datalevels
acceptance:
- Root cause proven (trigger distance, the world position of the camera prop vs the rule's position, or the flash effect's timing) before any fix
- The flash and the offence happen when the car crosses the camera's line (within 2 m), never earlier; a test proves it for fixed and mobile cameras
- Screenshot or frame capture showing the flash at the camera

## T-147 Hitting a wall or a car pins you until you nearly stop
owner: gameplay-engineer · status: todo
paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Tests/GameCoreTests/Driving*
depends: -
spec: docs/GDD.md#41-driving-and-contact
acceptance:
- Root cause proven first (T-145 lead: barrier.blockedSpeedScrubFactor 0.97 per tick keeps about 16% of speed per second; final values in cars.json contact.wallM32, GDD 13.2)
- After a wall or barrier hit at any speed and angle, throttle plus steering away frees the car within 0.5 s without braking; a test covers 30, 70 and 110 mph at 10°, 30° and 60°
- A glancing hit (under 20°) keeps at least 70% of speed (until T-145 sets the final value)
- The same for hitting a traffic car: the player separates and drives on within 0.5 s, never stays stuck to it; a test proves it (check Packages/GameCore/Sources/TrafficAI contact code; report if the fix is outside these paths)

## T-148 M1-like grip at speed
owner: gameplay-engineer · status: todo
paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Tests/GameCoreTests/Driving*
depends: T-145, T-147
spec: docs/GDD.md#13 (T-145)
acceptance:
- Full steering lock at 30–130 mph never spins or slides the car without drift input or handbrake; a test sweeps it
- Drift input still starts a drift and drift points still score (existing drift tests stay green)

## T-149 Roads and markings that read as a real UK dual carriageway
owner: gameplay-engineer · status: todo
paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Sources/GameWorld/Look/**, Packages/GameWorld/Tests/**/Road*
depends: T-145
spec: docs/GDD.md#13 (T-145), docs/GDD.md#124-roads-r1s1-must-read-as-the-a406-worldjson-roadfurniturem2-level-data
acceptance:
- Check the TSRGD diagram numbers and sizes in GDD 13.5 / world.json roadLookM32 against the gov.uk PDFs first (the designer wrote them from memory)
- Markings follow the T-145 spec; no shimmer or z-fighting at distance; asphalt has visible variation; before and after screenshots at 3 spots

## T-150 GPS (original Waze-style nav)
owner: technical-architect (contract) then platform-ui-engineer (view) · status: todo
paths: (set when T-145 is done)
depends: T-145
spec: docs/GDD.md#13 (T-145)
acceptance:
- Architect writes the GPS contract from GDD 13.4 (route, next manoeuvre, hazards ahead); UI builds it from hud.json gpsM32
- security-compliance clears the name "Roodle" and the pigeon mascot "Pip" (trademark search, trade-dress distance from Waze) before any UI work

## T-151 Engine rev audio crackles about once a second
owner: platform-ui-engineer · status: todo
paths: Packages/GameServices/Sources/GameServices/Feel/**, Packages/GameServices/Tests/GameServicesTests/Feel*
depends: -
spec: docs/GDD.md#127-feel-additions-feeljson-eventsm2-continuousm2
acceptance:
- Root cause proven (loop seam in the wz_*.caf clips, a buffer re-schedule, the varispeed or crossfade step) before fixing; if the clips are at fault, report it for art-audio (Assets/, WorldAssets Resources/Audio)
- A held rev at a steady and a rising rpm is clean on device; a test proves no gap or discontinuity at the loop point

## T-152 Buildings stream in late, so the road looks empty
owner: gameplay-engineer · status: todo
paths: Packages/GameWorld/Sources/GameWorld/World/**, Packages/GameWorld/Tests/**/Stream*
depends: -
spec: docs/GDD.md#124-roads-r1s1-must-read-as-the-a406-worldjson-roadfurniturem2-level-data
acceptance:
- Buildings and props are in place before they enter the view at top speed on High and Low; no visible pop-in within the haze distance; frame time stays in budget

## T-153 More traffic
owner: game-designer · status: todo
paths: data/tuning/traffic.json, docs/GDD.md#43
depends: T-145
spec: docs/GDD.md#43-traffic-trafficjson
acceptance:
- Density raised to the level the user asked for; playtester-balancer confirms no unfair walls of cars and the medal times still hold; performance-engineer confirms frame time on the low tier

## T-154 Light and shadow flicker in front of the car
owner: gameplay-engineer · status: todo
paths: Packages/GameWorld/Sources/GameWorld/Look/**, Packages/GameWorld/Sources/GameWorld/Camera/**
depends: T-149
spec: docs/GDD.md#8-feel
acceptance:
- Root cause proven (shadow cascade or bias, camera near plane, z-fighting, light moving with the car) before fixing; no flicker in a 60 s drive capture

## T-155 Art direction: make the game look current
owner: art-audio · status: done
paths: docs/ART_DIRECTION.md, Assets/Source/**
depends: -
spec: docs/DECISIONS.md#D-P32
acceptance:
- Done: docs/ART_DIRECTION.md. Follow-ups (next session): T-156 tone mapping + sun/IBL retune (gameplay-engineer, Look); T-157 HDRI sky (art-audio sources it, verify Poly Haven ids first); T-158 building variety (art-audio + gameplay-engineer, World); T-159 Metal post-process spike (technical-architect decision first: xcrun metal fails in the gate, iOS 26 post-process crash report). Road asphalt variants fold into T-149, shadow checklist §1.3 into T-154
- Reference shots and targets for lighting (sun, IBL, time of day), materials (PBR asphalt, buildings, cars), sky, and post-processing (bloom, tone mapping, colour grade, motion blur); each with a CC0 or procedural source and a tier cost; becomes the spec for follow-up engineering tasks
