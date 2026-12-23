# Slip Away (working title): Game Design Document
owner: game-designer · status: v3.0 M2 (T-090, 2026-12-20, under D-P18): section 12 adds the Milestone 2 design (driving model, controls, camera, roads, gameplay depth); sections marked "M2" replace older text. v2.3 (T-007 to T-071) was approved for the slice.

"Slip Away" is a working title only: not public, may change, and needs App Store and trade mark clearance before any public use (BRIEF Producer decisions). The police-escape mode is **Shake the Tail** (mode id `shakeTheTail`).

Source: `docs/BRIEF.md` (v2 plus Producer decisions). Every number lives in `data/tuning/*.json`; this document names the key (`file.json: key.path`) and never holds a number that is not also in a JSON file. Content (routes, sections, cameras) lives in `data/levels/*.json`. Research notes: `docs/reports/T-001-game-designer.md`.

---

## 1. Pitch

A friendly, non-violent arcade driving game on real London roads: weave through London traffic on the North Circular, A12, A13 and M11, score near misses and clean driving, slow down for real speed cameras, slip away from a cartoon police force and beat your friends' times.

- **For:** players who like quick driving games (Traffic Racer, Roblox driving games) and Londoners who want to see their own roads. Age rating target **13+** (leaderboards and challenges count as frequent contests). Players may still be under 18, so the UK Children's Code applies in full: child ad treatment for everyone, no tracking, no random rewards, no spend nudges. A 9+ build stays possible through the competitive switch (section 5.1).
- **Fun in the first 30 seconds:** the game opens straight onto the A406 at Charlie Brown's Roundabout, the player holds one pedal, drags a thumb, slides past a van for a "Near miss!" and sees the first speed camera warning, all within about 30 s. No menus first.
- **What makes it ours:** real roads at true 1:1 scale, real camera positions that actually work, and a three-way tension in every run: go fast, go close, or stay legal.

## 2. Core loop

- **Every 10 seconds:** pick a gap in traffic, pass close (near miss, chain grows, unbanked pot grows), tuck into a lorry's slipstream, watch the camera warning, brake or risk a ticket. M2: the pot is banked only when the chain ends without contact (12.5).
- **Every minute:** clear a 500 m stretch without contact, pass a camera, reach a junction landmark. In Shake the Tail: break line of sight, feel the heat rise.
- **Every run (M2: about 2:45 to 3:35 on r1s1, D-46):** one route section. Finish (time, medal, points), get Coins and XP, see a ghost or a friend's time to beat (friends' times only in the 13+ build, 5.1).
- **Every session (about 5 to 15 minutes):** 3 to 5 runs, progress on daily Goals, buy an upgrade or save for a car, unlock the next section or route.
- **Long term:** XP levels unlock modes, sections, routes and cars; Coins buy cars, upgrades and cosmetics; medals and leaderboards give mastery goals.

## 3. Controls, camera and scale

### 3.1 Orientation and devices
iPhone landscape only (`controls.json: orientation`); iPad is designed for landscape but also works in portrait, because the App Store expects every iPad orientation (D-A21). Universal iPhone and iPad build; iPad shows the same game scaled (Producer decision). Left-hand traffic, right-hand-drive cars, mph everywhere, UK English.

### 3.2 World scale
- **1 unit = 1 metre. The map is 1:1 with the real road** (`world.json: mapScale`). No scaling (see Decision log D-02).
- Player car sizes: `cars.json: cars[].lengthM/widthM/heightM` (starter Nippy is a small hatchback at true size). Cars are styled chunky inside their true bounding box.
- Lane width comes from OSM where tagged, otherwise `world.json: defaultLaneWidthMetres` (slips `defaultSlipLaneWidthMetres`).
- Speeds are simulated in m/s and shown in mph (`world.json: mphToMps`, `hud.json: units`).
- Pavements are not drivable: an invisible barrier sits on the kerb line (`world.json: kerbs`). There are no pedestrians near the road in v1 (`world.json: pedestriansNearRoad`). Cars never flip (`cars.json: contact.carsAlwaysUpright`).

### 3.3 Touch controls (default scheme: drag steer + pedals)
| Input | Where | What it does |
|---|---|---|
| Drag horizontally | Anywhere on the left half of the screen | Steers. Steer amount = horizontal offset from where the finger touched down, full lock at `controls.json: dragSteer.fullLockDragPoints`, dead zone `deadZonePoints`. Release = wheel recentres over `returnToCentreSeconds`. |
| Hold GAS pedal | Bottom-right, largest button (`pedals.gasDiameterPoints`) | Accelerates. |
| Hold BRAKE pedal | Left of GAS (`pedals.brakeDiameterPoints`) | Brakes. Held while stopped for `reverse.holdBrakeWhenStoppedSeconds` = reverse up to `reverse.maxReverseSpeedMps`. |
| Tap BOOST (v1) | Above GAS (`boostButton.diameterPoints`) | Fires boost when the meter is full (section 4.9). |
| Tap pause | Top-left | Pause: resume, restart, reset car, settings, quit. |

Other schemes, chosen in Settings (`controls.json: schemes`):
- **Button steer:** left and right arrow buttons bottom-left; holding ramps to full lock over `buttonSteer.rampToFullLockSeconds`.
- **Tilt (optional):** roll the device; full lock at `tilt.fullLockRollDegrees`, dead zone `tilt.deadZoneDegrees`, calibrated to the current angle at each run start.
- **Auto-throttle** (accessibility, any scheme): the car accelerates by itself; brake still works (`autoThrottle.defaultOn` = off).
- **Control size:** pedal scale options `pedals.sizeScaleOptions`; no hit target smaller than `pedals.minHitTargetPoints`.

Steering is speed-sensitive: maximum wheel angle falls from `steering.maxSteerDegreesAtStandstill` at 0 m/s to `steering.maxSteerDegreesAtTopSpeed` at the car's top speed (linear). Testable: at half top speed the maximum angle is the midpoint.

### 3.4 View camera (`view_camera.json`)
- **Chase (default, slice):** `chase.distanceBehindMetres` behind and `chase.heightMetres` above the car, looking at a point `chase.lookAheadMetres` ahead at `chase.lookAtHeightMetres`. Vertical FOV widens from `verticalFovDegreesAtRest` to `verticalFovDegreesAtTopSpeed` with speed and pulls back by `pullBackAtTopSpeedMetres`. Position follows on a spring (`positionSpringSeconds`); yaw lags the car by `yawLagSeconds`, never more than `maxYawLagDegrees`. If a wall or flyover pillar is between camera and car, the camera moves in, never closer than `collisionPushInMinDistanceMetres`.
- **Far chase (v1)** and **bumper (v1):** alternative views, cycled by tapping the camera icon in the pause menu (not during driving, to keep thumbs free).
- **Look back (v1):** hold the rear-view button (top-right) to look behind (useful in Shake the Tail).
- **Always on screen:** the player car, centred horizontally at `playerScreenPosition.verticalFractionFromTop` of the height, clear of both thumbs; police within `offscreenIndicators.policeIndicatorRangeMetres` but off screen show an edge arrow.

### 3.5 HUD (`hud.json`)
All HUD inside the safe area (notch and home indicator clear). Layout keys in `hud.json: layout`: timer top-centre, split vs best below it, camera warning and tutorial prompts upper-centre, points and chain top-right, heat and caught meter top-right (Shake the Tail), pause top-left, speedometer (mph, `speedReadoutPoints`) and the current UK speed-limit roundel bottom-centre between the thumbs, pedals bottom-right, steer zone left half. Minimum text size `minTextPoints`.
- **Over-limit cue:** when speed is above the enforcement tolerance (section 4.6), the speed ring turns striped amber, a "!" triangle appears and the limit sign pulses. Never colour alone (`overLimitState.colourOnlyCue` = false).

## 3b. First 60 seconds (`tutorial.json`)

The first launch skips all menus and drops the player into a Time Trial of section r1s1 (Charlie Brown's Roundabout to Crooked Billet) in the Nippy, unranked, with traffic at `firstRun.trafficDensityFactor` of normal and no Coin fines for tickets. A 3 s countdown runs with the Charlie Brown's Roundabout flyovers ahead. The first run never draws the van: it is locked to camera-van spot `r1s1_van1` (930 m; `tutorial.json: firstRun.mobileVanCandidateId`, which must equal the level file's `mobileVanRules.firstRunCandidateId`) so step 4 comes early. Replaying the tutorial from Settings uses the same spot.

| Step | Trigger | Prompt (upper-centre, max `promptMaxWords` words) | Highlight | Done when | Timeout |
|---|---|---|---|---|---|
| 1 gas | Countdown ends | "Hold to drive" | GAS pedal pulses | Speed > `steps[gas].doneValue` m/s | none |
| 2 steer | 2 s after step 1 done | "Drag to steer" | Left-half steer zone | Steer input above 0.5 for 0.5 s total | 15 s |
| 3 near miss | A traffic car within 60 m ahead | "Pass close for points" | Ring on the nearest traffic car | First near miss | 20 s |
| 4 camera | `playerCarriagewayCameraAheadWithinMetres`: the first camera that enforces the player's carriageway (`enforcesPlayerRoute` true: fixed, average-speed or mobile van) within `steps[camera].triggerValue` (300 m) of route distance ahead. On the first run this is the van `r1s1_van1`, so it fires at route distance 630 m. Cameras on the other carriageway (`r1s1_cam1`, `r1s1_cam2`) never trigger it | "Speed camera! Slow down to the limit" | Speed-limit roundel | Car passes the camera | none |
| 4b brake | Step 4 active and still over tolerance at 120 m from the camera | "Tap to brake" | BRAKE pedal | Brake pressed | none |

Rules:
- Any step whose action the player already did before its prompt completes silently (`anyStepAutoCompletesIfActionDoneBeforePrompt`).
- A "Skip" button (top-left, beside pause) ends the tutorial at once; the run continues normally. Tutorial completion is saved; it never shows again unless replayed from Settings.
- After the finish the results screen shows time, points, Coins and the medal, then a single "Next" button to the main menu. Steps 1 to 4 have all happened within roughly the first 45 s at normal driving speed (the first-run van `r1s1_van1` is 930 m from the start; its warning starts at 630 m, about 30 s in).
- Test: on the first run, step 4 starts on the tick the player's route distance reaches 630 m (± one tick), never earlier, and the van stands at `r1s1_van1` for any run seed.
- Later lessons fire once, at first use (`laterTeaching`): Shake the Tail, Clean Licence and the first x2 chain.

## 4. Rules

Format: **Given / When / Then.** Keys in brackets.

### 4.1 Driving and contact
**M2:** the driving model is replaced by section 12.1 (R-DRV-M2-*). R-DRV-1 and R-DRV-4 to R-DRV-7 still hold. In R-DRV-2 and R-DRV-3 "relative speed at impact" becomes the closing speed along the contact normal, and the crash result comes from the impulse (12.1.7), not from `crashSpeedRetainedFraction` / `crashSpinSeconds`.
- R-DRV-1. Given a car, when the player holds GAS from 0 m/s on flat road, then average acceleration to 27 m/s equals the car's `cars.json: accelMps2` (±5%) and speed never exceeds `topSpeedMps` (boost excepted).
- R-DRV-2. Given contact between the player and anything, when the relative speed at impact is ≤ `cars.json: contact.scrapeMaxRelativeSpeedMps`, then it is a **scrape**: no time penalty, chain broken, clean stretch broken.
- R-DRV-3. When relative speed is above the scrape limit and below `wreckMinRelativeSpeedMps`, then it is a **crash**: the car keeps `crashSpeedRetainedFraction` of its speed, spins for `crashSpinSeconds` (control returns after), Time Trial adds `scoring.json: penalties.crashTimePenaltySeconds`, chain and clean stretch broken.
- R-DRV-4. When relative speed is ≥ `wreckMinRelativeSpeedMps`, then it is a **wreck**: cartoon bounce and spin, after `wreckRespawnDelaySeconds` the car is placed on the nearest lane centre of its carriageway facing route direction at `wreckRespawnSpeedFraction` of its pre-impact speed; Time Trial adds `penalties.wreckTimePenaltySeconds`.
- R-DRV-5. Given the player's heading differs from the route direction by more than `world.json: wrongWay.headingErrorDegrees`, when that lasts `promptAfterSeconds`, then a "Wrong way" prompt shows; after `autoResetAfterSeconds` the car is reset (as R-DRV-4 placement, speed 0) and Time Trial adds `penalties.resetTimePenaltySeconds`.
- R-DRV-6. Given the car is below `world.json: stuck.maxSpeedMps` for `stuck.secondsBeforeResetOffer`, then a "Reset" button appears upper-centre; tapping it resets as R-DRV-5.
- R-DRV-7. Nobody is ever hurt: no injuries, no damage models on people, traffic drivers wave or honk (`traffic.json: reactions`).

### 4.2 Side roads (the 200 m rule)
- R-SIDE-1. Given any road or slip that leaves the route, when the player drives onto it, then it is drivable for `world.json: sideRoads.drivableLengthMetres` measured along its centreline from the route's edge line, then a solid natural block (one of `blockKinds`: roadworks, "Road closed" barrier, bollards) closes the full width.
- R-SIDE-2. If another junction comes before that distance, the block sits before that junction but never closer than `minDrivableLengthMetres`.
- R-SIDE-3. Scenery continues `sceneryBeyondBlockMetres` past the block; nothing beyond is drivable. No traffic is spawned on side roads (`trafficOnSideRoads` = false); parked cars may be (`traffic.json: parkedCarsOnSideRoads`).
- R-SIDE-4. A side road counts as part of the run (timer keeps going); the player turns round and rejoins. Pass/fail test: drive straight into each side road of r1s1 and hit the block at 200 m ±5 m.

### 4.3 Traffic (`traffic.json`)
- R-TRF-1. Density per lane-km by road class (`densityVehiclesPerLaneKm`); never more than `maxActiveVehicles` active.
- R-TRF-2. Vehicles spawn `spawnAheadMinMetres` to `spawnAheadMaxMetres` ahead (or `spawnBehindMetres` behind) and only where the player's view camera cannot see them; they despawn beyond `despawnBehindMetres` behind.
- R-TRF-3. Vehicle type is drawn from `mix` (London mix: many hatchbacks, vans, cabs). Buses spawn only on roads tagged as bus routes.
- R-TRF-4. Traffic drives at `laneSpeedFactorOfLimit[lane]` × the posted limit (lane 0 = left lane) ± `perVehicleSpeedJitterFraction`, keeps a `following.timeHeadwaySeconds` gap, obeys signals.
- R-TRF-5. Lane changes: chance `laneChange.chancePer10Seconds`, indicator on for `indicatorBeforeSeconds` before moving, needs `minGapAheadMetres`/`minGapBehindMetres`, and never moves into the player when the player is within `neverIntoPlayerWithinMetres` alongside.
- R-TRF-6. Traffic that is hit above `afterContact.trafficSpinsOnContactAboveMps` spins and recovers in `trafficRecoverSeconds`.
- R-TRF-7. All traffic randomness comes from the run's seeded generator (section 4.11).
- R-TRF-8. Each vehicle type's bounding box is `sizesMetres[type]` = [length, width, height] m (every `mix` type has one; e.g. hatchback 4.05 × 1.78 × 1.48, bus 10.9 × 2.55 × 4.4). Near misses, contact and following gaps use this box.
- R-TRF-9. Traffic speeds up towards its desired speed at most `following.accelMps2` (2.0 m/s², 0 to 50 mph in about 11 s) and slows at most `maxBrakeMps2`. Test: a car at 0 m/s with no leader on a 50 mph lane has speed 10.0 m/s ± (accelMps2 × one tick) after 5.0 s.
- R-TRF-10. During a lane change, the car's reported lane switches to the target lane when progress reaches `laneChange.laneOwnershipThreshold` (0.5 = halfway through `durationSeconds`).

### 4.4 Near misses and chains (`scoring.json`)
- R-NM-1. A **near miss** is counted when the player passes a traffic or police vehicle (their longitudinal overlap ends) with the smallest gap between bounding boxes during the overlap ≤ `nearMiss.maxGapMetres`, no contact with that vehicle during the overlap, and player speed ≥ `nearMiss.minPlayerSpeedMps`. One near miss per vehicle per pass.
- R-NM-2. Points = `basePoints` × closeness × speed × type, where closeness goes linearly from `closenessFactorAtMaxGap` at `maxGapMetres` to `closenessFactorAtMinGap` at `minGapMetres` (clamped), speed = player speed / `speedFactorReferenceMps` clamped to [1, `speedFactorMax`], type = `policeCarMultiplier` for police, `busOrLorryMultiplier` for buses and lorries, else 1. Then × the chain multiplier. Rounded down.
- R-NM-3. **Chain:** each near miss within `chain.windowSeconds` of the previous one adds 1 to the chain. Multiplier = 1 + `multiplierStep` × (chain − 1), capped at `multiplierMax`. The chain breaks on any contact, a ticket, window expiry or a reset (`chain.breaksOn`).
- Example test: chain of 5 → multiplier 2.0; near miss at 0.6 m gap, 33 m/s, hatchback → 50 × 1.5 × 1.5 × 1 × 2.0 = 225.

### 4.5 Other points (`scoring.json`)
- R-PTS-1. Distance: `distancePointsPerMetre` per metre driven along the route direction (reversing and side roads score nothing).
- R-PTS-2. **Speed bonus** (Time Trial and Shake the Tail only, `speedBonus.modes`): `pointsPerSecond` for each second above `thresholdMps` (70 mph).
- R-PTS-3. **Clean stretch:** every `cleanStretch.lengthMetres` driven along the route with no contact gives `cleanStretch.points`. Contact restarts the current stretch from 0.
- R-PTS-4. Finishing a section gives `sectionFinishPoints`.
- Mode-specific points: section 4.8.

### 4.6 Road cameras and offences (`enforcement.json`, positions in `data/levels`)
**Speeding tolerance (all speed checks):** an offence happens only when speed in mph > limit × (1 + `speedTolerance.percentOfLimit`/100) + `speedTolerance.plusMph`. Example: limit 50 → offence above 57 mph; 56.9 mph is legal.

**Warning:** every camera on the player's carriageway shows a HUD warning icon with distance from `warning.hudWarningDistanceMetres` and beeps at `warning.beepAtDistancesMetres`. Real cameras in the UK are signed and yellow; ours are too.

**Where cameras come from** (`enforcement.json: cameraSources`; every camera record in `data/levels` has `source` and `illustrative`):
- **Fixed and average-speed cameras: `source: osm`.** Real positions from OpenStreetMap (`highway=speed_camera` nodes, `enforcement` relations), as in T-001.
- **Red-light, bus-lane and box-junction cameras: `source: design`, `illustrative: true`.** There is no usable official camera-location dataset (docs/SECURITY.md verdict 11). The designer places each one at a **real anchor feature** on the route: a signal stop line, a bus lane or a yellow box. Anchors come from OSM or, optionally, from the TfL open-data layers (TfL Traffic Signals, TfL Bus Lanes, TfL Yellow Box Junctions). A real anchor does not mean a real camera is there. If the map-data task cannot find a camera's anchor in OSM or TfL data, the camera is **dropped**, never moved to an invented spot. Slots per section: `cameras[]` entries with `anchor` in the level files.
- **TfL layers are optional.** If used: each layer stays in its own file, never merged into OSM features; credits on splash and in About exactly as docs/SECURITY.md rule 5 (`Powered by TfL Open Data` + OS/Geomni + OGL lines); source, layer URL and extract date in `docs/CREDITS.md`; the API key (if any) is never committed and agents never read it. If the TfL layers are not used, anchors come from OSM only.
- **About screen** always shows `enforcement.json: cameraSources.aboutScreenNote` ("Camera positions are illustrative and may not match real enforcement cameras."). The game never uses device location and never presents itself as a real camera guide.
- **Mobile camera vans: `source: design`, `illustrative: true`, level `type: mobileSpeed`.** Placed from the van seed (`mobileVan.vanSeedSource`, 4.11) among design candidate spots (`mobileVanCandidates` in the level section) chosen from road geometry only. `mobileVan.modes` lists `cleanLicence` and `timeTrial`: Clean Licence on every section; Time Trial only on the sections in `enforcement.json: mobileVan.timeTrialSections` (r1s1, D-P08), every other Time Trial section has no van (`mobileVan._modesNote`). Shake the Tail and Free Roam have no vans. Details in 4.6.1.

| Camera type | Placement (data) | Detects | Offence rule (testable) | Scope |
|---|---|---|---|---|
| **Fixed speed** | `source: osm`. OSM `highway=speed_camera` node, trigger line across all lanes of the carriageway it faces | Player speed at the moment the car's front crosses the trigger line | Speed over tolerance at the line → flash (`fixedSpeed.flashSeconds`) + ticket. Max `maxTicketsPerPass` per pass. | **slice** |
| **Average speed** | `source: osm`. Entry and exit gantries from OSM `type=enforcement, enforcement=average_speed` relations, plus roadworks zones | Route distance between gantry lines ÷ time between crossing them | Average over tolerance at the exit gantry → ticket (one per zone). HUD shows the running average inside the zone. | v1 |
| **Red light** | `source: design`, illustrative. At a real signal stop line (OSM or TfL Traffic Signals) named in the slot's `anchor` | Signal state when the car's front crosses the stop line | Signal red for more than `redLight.graceAfterRedSeconds` and car speed > `ignoreBelowSpeedMps` → flash + ticket. Amber is never an offence. | v1 |
| **Bus lane** | `source: design`, illustrative. On a real bus lane (OSM `lanes:bus`/`busway`, or TfL Bus Lanes) named in `anchor`; hours from OSM `bus:lanes:conditional` or the TfL layer, else `busLane.defaultOperatingHours` | Car centre inside an active bus lane within `cameraCoverageMetres` of the camera | In the lane for ≥ `minSecondsInLane` **and** ≥ `minMetresInLane` → ticket. Crossing the lane to turn is legal. The game clock (`world.json: gameClock`) decides if a lane is active. | v1 |
| **Box junction** | `source: design`, illustrative. On a real yellow box (TfL Yellow Box Junctions or OSM) named in `anchor` | Car centre inside the box while speed < `boxJunction.stoppedSpeedMps` | Stopped inside for ≥ `minStoppedSeconds` → ticket. | v1 |
| **Mobile camera van** | `source: design`, illustrative. Clean Licence: `mobileVan.vansPerSection` vans; Time Trial on `timeTrialSections`: `timeTrialVansPerSection` van. Drawn from the section's `mobileVanCandidates` (laybys, verges, side-road mouths), ≥ `minSpacingMetres` apart, ≥ `minDistanceFromStartMetres` from the start (4.6.1) | Player speed while the player's route distance is within `detectionRangeMetres` before the van, on the van's carriageway, with line of sight | Over tolerance in range → offence (one per pass). | **slice** (r1s1 Time Trial, one van); v1 (Clean Licence) |
| **Temporary roadworks** | Clean Licence only: chance `roadworks.chancePerSection` per section; zone `zoneLengthMinMetres` to `zoneLengthMaxMetres`, limit reduced by `limitReductionMph` (not below `minimumLimitMph`), signs at `signsBeforeZoneMetres`, average-speed cameras across the zone | As average speed | As average speed, using the temporary limit. | v1 |
| **Police sighting** | Marked and unmarked police cars in traffic (`police.json: cleanLicence`) | Player speed while within `sightingRangeMetres` of a police car with line of sight | Over tolerance → offence (Clean Licence only). | v1 |

**What a ticket does** depends on the mode (`enforcement.json: ticketEffectByMode`):
- Time Trial: + `timePenaltySeconds`, Coin fine `coinFine` from this run's payout (never below 0), chain broken.
- Shake the Tail: Coin fine, chain broken, + notoriety (`police.json: notoriety.perTicket`).
- Clean Licence: the run ends at once (offence screen names the offence and shows a replay of the moment).
- Free Roam: flash only, counted on the pause screen; no fine.
- No penalty ever removes an owned car or item (BRIEF §5).

Camera direction: each camera enforces only the carriageway it faces. Where OSM has no direction, the level file marks `facing: unknown` and the camera is assumed to enforce the route direction until the map-data task verifies it. A camera with `enforcesPlayerRoute: false` sits on the opposite carriageway, flashes AI traffic only, never warns, flashes or tickets the player, and is not a tutorial step 4 camera. On r1s1 both real fixed cameras (`r1s1_cam1`, `r1s1_cam2`) are of this kind: T-021 verified they stand on the eastbound carriageway (D-P08).

#### 4.6.1 Mobile camera van (`enforcement.json: mobileVan`, spots in `data/levels` `mobileVanCandidates`)
- **What it looks like:** a parked, clearly marked mobile speed-camera van: our `deliveryVan` body (`traffic.json: sizesMetres.deliveryVan`), high roof, in the fictional police force's livery (Capital Patrol placeholder, 4.7) or a generic livery with the words "SPEED CHECK" on the sides and rear and our own camera icon (the HUD camera icon, not a road-sign pictogram). Camera housing in the rear window, a small roof mast. No real partnership, council, Met or TfL name, logo or mark, and no copy of a real enforcement van's layout (SECURITY rules 7, 15). Art: art-audio; security-compliance checks the livery.
- **Where:** in every placement the camera is the rear window, looking back at approaching traffic on the carriageway it enforces. Never on a pole, gantry or fixed-camera housing, never in a lane. It is solid: hitting it is normal contact (4.1).
  - **Verge (and layby):** parked on the left verge (van centre `verge.lateralOffsetOutsideEdgeLineMetres` outside the left edge line), facing the direction of travel, so the rear camera looks back along the carriageway.
  - **Side-road mouth (`r1s1_van4`):** the van has driven nose-first into the side road (the service road, `sideRoadOsmWay` in the level file) and parked on that road's left edge, its front bumper `sideRoadMouth.noseIntoSideRoadMetres` (10 m) in from the main road's edge line, measured along the side road centreline. Its body is turned `sideRoadMouth.bodyAngleFromSideRoadAxisDegrees` (30°) from the side road's axis, towards the approaching westbound traffic, so the rear window looks out across the mouth and back along the main carriageway. This is what the level file's "facing the main carriageway at 30 degrees" means: the camera (rear) faces the main carriageway, the nose points into the service road. The service road lane stays clear. Detection still uses route distance and the line-of-sight ray from the van's rear (below), exactly as for verge vans. Test: van4's rear-window point has a clear line of sight to a car on the westbound lanes at d = atM − 100 with no traffic between.
- **Which spot:** the section's `mobileVanCandidates` are fixed design spots chosen from road geometry only (method recorded in the level file `mobileVanRules.method`; never from police, TfL, council or safety-camera-partnership lists, FOI files or commercial camera databases). At run start a separate generator seeded with the van seed XOR `placementSeedSalt` picks the spot(s) (`mobileVanRules.pickRule`). In Time Trial the van has its own per-run seed (`vanSeedSource`), so the spot changes each run while traffic, seeded by `trafficSeed`, stays the same; in Clean Licence it comes from the run seed. The seed is saved with the run result and ghost. The first-launch tutorial run always uses `firstRunCandidateId` (`r1s1_van1`; `tutorial.json: firstRun.mobileVanCandidateId`).
- **r1s1 candidates:** `r1s1_van1` 930 m (verge), `r1s1_van2` 2250 m (verge), `r1s1_van3` 3450 m (verge), `r1s1_van4` 4962 m (service-road mouth); all westbound, left side, 50 mph. Metres are route distance from the start line on `data/routes/r1s1.route.json` (WGS84, 5289.78 m; T-037).
- **How it warns:** exactly like a fixed camera (`warnsLikeFixedCamera`): HUD camera icon with distance from `warning.hudWarningDistanceMetres` (300 m) and beeps at `beepAtDistancesMetres` (300 m, 150 m). Tutorial step 4 fires on it.
- **Limit and tolerance:** the van's `limitMph` is the posted OSM limit at its spot (50 mph for every r1s1 candidate). Offence when speed > limit × 1.10 + 2 mph (`speedTolerance`): above 57 mph at 50; 56.9 mph is legal.
- **Detection (testable):** each tick, if the player's route distance d satisfies `atM − detectionRangeMetres ≤ d ≤ atM` (zone `detectionZoneFromM`..`detectionZoneToM` in the data), the player is on the van's carriageway, and a ray from `lineOfSightFromHeightMetres` above the van's rear to `lineOfSightToHeightMetres` above the player's car centre hits no building, terrain, deck or vehicle taller than `lineOfSightBlockedByVehiclesTallerThanMetres` (2.0 m: buses, lorries, delivery vans block it), then speed over tolerance → offence. At most `maxTicketsPerPass` (1) per van per pass. Tests: 58 mph at d = atM − 100 with clear sight → 1 ticket; 56 mph through the whole zone → 0; 58 mph at d = atM − 151 only → 0; a bus between van and player for the whole zone → 0.
- **Legal pass vs unseen pass (T-038, D-42, all modes):** a pass is **legal** only if the player's speed is at or under the offence threshold (limit × 1.10 + 2 mph) on every tick their route distance is inside the zone `atM − detectionRangeMetres ≤ d ≤ atM`, whatever the line of sight. Line of sight decides only whether an offence is recorded, never whether a pass is legal. So when the player is over the threshold on at least one zone tick but sight is blocked on every such tick, the pass is **unseen**: no flash, no ticket, no offence (the Clean Licence run continues), and also no `cameraPassedLegally` event, no `cameraPassedLegallyPoints`, no "legal pass" feel cue, no `spottedVanPoints` for that van and no +1 to the `spots` challenge counter. The pass ends on the first tick the player is on the van's carriageway with d ≥ `atM` after a tick with d < `atM`; that tick's detection runs first (D-43). Leaving the carriageway does not end the pass by itself: after a detour beside the van, it ends when the player is back on the carriageway at or past the van. A ticket can come earlier in the zone, but the pass still ends only at the van. Each pass ends at most once: reversing back over the line and driving past again does not end it a second time, unless the van was more than `warning.hudWarningDistanceMetres` (300 m) ahead again, which starts a new pass. Tutorial step 4 completes when a pass ends, whatever the outcome (legal, ticketed or unseen), so it can never stall. Fixed cameras have no sight rule, so for them legal = under threshold at the trigger line, as before. Tests: 58 mph through the whole zone with a bus blocking sight on every tick → 0 tickets, 0 `cameraPassedLegally`, Clean Licence score has no `cameraPassedLegallyPoints` for that van, run not ended; 56 mph through the whole zone with the same bus → 1 `cameraPassedLegally`; 58 mph only on ticks where sight is blocked and 56 mph on the clear ticks → 0 tickets, 0 `cameraPassedLegally`.
- **What the offence does:** `ticketEffectByMode` like any camera (Time Trial: +10 s (D-46), 100 Coin fine except on the first run; Clean Licence: run ends). Feel: the "Camera flash (ticket)" row in section 8, with the flash bloom at the van's rear window.
- **Copy:** no text says or suggests a real camera or a real enforcement site is at that place; the About note (`aboutScreenNote`) covers vans; no store or marketing claim about A406 camera positions.

### 4.7 Police (`police.json`)
Tone: chase, box in, roadblocks. No weapons, spikes, ramming, arrests or officers on foot. "Caught" is a cheerful end screen ("Pulled over! Good chase."). The force is fictional, inspired by London police (blue and yellow chequered look, light bars, sirens) with its own name, crest and livery; never the Metropolitan Police's name, crest, logo or exact livery. Working placeholder name: **Capital Patrol** (art-audio and security-compliance own the final name and design; the user approves it).

- R-POL-1. **Pursuit start:** `pursuitStartDelaySeconds` after GO, the first marked car joins from `firstCarSpawnBehindMetres` behind. Police spawn only out of view and at least `spawnMinDistanceFromPlayerMetres` away.
- R-POL-2. **Notoriety and heat:** notoriety rises by `notoriety.perSecondInPursuit` per second while a pursuit is active, plus `perTicket`, `perContactWithPolice`, `perNearMissOnPolice`, `perRedLightRun`. Heat = the highest level whose `heatThresholds` value notoriety has reached (index 0 = heat 1). Heat never goes down during a pursuit.
- R-POL-3. **Heat levels** (`heatLevels[]`): number of marked and unmarked cars active, roadblocks and spacing, helicopter, line-of-sight range, escape cool-down and police top speed (× the player's current car top speed). Behaviour by heat:
  | Heat | Cars | Tactics (`tactics`) | Extras |
  |---|---|---|---|
  | 1 | 1 marked | follow; pull alongside | Siren, lights |
  | 2 | 2 marked | + box from the side | |
  | 3 | 3 marked | + box from the front (gets ahead and brakes gently) | |
  | 4 | 3 marked + 1 unmarked | + rolling block across lanes | Roadblocks every `roadblockSpacingMetres` |
  | 5 | 4 marked + 1 unmarked | as heat 4 | Roadblocks closer; spotter helicopter (v1) |
- R-POL-4. **Non-violent contact:** police steer to avoid touching the player above `contact.maxPoliceContactRelativeSpeedMps`; contact with a police car never spins the player (`policeContactNeverSpinsPlayer`).
- R-POL-5. **Roadblocks:** placed across the carriageway `roadblock.warningDistanceMetres` after a warning icon, always with `gapCount` gap at least `minGapMetres` wide, never on slip roads. Hitting a roadblock is a normal crash.
- R-POL-6. **Line of sight (LOS):** a police car sees the player if the distance is ≤ the heat's `lineOfSightRangeMetres` and a ray from the police car's roof to the player's roof hits no building, terrain, bridge deck or tunnel wall. The helicopter (heat 5) sees the player within `helicopter.lineOfSightRangeMetres` unless the player is under cover (`coverBreaksSight`: tunnel, underpass, under a flyover, under a bridge). London's flyovers become hiding spots.
- R-POL-7. **Escape:** when no police unit has LOS, the cool-down meter fills; it empties instantly when any unit regains LOS. Full after the heat's `escapeCooldownSeconds` → **Escaped!**: all chasers drive off, escape bonus (section 4.8), then `afterEscape.calmSeconds` of calm, then a new pursuit starts at the escaped heat (`nextPursuitStartHeat`). So longer survival = higher heat and score.
- R-POL-8. **Caught:** the caught meter fills while player speed < `caught.maxPlayerSpeedMps` and at least one police car is within `caught.policeRadiusMetres`; it drains over `meterDrainSecondsWhenFree` otherwise. Full after `secondsToCatch` (3 s, BRIEF §4) → caught, run ends.
- R-POL-9. **Continue (rewarded ad hook):** once per run (`continueAfterCaught.maxPerRun`) the player may continue: heat drops by `heatDrop` (min `minHeat`), police respawn `respawnPoliceBehindMetres` behind.
- R-POL-10. **Unmarked cars** look like ordinary traffic; within `unmarkedTell.revealDistanceMetres` they show tells (hidden grille lights blink, two occupants, roof aerial).

### 4.8 Modes

**Time Trial (slice)** (`modes.json: timeTrial`)
- Start: `countdown.seconds` countdown, inputs ignored until GO. Timer starts at GO and stops when the car's front crosses the finish line.
- Final time = driven time + all time penalties. Rank on final time.
- Ends on: finish line (completed), time cap reached (`medals.timeTrial[section].timeCap`, result "Out of time", points and Coins still paid, no medal), or quit (nothing paid).
- **Ranked toggle** (default on, `rankedToggleDefaultOn`): ranked runs use equal tuning (`cars.json: rankedTuning`) and post to Game Center; unranked runs use the car's own stats and upgrades and only update personal bests. Cars with `rankedAllowed` = false (cab, bus) cannot be ranked.
- Traffic uses the section's fixed `trafficSeed`, so every player and every ghost faces the same traffic pattern.
- Ghost (v1): best run of this section in the same ranked/unranked setting, `ghost.opacity`, no collision.
- Splits at section checkpoints show + or − against the personal best (v1).

**Shake the Tail (police escape, v1)** (`modes.json: shakeTheTail`, display name in `modes.json: modeNames.shakeTheTail`). The shipped game never uses "Lose Them" or its variants; "Out of Sight" is not used as a name (fine as gameplay text, e.g. "Get out of sight").
- Drive a full route (sections join seamlessly). Police rules in 4.7.
- Points: base points (4.4, 4.5) + `scoring.json: shakeTheTail.survivalPointsPerSecondPerHeat` × heat per second in pursuit + `lineOfSightBreakPoints` each time all units lose sight (at most every `lineOfSightBreakMinIntervalSeconds`) + `escapeBonusPerHeat` × heat on each escape.
- Ends on: caught, reaching the route end ("Made it!": `routeCompleteBonus` + `routeCompleteBonusPerHeat` × heat), or quit.

**Clean Licence (v1)** (`modes.json: cleanLicence`)
- Drive one section obeying every rule. Any offence in `offences` ends the run instantly.
- No speed bonus, no boost. Distance scores `cleanLicence.distancePointsPerMetre` instead of the normal rate.
- Bonuses: `cameraPassedLegallyPoints` per camera passed legally (legal as defined in 4.6.1: under the threshold on every zone tick; an unseen speeding pass behind a tall vehicle earns nothing), `redLightRespectedPoints` per red light stopped at, `boxJunctionClearPoints`, `busLaneAvoidedPoints` per active bus lane passed without entering, and **spotting**: passing within `spotRangeMetres` of a mobile van (`spottedVanPoints`) or an unmarked police car (`spottedUnmarkedPoints`) while legal.
- Surprises from the run seed: mobile vans, unmarked cars, roadworks zones (4.6).
- Medals: section 5.

**Free Roam (v1)** (`modes.json: freeRoam`)
- Pick any unlocked route; all its unlocked sections are joined. No timer, no police, no fines; camera flashes still happen and are counted. Near misses and distance still pay Coins and XP. Pause menu: teleport to any section start of the route.

**Drive Together (later, design only)**
- Game Center real-time match, 2 to 4 friends via invite (no own servers).
- **Race:** same section, same host seed (`modes.json: seeds.driveTogether`), equal tuning, staggered grid on the section start; player-to-player contact is soft (push, never spin). Ghost-style fallback if a player lags.
- **Cruise:** Free Roam together on one route; cameras flash for everyone; optional "convoy" points for driving within 30 m of each other (number to add to tuning when built).
- Requires the deterministic simulation already in the plan (`world.json: simulation.fixedTickHz`, seeded generators). Unlock level in `progression.json: modeUnlocks.driveTogether`.

### 4.9 Boost (v1) (`boost.json`)
- Meter 0 to `meterMax`, starts at `meterStart`. Fills `fillPerNearMiss` per near miss, `fillPerSecondAboveSpeedBonus` per second above the speed-bonus threshold, `fillPerEscape` per escape.
- Usable when the meter is ≥ `activationMinMeter`: for `durationSeconds`, top speed × `topSpeedMultiplier`, acceleration × `accelMultiplier`. Not in Clean Licence (`modes`).

### 4.10 Unlocks (`progression.json`)
- Modes unlock at XP levels (`modeUnlocks`). Sections unlock at a level and, where listed, after finishing the previous section in any mode (`sectionUnlocks`). A full-route run unlocks after every section of that route has been finished once (`fullRouteRun`).

### 4.11 Randomness and seeds (`modes.json: seeds`)
Every random draw in a run (traffic spawns and types, lane changes, signal offsets, police spawn choices, roadworks placement) comes from one seeded generator created at run start from the source below. Van placement uses its own generator seeded with the van seed (`enforcement.json: mobileVan.vanSeedSource`; in Time Trial a per-run seed, never `trafficSeed`) XOR `enforcement.json: mobileVan.placementSeedSalt` (4.6.1), so adding or removing vans never changes traffic. Run seed source:
| What | Seed source |
|---|---|
| Time Trial | `modes.json: seeds.trafficSeedBySection` for the section (fixed, same for everyone); always equal to the section's `trafficSeed` in `data/levels` |
| Shake the Tail, Clean Licence, Free Roam | A `UInt64` from `SystemRandomNumberGenerator` at run start, stored with the run record |
| Daily / weekly challenge pick | FNV-1a 64 of `daily-yyyy-MM-dd` / `weekly-yyyy-Www` (UTC) |
| Drive Together | Host's run seed, sent to all players |
Test: same seed + same recorded inputs at the fixed tick = identical final state.

## 5. Win, lose, scoring

| Mode | Win / complete | Lose / end | Result shown | Leaderboard metric |
|---|---|---|---|---|
| Time Trial | Cross the finish line | Time cap ("Out of time"), quit | Final time, penalties list, points, Coins, medal | Final time, ms, lower is better (ranked only) |
| Shake the Tail | Reach route end | Caught, quit | Points, max heat, escapes, survival time | Points (ranked only), one board per route |
| Clean Licence | Finish the section clean | Any offence, quit | Distance, time, points, offence replay | Points (ranked only) |
| Free Roam | none | quit | Distance, near misses, flashes | none |

**Medals** (bronze, silver, gold per section and mode; `modes.json: medals`):
- **M2 (D-46, replaces the next bullet's formula and its "never needs speeding" rule for Time Trial):** medal = limitTime / `timeTrialFormula.<medal>PaceFactor` + `startAllowanceSeconds` + `perPlayerCameraAllowanceSeconds` × player-enforcing cameras, rounded up to 5 s; cap = max(bronze × 1.4, limitTime × 1.3). r1s1: gold 165, silver 185, bronze 215, cap 320. A driver at exactly the limit (about 245 to 265 s) finishes with no medal and never runs out of time. Clean Licence keeps the legal medals below.
- (Superseded by D-46 for Time Trial) Time Trial: final time ≤ `medals.timeTrial[section].gold/silver/bronze`. Values come from `timeTrialFormula`: limitTime (defined under Clean Licence below) × 1.05 gold, × 1.11 silver, × 1.27 bronze, each rounded up to the next 5 s; time cap = bronze × 1.4, rounded up the same way. r1s1 (limitTime 242.6 s): gold 255 s, silver 270 s, bronze 310 s, cap 435 s. **Rule: gold is always above limitTime, and the best legal simulated run on the pinned r1s1 seed (251.65 s) beats it, so breaking the speed limit is never needed for a medal.** Intent on r1s1: a careful clean run earns bronze, a quick clean run silver, gold needs a very good run. Sections with unverified lengths or limits use the lowest limit observed on the route; re-derive them once verified.
- Shake the Tail: points ≥ `medals.shakeTheTailScore.*`.
- Clean Licence: bronze = finish clean; silver = clean and time ≤ `silverMaxTimeFactorOfLimitTime` × limitTime; gold = clean and time ≤ `goldMaxTimeFactorOfLimitTime` × limitTime, where limitTime = the time to drive the section at exactly each posted limit (computed from level data).
- Getting a higher medal also awards the lower ones not yet held (`economy.json: medalRewardsAreCumulative`).

**Coins and XP per run:** Coins = floor(points × `economy.json: runPayout.coinsPerPoint`) + `finishCoinBonus` (only if finished) − fines (never below 0). XP = floor(points × `progression.json: xp.xpPerPoint`) + `xpForFinishingSection` if finished. Quitting from the pause menu pays nothing. Target: a typical 2 to 3 minute run pays about `runPayout.targetCoinsPerTypicalRun` Coins (600). Worked example, clean r1s1 run: about 2,000 points × 0.1 = 200, + 400 finish bonus = about 600.

**Physically possible times** (`modes.json: saveLimits`): each section and full route has `minPhysicalSeconds`, the time below which no run is possible even in the fastest car, fully upgraded, boosting the whole way (`saveLimits.formula`: floor(length × `lengthSafetyFactor` / `speedCeilingMps`); r1s1 = 38 s against a 255 s gold). A saved best time that is not finite or is below its section's value is removed on load (that section shows no best) and reported as repaired with a neutral message; a finished run below it never becomes a best. The minimum is per section, never one global value. Tests: a saved r1s1 best of 37.9 s is removed; 38.0 s is kept; a section missing from the table fails tuning load.

**Leaderboards** (`modes.json: leaderboards`): Time Trial and Clean Licence one per section, plus full-route boards for r1 and r2 (r3 and r4 are single-section); Shake the Tail one per route (it always drives a full route); one weekly featured board (`events.json: weeklyFeaturedBoard`). Ranked runs only, all with equal tuning (`rankedUsesEqualTuning`), so Coins can never buy a leaderboard advantage. Board ids, challenge flags and Game Center set-up: `docs/GROWTH.md` 1.2.

### 5.1 Competitive switch (13+ build and the route back to 9+)
One build-time flag, `competitiveFeaturesEnabled` (no remote config, no server, no player setting; contract owned by technical-architect). Final rules: decision D-P03 and docs/SECURITY.md §4a. Behaviour per state is data in `modes.json: competitiveSwitch.whenTrue / whenFalse`.

| Feature | On: 13+ build (ships first) | Off: 9+ build |
|---|---|---|
| Ranked toggle | Shown, default on (4.8) | Hidden; every run is unranked |
| Game Center leaderboards (section, route, weekly featured) | On: ranked runs submit, boards viewable | Off: no submit, no board UI, no "board" copy |
| Game Center challenges | On | Off |
| Drive Together Race (later) | On | Off |
| Drive Together Cruise (later) | On | Off (it is also a significant change, SECURITY §5 item 2) |
| Events with `competeEntry: true` | Shown | Not shown at all: that week has no event card and no In-App Event |
| Daily/weekly Goals (6.4) | On by default, called "Goals" | On by default, called "Goals" (same) |
| Ranking, comparison or friend times on Goals, medals or bests | None on Goals; friends' times only on leaderboard screens and results | None anywhere |
| Share buttons (results, medals, bests, Goals) | Allowed | None |
| Ghosts | Own best run; friend ghosts are `later` | Own best run only, never a friend's |
| Personal bests, own ghost, medals, achievements, 7-day calendar, events with `competeEntry: false`, all other modes | On | On |

- **Goals, both builds:** the in-game daily and weekly items are always shown to the player as **Goals** ("Daily Goals", "Weekly Goal", "Goal complete"; `challenges.json: displayLabels`). Game Center's own "challenges" are a different, 13+-only feature, so one name avoids confusion and keeps the two builds identical here. Internal ids keep the word `challenge`.
- **Rewards from own result only:** every Goal, weekly and event reward is a fixed amount shown in advance and paid when the player's own result reaches a fixed threshold (`economy.json: challenges`, `events.json: reward.condition`). No reward ever depends on rank, position or other players (`modes.json: leaderboards.weeklyFeatured.rewardsByRank: false`).
- **Words:** the 9+ build shows no player-facing string containing a word from `whenFalse.forbiddenPlayerFacingWords` (Challenge, Compete, Competition, Leaderboard, Board, Rank, Ranked, Race and plurals). QA test: search every player-facing string in the 9+ build, case-insensitive, whole words, expect zero hits.
- **Test:** QA runs the full smoke test in both states. 13+: ranked Time Trial finish submits one score to the section board. 9+: no Game Center leaderboard or challenge call is made in a full session (log check), the main menu, results and Goals screens show no ranked toggle, board, share or friend element, and the week-0 launch event card is absent.
- Turning the switch off after launch is an age-rating change and a significant change (docs/SECURITY.md §5); the Contests questionnaire answer is redone ("None") before a 9+ submission.

## 6. Progression and levels

### 6.1 Routes and sections (`data/levels/routes.json`)
All routes are 1:1 and split into **sections** of roughly 2 to 4 km that take about 2 to 3 minutes at game speed; sections chain seamlessly into a full-route run (D-02).

| Route | Direction | Sections (id: name, est. length) | Unlock | Scope |
|---|---|---|---|---|
| r1 A406 North Circular | Westbound | r1s1: Charlie Brown's Roundabout to Crooked Billet (≈5.3 km; 5289.78 m on the WGS84 route file, T-037; T-021's 5273 m was spherical haversine) · r1s2: Crooked Billet to Great Cambridge Road (A10) (≈4.0 km) | Start; r1s2 after finishing r1s1 | r1s1 **slice**, r1s2 v1 |
| r4 M11 Loughton | Southbound | r4s1: J5 on-slip to J4 (≈6.3 km, 70 mph) | Level 4 | v1 |
| r2 A12 | Westbound then southbound | r2s1: Redbridge to Green Man (≈2.3 km) · r2s2: Green Man to Hackney Wick, M11 Link Road (≈3.6 km) · r2s3: Hackney Wick to the Mile End exit at Bow (≈3.3 km) | Level 6, then in order | v1 |
| r3 A13 | Eastbound | r3s1: Canning Town to the A406 at Beckton (≈5.3 km) | Level 9 | v1 |

Notes:
- "Enfield" in the brief: the A406 does not enter Enfield town; r1 ends at the Great Cambridge Road Roundabout (A10), inside the London Borough of Enfield.
- **M11 J5 finding:** OSM shows J5 has south-facing slips only (northbound exit, southbound entrance). Southbound J5 to J4 is drivable, starting on the southbound on-slip from the A1168 Chigwell Lane roundabout; northbound from J5 is impossible as a start. r4 is therefore southbound and ends at J4, where r1 begins (evidence in `data/levels/r4_m11_southbound.json`).
- Lengths, start/finish points, camera directions and limit change points are estimates until the map-data task checks them in OSM (`verified` fields).

### 6.2 Difficulty curve targets
| Content | Expected medal rate (players who finish) |
|---|---|
| r1s1 Time Trial, first try (tutorial) | 95% finish; 60% bronze or better |
| Any Time Trial, 5th attempt | 70% silver or better, 15% gold |
| Shake the Tail first run | Average survival 90 s; 50% reach heat 3 |
| Clean Licence first run | 40% finish clean |
The balancer checks these with playtest data and edits `modes.json: medals`.

### 6.3 Cars (`cars.json`; all fictional, no real makes, models, badges or distinctive grilles)
| Car | Class | Tier | Cost (Coins) | Level | Notes |
|---|---|---|---|---|---|
| Nippy | Small hatchback | starter | free | 1 | **Slice car** |
| Saunter | Saloon | starter | free | 1 | |
| Errand | Small van | starter | free | 1 | |
| Longbox | Estate | 1 | `priceCoins` | 2 | First buy, about 30 min of play |
| Bramble | Compact SUV | 1 | | 3 | |
| Zing | Hot hatch | 1 | | 4 | |
| Courier | Large van | 1 | | 4 | Slow, heavy, fun |
| Hackney | London-style black cab (special) | special | | 5 | Tight turning circle; not ranked |
| Regent | Sports saloon | 2 | | 6 | |
| Trekker | Large SUV | 2 | | 7 | |
| Decker | Double-decker bus (special) | special | | 8 | Very slow, huge; not ranked |
| Fizz | Tuned hot hatch | 2 | | 9 | |
| Hum | Electric hatch | 2 | | 10 | Fastest launch for its tier |
| Arrowhead | Sports coupé | 3 | | 12 | |
| Nightjar | Sports car | 3 | | 15 | Top speed car |
Names are working names; security-compliance checks names and designs, the user approves designs. Car-purchase rule: the player needs both the level and the Coins.

**Upgrades:** engine, handling, brakes, tyres, 5 levels each (`cars.json: upgrades`). Effects per level in `perLevelEffect`; cost of level n = `baseCostByLevel[n-1]` × `tierCostMultiplier[tier]`. Upgrades never apply in ranked runs.

### 6.4 Goals (internal id: challenges) and stats (`challenges.json`)
3 daily and 1 weekly, drawn by seed (4.11) from pools filtered to what the player has unlocked (rule in `_rule`). An active event may pin a challenge (`events.json: pinnedWeeklyChallenge`, `pinnedDailyChallenge`). Progress counts across runs; rewards in `economy.json: challenges` (fixed, for the player's own progress only). Example: "Get 10 near misses on the A406". The player sees them as **Goals** in both builds (`challenges.json: displayLabels`); they are on by default with the competitive switch on or off and never show a rank, comparison, share button or friend ghost (5.1, `challenges.json: competitiveSwitchRule`).

**Stats** (`challenges.json: stats`): the lifetime counters every challenge and achievement reads. Each has a type and an exact counting rule there. Added in T-007 for docs/GROWTH.md:
- `routesFinished`: number of distinct routes with at least one section finished in any mode (0 to 4 in v1).
- `metresDrivenByCar[carId]`: the odometer (`metresDriven`) split by the car being driven; the sum over cars equals `metresDriven`.
Also defined: `medalsBySectionAndMode`, `calendarDaysClaimed`. Test: drive 1,000 m in the Nippy then 500 m in the Errand → `metresDriven` = 1,500, `metresDrivenByCar[nippy]` = 1,000, `[errand]` = 500 (±1 m).

### 6.5 Achievements (`achievements.json`)
24 achievements, 680 points, matching docs/GROWTH.md 1.3 (names, descriptions and points owned by growth-liveops). Every trigger is a stat in `challenges.json: stats` with a `threshold`, or a medal/calendar condition, so QA can test each. They work signed out (stored locally, reported on sign-in) and stay on when the competitive switch is off. Name and id changes decided in D-P03 (section 11) reach `achievements.json` in a later pass.

### 6.6 Shops along the routes (spin-offs) (`data/levels`)
User decision: **every** shop on a route, chain or independent (including pubs, cafés, takeaways, petrol stations, car dealers and retail parks), is a **spin-off**: the real building, shopfront layout, shop type and colour family, so a local recognises the spot, with an **original name and logo** that are not confusingly similar to the real ones. No real shop name, logo, slogan or mascot appears anywhere in the app or in `data/` (docs/SECURITY.md rules 10, 11, 11a, 11b).
- **Slots:** each section in the route files has `shops[]`: `slotId`, `spinOffId`, `chainOrIndependent`, `type`, position (`lat`/`lon`), `where`, `visibility`, `building` notes, `colourFamily` (a family, never the exact brand colour; `fromReference` = art-audio reads it from an open-licence reference) and `verified`.
- **One chain = one spin-off** on every route: the catalogue is `routes.json: spinOffs.items` (`displayName` and `logoAsset` stay null until art-audio designs it, security-compliance passes it and the user approves the list). Until then the app shows a plain unbranded fascia.
- **Which shops get a slot:** shops fronting the route, or within 200 m along a drivable side road (the 200 m rule, 4.2), or large enough to be seen from the carriageway. Slots marked `visibility: verify` are kept only if the map-data task confirms this.
- **Counts (v1 draft):** r1s1 15, r1s2 14, r2 6 (most of the M11 Link Road is in a cutting), r3 7, r4 none (motorway). 30 spin-offs in total (16 chains, 5 retail-park signs, 1 former big-box store, 8 independents). Retail parks are one slot for the park sign; each branded unit inside becomes its own slot after the survey.
- The real-name list is internal only: `docs/reports/T-007-game-designer.md`. The map pipeline strips `name`, `brand`, `operator` and similar tags from shop features (rule 11b); QA searches the built bundle for the internal list and expects zero hits.
- **Takedown:** changing a spin-off is a data-only edit in `routes.json`.

## 7. Economy and monetization hooks

One soft currency, **Coins**, plus **XP** (not buyable). Real-money prices, ad formats and caps: `docs/MONETIZATION.md` (owner monetization-strategist). This section matches its assumptions (Coins, XP, payouts in every mode).

- **Sources** (`economy.json`): run payouts (5), first-time medals (`medalFirstTimeCoins`), challenges (`challenges`), 7-day calendar (`dailyCalendar`, a missed day pauses, never resets), rewarded-ad hooks (`rewardedAdHooks`: double run payout, flat garage Coins, double calendar day, continue a run).
- **Sinks:** cars (`cars.json: priceCoins`, 180,000 total), upgrades (about 122,000 total), cosmetics (`economy.json: cosmetics`: paints, car wheels (rims), stripes, plate frames, custom plates; about 48,000 total; cosmetics bought once work on every car). No repair costs, fuel or consumables.
- **Custom number plates:** `customPlate` length and characters; a bad-word filter is required (list owned by security-compliance). Default plate = car name.
- Any purchase over `confirmPurchaseAboveCoins` asks for confirmation; no item costs more than `maxItemPriceCoins`.
- **Save limits** (`economy.json: saveLimits.maxCoins`, `progression.json: saveLimits.maxXP`): on load, a Coins or XP total below 0 or above its cap is impossible and that one field is reset to 0 and reported with a neutral message ("Some progress could not be read and was reset"), never "tamper" or "cheat". Because over-cap resets to 0, both caps sit about 38x above the most a player could ever hold (non-stop play for 10 years plus 1,000 of the largest Coin pack; derivation in each file's `_derivation`). The caps are never shown to the player. XP keeps counting after the top level. Tests: Coins = maxCoins loads unchanged; maxCoins + 1 loads as 0 with one repair reported; −1 loads as 0.
- **Fun at zero spend:** everything is earnable with Coins and XP; ranked leaderboards use equal tuning; no energy, timers or paywalls on routes or modes. Ads never appear while driving, in the countdown, the tutorial, the first run, Free Roam or right after a purchase (`economy.json: adCaps.neverDuring`).
- **Daily reward (user decision):** a fixed **7-day calendar** (`economy.json: dailyCalendar`), every day's reward shown in advance. One claim per UTC day; a missed day pauses it, never resets it; after day 7 it starts again at day 1. A rewarded ad may double that day's fixed reward, never randomise it. There is no reward wheel, spin, mystery box or random drop anywhere in the game (`randomRewards: false`; docs/SECURITY.md rule 18).
- **Ads and caps:** formats, placements and caps are owned by docs/MONETIZATION.md; the numbers are mirrored in `economy.json: adCaps` so code and tests read one place. All ads are non-personalised with child treatment for every player.
- **No tracking, no ATT prompt (user decision):** the app does not track in Apple's sense, uses no IDFA and shows no App Tracking Transparency prompt; there is no age gate. Any SDK that would need tracking cannot ship (docs/SECURITY.md R-01).
- **Purchases** (`economy.json: iapGrants`, prices in docs/MONETIZATION.md): three Coin packs, Remove Ads, and a one-off starter pack (20,000 Coins + the Zing). The Zing can also be bought with Coins; the pack grants it regardless of level, which gives no leaderboard edge because ranked runs use equal tuning. The starter pack is never offered before the first finished run, never as a pop-up, never with a timer.

### 7b. Live events (`events.json`)
A bundled 13-week calendar (91 days) from docs/GROWTH.md 5, switched on by the device date, with **no real-world dates**: day 0 is the launch day from the build setting `eventsAnchorDateUtc`, set when the launch date is fixed. At most one event at a time. Each event has a card title and text, a deep link, optional `modifiers` (a multiplier on a named tuning value), optional pinned challenges and a fixed reward with its condition. Rules:
- Rewards are free, fixed, shown on the card in advance and never random. Event paints and the plate frame go into the shop for Coins after the event (`economy.json: cosmetics.eventPaints`, `plateFrames`), so nothing is lost for good and there is no fear-of-missing-out pressure.
- Modifiers never apply to ranked runs, so leaderboard times stay comparable across weeks.
- Events never change unlocks; a locked player sees `lockedPlayerText`.
- Events with `competeEntry: true` exist only with the competitive switch on; in the 9+ build they are not shown at all and that week has no event (5.1). Their cosmetics still reach the shop afterwards.
- Every event reward is paid for the player's own result against the fixed condition, never for rank (5.1).
- The weekly featured board's section per week is `weeklyFeaturedBoard.featuredSectionByWeek`; its Game Center period starts at day 0 00:00 UTC so each occurrence matches one event week.
- Test: with the anchor set to D, a device date of D+14 shows `ev_clean_licence` and no other event; D+91 shows none.

## 8. Feel

Numbers per event in `feel.json: events` (haptic level, haptic seconds, shake metres and seconds, FOV kick degrees and seconds, popup seconds). Haptic levels light/medium/heavy are defined in `feel.json: haptics`. Speed effects: speed lines from `speedEffects.speedLinesFromMps`, motion blur from `motionBlurFromMps`. The continuous engine and wind layers (Accelerating, High speed rows) mix by `feel.json: placeholderSynthMix`: engine pitch = speed fraction × `engine.pitchRangeCents`, engine volume = `engine.volumeAtRest` + `engine.volumeGainAtFullSpeed` × speed fraction, wind volume (at high speed only) = `wind.volumeAtRest` + `wind.volumeGainAtFullSpeed` × speed fraction, where speed fraction = speed / `speedEffects.maxMotionBlurAtMps`, clamped to 0..1. These are the placeholder-synth values; they stay the mix source when real sounds arrive and are re-tuned by ear then.

| Event | Animation | Particles | Sound | Haptic | Camera | Reduce Motion version |
|---|---|---|---|---|---|---|
| Countdown 3-2-1 | Big numbers pop centre | none | Beep per number | light | none | Numbers fade, no pop |
| GO | "GO!" burst | Tyre smoke puff | Higher beep + engine rev | medium | FOV kick +4 for 0.4 s | No kick, no smoke |
| Accelerating | Car squats slightly | Exhaust puffs | Engine pitch follows speed | none | FOV widens with speed | Fixed FOV |
| High speed (≥70 mph) | Speed lines at screen edges | Wind streaks | Wind rush layer | none | Motion blur from `motionBlurFromMps` | No lines, no blur |
| Near miss | "+225 Near miss!" popup near the passed car, 0.8 s | Short white air streak along the gap | Whoosh, pitch rises with closeness | light 0.04 s | FOV kick +2, 0.25 s | Popup fades only, no kick |
| Chain up | Chain counter bumps and glows (x1.25, x1.5...) | Sparkle on counter | Rising chime per step | light | none | Counter changes, no bump |
| Chain break | Counter shatters to "x1", 0.6 s | Counter pieces fall | Soft "dunk" | none | none | Counter greys out |
| Scrape | Body wobble | Small sparks | Scrape | light 0.12 s | Shake 0.03 m, 0.15 s | No shake |
| Crash | Cartoon spin, bounce, wobbly suspension | Stars and puff clouds (no debris, no glass) | Boing + bump | medium 0.2 s | Shake 0.12 m, 0.35 s; FOV −3 | No shake; camera holds heading while car spins |
| Wreck | Big bounce, spin, car blinks on respawn | Big puff cloud | Comedy boing + horn honk | heavy 0.3 s | Shake 0.25 m, 0.5 s | No shake; fade to respawn |
| Camera warning | Camera icon + distance counts down | none | Two soft beeps (300 m, 150 m) | none | none | Same |
| Camera flash (ticket) | White screen flash 0.15 s, ticket card slides in "+10 s · −100 Coins" (time is added, as on the timer) | Flash bloom at camera | Camera click + "ding" | medium 0.1 s | none | Flash alpha 0.25, card fades in |
| Camera passed legally (Clean Licence) | "Clean! +150" | Green-blue tick sparkle | Happy chime | light | none | Popup fades |
| Boost (v1) | Car glows, flame-free blue thrust | Blue streaks | Whoosh + engine roar | medium 0.15 s | FOV +8 for 3 s, shake 0.04 m | No FOV, no shake; boost bar shows |
| Siren first heard | Police arrow appears at edge | Blue/red light glow on road | Two-tone siren fades in | light | none | Same; lights do not strobe (steady glow) |
| Heat up | Heat stars fill, "Heat 3!" 1.2 s | none | Siren layer added | medium 0.1 s | none | No flashing |
| Lost line of sight | Cool-down ring appears and fills | none | Siren muffles | light | none | Same |
| Escaped | "Escaped! +1500" banner 1.5 s | Confetti burst | Fanfare | heavy 0.2 s | FOV +3, 0.6 s | Banner fades, no confetti, no FOV |
| Caught meter filling | Meter fills, ticks each 0.5 s | none | Ticking | light per tick | none | Same |
| Caught | Police cars park around, officer gives a thumbs-up through the window, "Pulled over! Good chase." | Light glow | Friendly jingle | medium 0.2 s | Slow-mo 0.8 s at 0.3× | No slow-mo; cut to screen |
| Clean Licence offence | Freeze-frame with offence label ("Bus lane!") and replay | Flash | Whistle + jingle | medium 0.15 s | Slow-mo 0.8 s | No slow-mo; still image |
| Finish | Chequered banner, time drops in | Confetti | Crowd cheer + horn | heavy 0.25 s | Slow-mo 1.0 s at 0.4× | No slow-mo |
| Medal | Medal spins in | Shine | Medal clink (bronze/silver/gold pitch) | medium | none | Medal fades in |
| New personal best | "New best!" stamp | Sparkle | Chime | medium | none | Fades |
| UI tap | Button press scale 0.95 | none | Click | light 0.02 s | none | No scale |

Reduce Motion (`feel.json: reduceMotion`): on when iOS Reduce Motion is on or the in-game toggle is on; turns off shake, FOV kicks and speed FOV widening, speed lines, motion blur, slow-mo, confetti; reduces screen-flash alpha.

**Accessibility options (v1, slice items marked):** Reduce Motion (slice), haptics on/off (slice), colour-blind HUD modes `hud.json: colourBlindModes` with shapes on every colour cue (slice for the over-limit and camera warning cues), control size (`controls.json: pedals.sizeScaleOptions`) (v1), auto-throttle (v1), button steer (v1), subtitles for any voice line (v1), separate music/effects/siren volume (v1). Game auto-pauses when the app goes to the background (`hud.json: pauseAutoOnBackground`).

## 9. Scope

### 9.1 Vertical slice (exact)
The slice is done when all of these work, and nothing else is required:
1. **Map:** section r1s1 only: A406 westbound from Charlie Brown's Roundabout to the finish line 200 m past the point abeam the second fixed camera (on the eastbound carriageway) west of Crooked Billet, 5289.78 m (route file `data/routes/r1s1.route.json`, WGS84; T-037), at 1:1 from OSM, with correct lane count, junction shapes, markings, signs and limits; the eastbound carriageway present as scenery with traffic. Charlie Brown's Roundabout and the M11 link flyovers modelled for the approval screenshot (BRIEF §12). Every side road and slip in r1s1 follows the 200 m rule.
2. **Car:** Nippy only, default paint; no garage.
3. **Mode:** Time Trial: countdown, timer, finish line, time cap ("Out of time"), pause (resume, restart, quit), results screen (time, penalties, points, Coins earned, medal). Unranked only (no Game Center).
4. **Traffic:** full traffic rules 4.3 on both carriageways, seeded by r1s1 `trafficSeed`.
5. **Cameras (D-P08):** one mobile camera van on the r1s1 westbound carriageway, its spot drawn from a fresh per-run van seed (never `trafficSeed`) out of `r1s1_van1`..`r1s1_van4` (first run: `r1s1_van1`), with warning, detection, ticket (time penalty and Coin fine) as in 4.6.1. The two real fixed cameras (`r1s1_cam1`, `r1s1_cam2`) stand on the eastbound carriageway, flash eastbound AI traffic only and never warn, flash or ticket the player. No other camera types.
6. **Scoring:** distance, near misses and chains, speed bonus, clean stretches, finish points; crashes, wrecks and penalties.
7. **Controls:** drag steer + pedals only. Chase camera only.
8. **First 60 seconds:** tutorial steps 1 to 4b.
9. **Feel:** rows of section 8 for GO, accelerating, high speed, near miss, chain, scrape, crash, wreck, camera warning, camera flash, finish, medal; Reduce Motion versions of each.
10. **Save:** Coins total and r1s1 best time saved locally (Codable or SwiftData per ARCHITECTURE), with the save limits of sections 5 and 7 (`saveLimits` in `economy.json`, `progression.json`, `modes.json`).
11. **Settings:** Reduce Motion, haptics on/off, colour-blind HUD mode.
12. Works offline; no ads, no purchases, no analytics in the slice.

### 9.2 Feature scope
| Feature | slice | v1 | later |
|---|---|---|---|
| r1s1 A406 Charlie Brown's Roundabout to Crooked Billet | ✓ | ✓ | |
| r1s2, r2 (3 sections), r3, r4; full-route runs | | ✓ | |
| More routes (data only) | | | ✓ |
| Time Trial (unranked) | ✓ | ✓ | |
| Ranked Time Trial + Game Center leaderboards | | ✓ | |
| Ghost of best run, splits | | ✓ | |
| Shake the Tail (police escape), heat 1-5, roadblocks | | ✓ | |
| Spotter helicopter (heat 5) | | ✓ | |
| Clean Licence incl. vans, unmarked cars, roadworks | | ✓ | |
| Free Roam | | ✓ | |
| Drive Together (Game Center races and cruise) | | | ✓ (designed here) |
| Fixed speed cameras | ✓ (r1s1: AI-only, eastbound) | ✓ | |
| Mobile camera van | ✓ (r1s1 Time Trial, one seeded van) | ✓ (Clean Licence, all sections) | |
| Average-speed, red-light, bus-lane, box-junction cameras | | ✓ | |
| Traffic AI | ✓ | ✓ | |
| Near miss, chain, speed bonus, clean stretch | ✓ | ✓ | |
| Boost | | ✓ | |
| Drag steer + pedals; chase camera | ✓ | ✓ | |
| Button steer, tilt, auto-throttle, far/bumper/look-back cameras | | ✓ | |
| Tutorial steps 1-4b | ✓ | ✓ | |
| Nippy | ✓ | ✓ | |
| Other 14 cars, upgrades, cosmetics, plates | | ✓ | |
| XP, levels, unlocks | | ✓ | |
| Coins earned and saved | ✓ | ✓ | |
| Save limits (Coins and XP caps, per-section minimum times) | ✓ | ✓ | |
| Daily/weekly challenges, 7-day calendar, medals with Coin rewards | | ✓ | |
| Achievements (24, `achievements.json`) | | ✓ | |
| Competitive switch, both states tested | | ✓ | |
| Live events calendar (`events.json`), event cosmetics | | ✓ | |
| Shop spin-offs (unbranded fascias until each is approved) | slice: r1s1 slots as unbranded fascias, approved spin-offs if ready | ✓ | |
| Design cameras (red-light, bus-lane, box-junction) at verified anchors; optional TfL layers | | ✓ | |
| Rewarded ads, interstitials, banners, IAP (per MONETIZATION) | | ✓ | |
| Reduce Motion, haptics toggle, colour-blind HUD | ✓ | ✓ | |
| Night, rain, weather | | | ✓ |
| Pedestrians on pavements | | | ✓ (needs a safety design) |

## 10. Decision log
| Date | Decision | Why |
|---|---|---|
| 2026-12-19 | D-01 Landscape, universal iPhone + iPad (Producer decision) | Two-thumb driving needs width; iPad free by scaling |
| 2026-12-19 | D-02 **Routes are 1:1 and split into sections; no map scaling.** r1 = 2 sections, r2 = 3 sections, r3 and r4 = 1 section each; sections join into full-route runs | The realism rule (lanes, junctions, markings, building positions) breaks if the map is scaled; real camera positions and limits only make sense at 1:1; OSM coordinates go straight into the pipeline. Sections hit the 2 to 3 minute target at game speeds, and full-route runs keep the long drive for those who want it |
| 2026-12-19 | D-03 r1 ends at the Great Cambridge Road Roundabout (A10) | The A406 does not enter Enfield town; the A10 junction is the clearest landmark in the Borough of Enfield |
| 2026-12-19 | D-04 r4 is M11 **southbound** from the J5 on-slip to J4 | OSM: J5 has south-facing slips only; northbound from J5 cannot start; r4 then ends where r1 starts |
| 2026-12-19 | D-05 r3 = A13 eastbound Canning Town to the A406 at Beckton | Brief only says "around Beckton"; this is a clear 5 km stretch with cameras in OSM |
| 2026-12-19 | D-06 Speeding tolerance = limit + 10% + 2 mph | Matches the widely used UK enforcement guideline; gives a fair, explainable rule |
| 2026-12-19 | D-07 (revised T-007) Police-escape mode is **Shake the Tail**, id `shakeTheTail` everywhere | User decision: "Slip Away" became the game's working title; "Out of Sight" rejected (2025 game and trade mark filing); security-compliance found no clash for "Shake the Tail" |
| 2026-12-19 | D-08 Ranked leaderboards use equal tuning; cab and bus are not ranked | Brief's tournament idea + monetization fairness rule: Coins never buy rank |
| 2026-12-19 | D-09 Time Trial traffic uses a fixed seed per section | Same traffic for everyone makes times comparable and ghosts exact |
| 2026-12-19 | D-10 Pavements not drivable, no pedestrians near roads in v1 | Keeps "nobody gets hurt" true without a pedestrian-safety system |
| 2026-12-19 | D-11 Time Trial ends at a time cap (bronze × 1.4) | Gives Time Trial a clear "game over" state as the slice requires, without damage or lives |
| 2026-12-19 | D-12 (confirmed) Fixed 7-day calendar; no reward wheel or random reward of any kind | User decision; Children's Code and docs/SECURITY.md rule 18 |
| 2026-12-19 | D-13 Boost in v1, not slice | Slice proves driving, traffic and cameras; boost is polish on top |
| 2026-12-19 | D-14 Mobile vans, roadworks and unmarked-car offences only in Clean Licence (amended by D-33: one van in r1s1 Time Trial) | The brief lists them as Clean Licence surprises; other modes stay readable |
| 2026-12-19 | D-15 Cosmetics are bought once and used on any car | Simpler to understand for young players; fewer sinks that feel like nudges |
| 2026-12-19 | D-16 Fixed game clock Tuesday 14:00 | Daytime only (Producer); decides bus-lane hours deterministically |
| 2026-12-19 | D-17 Cameras with unknown direction enforce the route direction (superseded for r1s1 by D-33: T-021 proved both r1s1 cameras are eastbound) | OSM lacks direction tags on r1s1 cameras; verify before v1 |
| 2026-12-19 | D-18 Working title **Slip Away** (user decision); not public, may change | Needs App Store and UK IPO / EUIPO / USPTO checks as an app name before any public use |
| 2026-12-19 | D-19 Age rating target **13+** with one build-time competitive switch (5.1) | User decision: leaderboards and challenges are frequent contests (SECURITY R-02). The switch keeps a 9+ build possible; Children's Code rules stay for everyone |
| 2026-12-19 | D-20 No tracking, no IDFA, no age gate, no ATT prompt | User decision; replaces the brief's "include ATT". Every player gets child ad treatment |
| 2026-12-19 | D-21 Every shop is a spin-off; real names only in an internal report, never in `data/` | User decision (replaces the brief's independent-shop rule); no owner permission needed. Recognition from place, building and colour family |
| 2026-12-19 | D-22 Red-light, bus-lane and box-junction cameras are placed by design at real anchors and flagged illustrative; dropped if the anchor is not found | No usable official camera dataset (SECURITY verdict 11); user decision on Q5 |
| 2026-12-19 | D-23 TfL open-data layers (yellow boxes, bus lanes, signals) are an optional anchor source, separate files, TfL attribution | User has a free TfL open data account; OSM-only stays the fallback |
| 2026-12-19 | D-24 Sections at 1:1, M11 J5 southbound start, r3 extent, no pedestrians: confirmed | User answers to T-001 Q1, Q2, Q6, Q7 |
| 2026-12-19 | D-25 New stats `routesFinished` and `metresDrivenByCar`; achievements as data (`achievements.json`) | docs/GROWTH.md 1.3 needs them; one place for thresholds |
| 2026-12-19 | D-26 Live events as bundled data relative to launch day (`events.json`); event modifiers never touch ranked runs; event cosmetics later buyable with Coins | GROWTH.md 5; keeps boards fair and avoids fear-of-missing-out pressure on young players |
| 2026-12-19 | D-27 Starter-pack car is the Zing (tier 1 hot hatch, also 8,000 Coins); granted regardless of level | MONETIZATION asks for a mid-tier car also buyable with Coins; ranked equal tuning removes any rank advantage |
| 2026-12-19 | D-28 Launch event card title "North Circular Challenge" instead of one using the roundabout's name | Store cards are marketing; the roundabout's name is also a famous cartoon character's. In-game road names unchanged |
| 2026-12-19 | D-29 The former big-box furniture store at Meridian Water (closed 2022) is modelled as it stands now, with no former branding | It is no longer a shop; the building is still a landmark |
| 2026-12-19 | D-30 Final competitive switch (5.1) applies producer decision D-P03 and SECURITY §4a | 9+ answers "Contests: None" only with no rank, share, friend ghost or competition copy |
| 2026-12-19 | D-31 In-game daily/weekly items are called **Goals in both builds**, on by default | Avoids confusion with Game Center challenges in 13+; one UI string set; meets the 9+ wording rule |
| 2026-12-19 | D-32 In 9+ the whole Drive Together mode (Race and Cruise) is off, and compete events are hidden rather than shown without their compete entry | Cruise is also a significant change (strangers/real-time); a compete event minus its board leaves an empty card with contest copy |
| 2026-12-19 | D-33 (applies D-P08) r1s1 stays westbound; its player-facing enforcement is one mobile camera van (4.6.1) drawn from the van seed (per run) among 4 geometry-only design spots; the two real OSM cameras stay eastbound and flash AI only. The van warns like a fixed camera and enforces the posted limit | User chose option A in D-P08; security option 1 (seeded among ≥ 3 spots, no rule change). the spot changes each run; traffic stays identical because vans use their own generator (D-34); the first run uses the 930 m spot so tutorial step 4 still comes in the first minute |
| 2026-12-19 | D-34 Van placement uses its own generator (van seed XOR `placementSeedSalt`; van seed per `mobileVan.vanSeedSource`: fresh per run in Time Trial, run seed in Clean Licence) | Placing or removing vans must never shift traffic draws, so ghosts and ranked traffic stay identical |
| 2026-12-19 | D-35 Traffic sizes, acceleration (2.0 m/s²) and lane-ownership threshold (0.5) move into `traffic.json` | No magic numbers in TrafficAI (T-024 used placeholders and the braking value as acceleration) |
| 2026-12-19 | D-36 "Charlie Brown's Roundabout" is never shortened in any name or GDD text; r1s1 is "Charlie Brown's Roundabout to Crooked Billet" | docs/SECURITY.md rule 23 |
| 2026-12-19 | D-37 Coins and XP save caps are 1e12 each (`saveLimits`), about 38x the most a player could ever hold | Over-cap resets to 0, so a cap a real player could reach would wipe progress; security asked for at least 10x (T-029 review). Range checks still catch negative and absurd values |
| 2026-12-19 | D-38 Minimum physical time is per section and full route (`modes.json: saveLimits.minPhysicalSeconds`), from the fastest car fully upgraded and boosting the whole way, with a 9% speed and 20% length margin | A single global minimum would be meaningless across 2.3 to 9.3 km sections; the margins keep every legal run (including on estimated lengths) above the line |
| 2026-12-19 | D-39 `mobileVan.modes` lists `timeTrial`, limited to `timeTrialSections`; tutorial step 4 triggers on the first camera enforcing the player's carriageway (the van on r1s1) and the first run is locked to `r1s1_van1` in `tutorial.json` | T-033 review: the modes list and the override disagreed, and step 4 still named a fixed speed camera that r1s1 does not have on the player's side |
| 2026-12-19 | D-40 A side-road-mouth van (`r1s1_van4`) parks nose-first 10 m into the side road, body 30° from its axis, rear camera looking across the mouth at approaching traffic | Makes the GDD and the level file agree (T-033 security should); every van's camera is its rear window, so one detection rule fits all placements |
| 2026-12-19 | D-41 r1s1 level metres use the route file's WGS84 road starts (length 5289.78 m, limit time 243 s); van atM values unchanged; medal times and minPhysicalSeconds unchanged after re-derivation (T-037) | The level used spherical haversine, 0.3% short of the pipeline's WGS84 route; one frame for every metre value |
| 2026-12-19 | D-42 A speeding van pass with sight blocked on every over-threshold tick is "unseen": no offence and no legal-pass bonus, spot bonus or legal feel cue; tutorial step 4 still completes (T-038) | Clean Licence rewards obeying the limit, not hiding behind a bus; blocked sight stays a lucky escape, never a points source |
| 2026-12-19 | D-43 A van pass ends when the player is on the van's carriageway at or past the van, not when they leave the carriageway (4.6.1; matches D-A17, T-047) | The nearest-road test flickers at junction mouths (`r1s1_van4`), so leaving the carriageway is not a reliable end; a detour beside the van still ends the pass on return, so step 4 cannot stall |
| 2026-12-20 | D-44 Time Trial medals derive from limitTime (× 1.05 / 1.11 / 1.27), not assumed average speeds; r1s1 155/180/220, cap 310 becomes 255/270/310, cap 435; all other sections re-derived (T-071, factors raised after the first pass so gold is winnable legally). Replaces the "unchanged" medal times in D-41 | No simulated run earned a medal (0 of 344, T-070). The proposed gold of 235 s is under limitTime (242.6 s), so it would have required speeding |
| 2026-12-20 | D-45 `finishCoinBonus` 200 becomes 400 (T-071) | A clean r1s1 run paid about 400 Coins against the 600 target; a finish bonus rewards completing the run, not risky driving |
| 2026-12-20 | D-46 (M2) **Time Trial is the pace mode.** Speeding between cameras is allowed; medals = limitTime / pace factor (1.55 / 1.37 / 1.17) + allowances; ticket 10 s, crash 5 s, wreck 8 s. r1s1 165 / 185 / 215 s, cap 320. Clean Licence keeps legal medals. Replaces the D-44 rule for Time Trial and closes T-070 F3 | The run drops from 4:35 to about 3:00 with no map change (D-02 and the brief's route stay). The user asked for Forza / NFS driving; 50 mph legal runs cannot show it. Cameras become brake zones: risk against reward. T-073 A4 already showed speeding was the gold route; this makes it the honest design |
| 2026-12-20 | D-47 (M2) Dynamic bicycle model with tyre slip, weight transfer, ABS, handbrake and three assist levels (default casual) replaces the kinematic model; still deterministic GameCore Double maths, 4 substeps per 60 Hz tick | "Real weight and grip, forgiving" (D-P18) needs slip angles and load transfer; assists keep touch players safe. Determinism keeps ghosts, ranked and later multiplayer |
| 2026-12-20 | D-48 (M2) Collisions classify by closing speed along the contact normal and respond with an impulse; no mechanical damage | Glancing touches along barriers and cars must be scrapes, not crashes; damage would punish weaving and breaks the cartoon-safe tone |
| 2026-12-20 | D-49 (M2) Boost moves from v1 to M2; new slipstream and chain pot (bank on chain end, lose on contact) | Gives weaving a loop: close passes and drafting fill boost, a crash costs the unbanked pot. Small code, large depth |
| 2026-12-20 | D-50 (M2) Traffic spawns in seeded groups with open stretches and a guaranteed threadable line; stricter predictability rules | Even spread gives either empty roads or walls; groups give rhythm. Fair, readable traffic is what makes close passes fun |
| 2026-12-20 | D-51 (M2) Shake the Tail (police) is not in M2; it is the first item after M3 | Police AI must be tuned against the final handling; building it on the old model means doing it twice. M2 capacity goes to driving, roads and the loop |
| 2026-12-20 | D-52 (M2) M2 garage = pick one of the three starter cars; XP, upgrades and buying cars stay v1 | The new model needs contrasting cars to show itself (fwd hatch, rwd saloon, tall van); a full economy is not needed for that |
| 2026-12-20 | D-53 (M2) Handbrake button added; drift scoring is later | Handbrake helps at roundabouts, slips and U-turns; r1s1 has few corners that reward drifting, so points for it would be noise now |

## 11. Open questions and cross-document differences

**r1s1 run length (T-070 F3): closed by D-46 (T-090, M2, producer delegated under D-P18).** Time Trial becomes the pace mode (speeding between cameras is allowed, tickets cost 10 s), so a normal run takes about 3:00 to 3:35 and a gold run about 2:45, with the map unchanged. Options B (shorter section) and C (second variant) were rejected: B breaks the brief's start-to-landmark route and D-02, C adds a board and content for little gain. The user can still reopen it.

No other question is open. The user approves the shop spin-off list (names and logos) before it is built (BRIEF §12); that is a checkpoint, not an open question.

**Differences with other plans.** All rows were decided by the producer in **D-P03** (docs/DECISIONS.md, 2026-12-19, delegated by the user, reopenable). "Status" says what is still to do; "Owner" is who applies it in their own files.
| # | Doc | Their text | Resolution (D-P03) | Status | Owner to apply |
|---|---|---|---|---|---|
| X-1 | GROWTH 1.2, 1.3, 5.2 | Mode called "Slip Away"; board ids `lb.sa.*`; event "Slip Away Escape Week" | Mode is Shake the Tail; board ids `lb.st.*` (no id contains the working title); event card "Escape Week" | Resolved; GROWTH edit in progress | growth-liveops |
| X-2 | GROWTH 1.3 #5 | Achievement "Slipped Away" | Renamed **"Clean Getaway"** | Resolved; `achievements.json` rename in a later pass | growth-liveops, game-designer |
| X-3 | GROWTH 1.3 | "Hidden ones are the 3 marked H" | Hidden achievements are the **2** marked H (#23, #24) | Resolved; GROWTH text fix | growth-liveops |
| X-4 | GROWTH 1.3 #23 | "Finish a Free Roam session of 5 km in the double-decker" | "Drive 5 km in the double-decker", any mode: lifetime `metresDrivenByCar[decker]` ≥ 5,000 | Resolved; `achievements.json` description in a later pass | growth-liveops, game-designer |
| X-5 | GROWTH 1.3 #17 | id `ach.cl_zero_ticket` | Not named in D-P03; covered by its "tuning JSON is the source of truth" rule: id kept, it is a Time Trial achievement; optional rename before App Store Connect set-up | Resolved (no change); optional rename open, low priority | growth-liveops |
| X-6 | GROWTH 1.3 #21, 5.2 | "Charlie's Champion", "Charlie Brown's Challenge" | Achievement renamed (also "Houdini on Wheels"); launch event is **"North Circular Challenge"** (D-28). "Charlie Brown's Roundabout" stays only as a place name | Resolved; new achievement names to be chosen by growth-liveops, then `achievements.json` in a later pass | growth-liveops, game-designer |
| X-7 | GROWTH 1.2 | Weekly board "Resets Monday 00:00 UTC" | Period starts at launch day 00:00 UTC, every 7 days (7b; `modes.json: leaderboards.weeklyFeatured.periodStartsUtc`) | Resolved; GDD and `modes.json` done | growth-liveops |
| X-8 | GROWTH 1.1 vs SECURITY §4a | GROWTH keeps in-game challenges on with the switch off; SECURITY says off or opt-in | 9+: leaderboards, Game Center challenges and races off; daily/weekly items are **Goals**, on by default, with no ranking, sharing or friend ghosts; no competition events; rewards from own result only (5.1) | **Closed** (T-011); GDD 5.1, `modes.json`, `challenges.json` done | none |
| X-9 | MONETIZATION (whole doc) | Mode "Police Escape"; target 9+; ATT as an open user decision; Kids-category note assumes 9+ | MONETIZATION follows the user decisions: 13+, no ATT, Shake the Tail | Resolved; MONETIZATION edit | monetization-strategist |
| X-10 | MONETIZATION Products | Starter pack car "Starter Plus" (placeholder) | The Zing (D-27) | Resolved; MONETIZATION edit | monetization-strategist |
| X-11 | MONETIZATION Economy | Cosmetics budget 50,000; upgrades 120,000 | Accepted (under 5%); tuning JSON is the source of truth | Closed | none |
| X-12 | SECURITY rule 11 example | Big-box furniture store on the A406 as the hardest case | That store closed in 2022 (D-29); no spin-off of its brand needed. Not named in D-P03; no conflict left | Closed (example text only) | security-compliance (optional wording) |
| X-13 | SECURITY verdict 12, rule 20 | "Slip Away" only as a mode name, never the app name | Not a D-P03 item: SECURITY verdict 13 now treats "Slip Away" as **internal only** working title (R-16); clearance before any public use | Open for the user (name clearance, T-008 §B), not a GDD/SECURITY conflict | user, growth-liveops |

**Still open after D-P03 (for growth-liveops, not GDD changes):** in a 9+ build, App Store In-App Events for non-compete events must not use the "Challenge" or "Competition" event type (`events.json: appStoreEventType` lists "challenge" for two of them); pick a non-contest type for the 9+ submission.

## 12. Milestone 2 (M2): from slice to game

Direction: D-P18 (arcade-realistic like the big open-road racers: real weight and grip, forgiving). M2 = driving feel, road geometry and gameplay depth on r1s1; M3 = graphics. Design report and task split: `docs/reports/T-090-game-designer.md`. Every number is a tuning key; keys ending `M2` are new blocks that the M2 tasks fold into the main blocks.

### 12.1 Driving model (`cars.json: handling`)
**Feel target:** a planted car with mass. It squats when you accelerate, dips its nose when you brake, leans in turns, grips hard, then slides progressively at the limit and always comes back when you lift or countersteer. It never snaps, never flips, never locks its wheels.

**12.1.1 Model.** Dynamic bicycle model in GameCore (D-47): body-frame velocity (forward u, sideways v), yaw rate r, filtered front load share, wheel angle. Two axles; each axle's lateral force comes from its slip angle through the tyre curve (`tyres`). Fixed 60 Hz tick split into `physicsSubstepsPerTick` substeps, Double maths, DMath only (determinism rules of ARCHITECTURE 5.x). Below `tyres.lowSpeedBlendBelowMps` it blends to the kinematic model. Each tick GameCore publishes for GameWorld (visual and audio only): longitudinal and lateral acceleration in g, front and rear slip as a fraction of peak, rear slip angle, ABS active, handbrake on, surface.

**12.1.2 Rules (Given / When / Then; tests in T-092).**
- R-DRV-M2-1 Acceleration. Drive accel = a0 × (1 − (v / top)^`accelCurveExponent`) × throttle, traction-limited; a0 solved at load so R-DRV-1 holds. Test vectors: a0 Nippy 4.647, Saunter 4.347, Errand 4.066, ranked 5.532 m/s² (±0.005).
- R-DRV-M2-2 Top speed. Full throttle on flat road reaches top − `topSpeedReachedWithinMps` and never exceeds top × (boost and slipstream multipliers when active).
- R-DRV-M2-3 Coasting. No pedal: decel = `coastDecelBaseMps2` + `coastDecelPerMpsSquared` × v² (Nippy at 44 m/s: 0.92 m/s² ±0.02).
- R-DRV-M2-4 Braking and ABS. Decel ramps to `brakeMps2` × pedal over `brakeRampSeconds`. Wheels never lock. With steer input, at least `absKeepsLateralFraction` of lateral grip stays: test, from 31.3 m/s, full brake + full steer moves the car at least one lane (3.65 m) sideways before it stops.
- R-DRV-M2-5 Weight transfer. Front load share = static share − (longitudinal accel × cg height / wheelbase) / g, filtered by `pitchTimeConstantSeconds`, clamped to `frontShareClamp`. Test: Nippy braking at 9 m/s² reaches front share 0.75 (clamp) ±0.01 within 0.6 s.
- R-DRV-M2-6 Grip and balance. Front μ = `gripG` × class `frontGripBias`, rear μ = `gripG`; tyre force peaks at `peakSlipAngleDegFront/Rear`, falls to `slideGripFractionOfPeak` by `slideSlipAngleDeg`. Test: on a 20 m/s constant-radius circle, steady lateral g = the car's `skidpadG` target ±0.05; with full steer at 25 m/s a front-drive car's front slip fraction exceeds its rear (mild understeer, safe).
- R-DRV-M2-7 Trail braking. Same steer input at 25 m/s: with 50% brake the yaw rate over the first 0.3 s is at least that without brake (load forward = sharper turn-in).
- R-DRV-M2-8 Downforce. μ × (1 + `downforceGripGainPerMpsSquared` × v²).
- R-DRV-M2-9 Handbrake. While held above `minSpeedForSlideMps`: rear μ × `rearGripFactor`, rear decel `rearBrakeMps2`; recovers over `gripRecoverSeconds`. Drift entry targets in `starterTargets.*.driftEntry`.
- R-DRV-M2-10 Assists (`handling.assists`, setting in `controls.json: assistsSetting`, default casual). Test: at casual, any input sequence keeps rear slip ≤ `maxRearSlipAngleDeg` + 1°. Road align only with steer input under `onlyWhenSteerInputBelow` above `minSpeedMps`, at most `maxYawRateDegPerSecond`.
- R-DRV-M2-11 Surfaces (`handling.surfaces`): grip factor and extra drag per surface, haptic pulses at the given interval. Dry only (wet is later).
- R-DRV-M2-12 Steering (`controls.json: steeringM2`): input curve, rate and speed-limited angle as the key's `_rule`. Test: at 30 m/s, full input gives the formula's angle (Nippy, wheelbase 2.50 m: 1.71° ±0.02; `minSteerDegreesAtSpeed` only binds above about 43.8 m/s); a half drag at 30 m/s changes one lane in 1.0 to 1.6 s.

**12.1.3 Starter cars (targets in `starterTargets`, tolerances there).**
| Car | Drive | 0-60 mph | Top | 70-0 mph | Skidpad | Character |
|---|---|---|---|---|---|---|
| Nippy (hatch) | front | 6.7 s | 98 mph | 56.7 m | 0.95 g | Light, eager, safe understeer; best weaver |
| Saunter (saloon) | rear | 7.1 s | 103 mph | 56.7 m | 0.92 g | Long and stable at speed; tail steps out with handbrake or power at pro |
| Errand (van) | front | 7.9 s | 92 mph | 63.5 m | 0.85 g | Tall, leans a lot, pushes wide; big slipstream for others, fun to thread |
| Ranked equal tuning | own class | 5.4 s | 116 mph | 52.2 m | 1.00 g | Headline stats only; handling character stays the car's own |

**12.1.4 Collisions and recovery (D-48, `contact.impulseM2`, `traffic.json: massKgByType`).**
- Plan-view oriented-box impulse with restitution and friction from the key. Classification (scrape / crash / wreck, R-DRV-2 to 4) uses the closing speed along the contact normal. Test: sliding along the central barrier at 30 m/s with a 10° approach is a scrape (normal speed 5.2 m/s < 8) and keeps ≥ 90% of speed.
- Heavier vehicles push harder: hitting a bus moves the player, not the bus. Contact never flips a car (`carsAlwaysUpright`).
- After a crash, control returns after `controlLossSecondsOnCrash`; assists act as casual for `postCrashFullAssistSeconds`. Wrecks, wrong-way and stuck resets are unchanged (R-DRV-4 to 6).
- No mechanical damage. Cartoon-safe feedback only (12.7).

### 12.2 Controls (`controls.json`)
| Input | Where | M2 change |
|---|---|---|
| Drag steer | Left half | Response curve `inputCurveExponent`; anchor follows past full lock; sensitivity setting |
| GAS / BRAKE | Bottom-right | Unchanged |
| HANDBRAKE (new) | Above BRAKE, `handbrakeButton.diameterPoints` | Hold |
| BOOST (from v1) | Above GAS | Tap when full (4.9) |
- Schemes: drag steer (default), button steer, tilt (calibrated each run), all with the new curve. Auto-throttle stays (accessibility, one-thumb play). Driving assists setting: Full / Some / Off (`assistsSetting`), default Full.
- **Feel targets (test with recorded inputs):** finger down to wheel moving: ≤ 1 tick; centre to full lock: 1 / `lockFractionPerSecond` s (0.14 s); release to centre: 0.11 s; no wheel movement under the dead zone.
- **Accessibility:** control size, steer sensitivity, auto-throttle, assists, haptics toggle, Reduce Motion. Mirror layout (pedals left) is v1.
- **Haptics while driving:** kerb and rumble pulses, slip pulses above 90% of peak, near-miss tiers, chain bank and loss (12.7). All obey the haptics toggle.

### 12.3 Camera and sense of speed (`view_camera.json: chase.m2Dynamics`, `feel.json`)
- Critically damped follow spring; look direction blends heading and velocity (`velocityLookBlend`) so slides show; swings outward up to `maxLateralOffsetMetres` in turns; moves in under braking, pulls back under throttle; never rolls.
- FOV curve with speed (`fovSpeedCurveExponent`), plus `boostFovAddDegrees` while boosting, never above `maxFovDegrees`.
- Above 70 mph: deterministic speed shake (`speedShake*`), speed lines (`speedLinesFromMps`), motion blur from `motionBlurFromMps` (Metal post-process only if the frame budget allows; else radial streak sprites).
- Near miss: side-specific whoosh panned to the passed vehicle, camera nudge away (`eventsM2.nearMissClose/Razor.nudge`), FOV kick by tier.
- The world sells speed too: lane dashes, road studs and lighting columns at real spacing (12.4) pass at a readable rate (35 m columns at 34 m/s ≈ one a second).
- Reduce Motion removes shake, nudge, swing and dive, FOV changes, lines and blur (`feel.json: reduceMotion`).

### 12.4 Roads: r1s1 must read as the A406 (`world.json: roadFurnitureM2`, level data)
Source of truth: OSM ways in `r1_a406_westbound.json` (`lanesByStretch`, `flyovers`, `routeWays`) plus the T-094 reference survey from openly licensed photos (reference only, never traced). Review method: T-093 exports a top-down render per 500 m with OSM way centrelines overlaid, and a chase-camera screenshot at each named point. Each item below is pass / fail.
| # | Feature | Acceptance (checked against OSM or the survey) |
|---|---|---|
| 1 | Lane counts | Every 50 m of r1s1 renders and drives the lane count of `lanesByStretch` (2, 3, 5, 3, 2, 3) = OSM `lanes` of that way; lane width from OSM `width` else 3.65 m |
| 2 | Alignment | Rendered carriageway centreline within 1.0 m of the OSM way at every 10 m |
| 3 | Dual carriageway | The eastbound carriageway is present the whole way with its own OSM lane counts and AI traffic |
| 4 | Central reservation | Width ≥ `minWidthMetres`; continuous barrier wherever the carriageways are within 15 m, no gaps; the barrier is a collision wall (scrapes, 12.1.4) |
| 5 | Charlie Brown's Roundabout stack | Ring (9 OSM ways, layer 0) complete and visible below; A406 westbound decks at layer 2 then 1 (230 to 600 m) with parapets and piers; eastbound decks, both M11 viaducts, the two link viaducts and the A1400 bridges present (way lists in `flyovers`); every deck above a road clears `structures.minHeadroomMetres` |
| 6 | Crooked Billet underpass | 4173 to 4481 m below ground (layers −1, −2, −1) with retaining walls both sides and the roundabout deck and its traffic overhead |
| 7 | Slip roads | Each merge (1018 m M11 link, 1305 m Charlie Brown's on-slip, about 2757 m Waterworks Corner on-slip, 4751 m Crooked Billet on-slip) and diverge (1750 m Waterworks Corner, the Crooked Billet off-slip, the off-slip after the finish) has its OSM shape, a chevron-hatched nose and a taper; side roads follow the 200 m rule |
| 8 | Lane drops | 1750 m and 3807 m: lane-drop arrows (`laneDropArrows`) and a lane-ends sign `laneEndsSignBeforeTaperMetres` before each taper |
| 9 | Markings | Broken white lane lines, continuous white edge lines, hatching at noses and splits, sizes from `markings` (verified by T-093 against the Traffic Signs Manual Chapter 5) |
| 10 | Road studs | Every `spacingMetres`: white on lane lines, red on the left edge, amber by the central reservation, green across slip mouths |
| 11 | Kerbs and verges | Kerb lines where OSM has footway or verge; pavements not drivable; grass verges visible |
| 12 | Signs | 40 / 50 mph terminal signs both sides at 230.2 m and 760.7 m; an advance direction sign `advanceDirectionSignBeforeDivergeMetres` before each diverge and a final sign at each nose, legends from the survey or else the OSM `destination` tags; faces from gov.uk images (OGL); no sign invents a destination |
| 13 | Gantries | Exactly where the survey shows one (none invented); if the survey finds none, none |
| 14 | Lighting columns | At `spacingMetres` ±5 m, placement per survey stretch, else `defaultPlacement` |
| 15 | Signals | Only at OSM `highway=traffic_signals` nodes on a route way of the same layer. Audit the signals the M1 bots met at 1.5 to 1.6 km and 4.29 to 4.36 km (inside the underpass): if they belong to a roundabout above or beside, they leave the route |
| 16 | Structures and edges | Embankments, cuttings, walls and noise barriers where OSM tags them; no holes, seams or kerb gaps (QA-A1, T-076) |

### 12.5 Gameplay depth
**Run length (D-46).** Time Trial is the pace mode: medals in 5 (M2 bullet), ticket 10 s, crash 5 s, wreck 8 s. The tutorial stays as it is (the van at 930 m now arrives at about 25 s).

**Traffic that makes weaving fun (`traffic.json: flowM2`, `predictabilityM2`, D-50).**
- Seeded platoons of `groupSizeMin` to `groupSizeMax` cars, staggered across lanes, separated by `openStretchMetresMin` to `Max` of clear road. Test: on the pinned seed, every group leaves a threadable line (gap ≥ `threadGapMinMetres` or a free lane).
- Lorries and buses keep left (`heavyVehiclesLeftLaneShare`); a few middle-lane hoggers.
- Fair and readable: indicator always first; no lane change into the player under `noLaneChangeIntoPlayerTtcSeconds`; no harsh braking ahead of a close player unless forced; brake lights always.
- Keep the T-072 fair merge.
- R-TRF-M2-HOLD (BUG-T119-1 ruling, T-125): a careful player in an ending lane is held at most **4.5 s** before traffic lets them merge, on every tested seed. Reason: at the 50 mph limit (22.4 m/s) 4.5 s is about 100 m, well inside the 200 m sign-to-taper warning (`laneEndsSignBeforeTaperMetres`) plus the 80 m taper, so the merge always happens before the lane ends, with no contact; a real merge in dense platoons waits that long. Over 4.5 s stays a TrafficAI bug.

**Near misses, chain pot, slipstream, boost (`scoring.json`, `boost.json`, D-49).**
- Near-miss tiers (`nearMissTiersM2`): Near miss / Close! / Razor! by gap; points unchanged (R-NM-2).
- Chain pot (`chainPotM2`): chained near-miss points sit in an unbanked pot under the chain counter; banked on window expiry, ticket, finish or reset; lost on any contact. Test: 3 near misses then a scrape within the window → score gains 0 from them; 3 near misses then 4 s clear → pot added once.
- Slipstream (`slipstreamM2`): tuck behind a big vehicle → after `fillSeconds` a small top speed and accel gain, points and boost fill.
- Boost (4.9) moves into M2.
- HUD: pot value under the chain counter; boost meter around the BOOST button; slipstream icon; a lane-ends hint at the two lane drops (T-073 A6).

#### 12.5.1 Drift points and surface penalties (`scoring.json: driftM2`, `surfacePenaltiesM2`; T-125)
Resolves the D-53 deferral: drift points are in M2. Aim: a held slide through a roundabout or a sweeper pays about as much as a good near miss; a flick or a weave pays almost nothing. Assists stay fair: Full assists cap rear slip at 12°, so they earn about a third of an Off-assists slide (as in the big open-road racers, skill earns more; nobody is locked out).
- R-DRF-M2-1 Start. A drift starts when `cars.json: handling.drift` `isDrifting` turns on (rear slip > 10°, speed > 6 m/s) with no contact or reset that tick; it stays on until rear slip ≤ 6° (hysteresis).
- R-DRF-M2-2 Rate. Each tick: 30 (`pointsPerSecond`) × angle factor × speed factor × max(1, chain multiplier) × dt. Angle factor = |rear slip| / 20° clamped to 0.5..2.0 (full at 40°). Speed factor = speed / 25 m/s, at most 1.5 (37.5 m/s). The drift reads the chain multiplier but does not add to the chain or the chain pot.
- R-DRF-M2-3 Bank. A drift that ends cleanly (slip ≤ 6°, speed ≤ 6 m/s, finish line or time cap) adds floor(points) to the score once. A drift shorter than 0.8 s (`minSeconds`) banks 0.
- R-DRF-M2-4 Lose. Any contact (scrape, crash, wreck), a reset, or |rear slip| > 60° (`spinLimitDeg`, a spin) ends the drift with 0. Surface fouls (below) do not end it.
- R-DRF-M2-5 No farming. The 0.8 s minimum and the 10°/6° hysteresis mean a flick never scores; a weave on a straight earns about 11 points/s while losing speed (worse than speed bonus + slipstream), and costs time in Time Trial.
- Test vectors (chain ×1, constant slip and speed; floor applied, ±1 for 60 Hz summation): 0.7 s at any angle → 0. Full assists, 12°, 18 m/s, 3.0 s → 38. Some assists, 25°, 18 m/s, 3.0 s → 81. Assists Off, 35°, 30 m/s, 4.0 s → 252 (×3 chain → 756). Weave slide 15°, 30 m/s, 0.8 s → 21. Any drift passing 61° → 0. Drift 2.0 s then a barrier scrape → 0.
- R-SRF-M2-1 Kerb strike. Each wheel that newly touches a kerb costs 15 points (`kerbStrikePoints`) and emits one `kerbStrike` (wheel order FL FR RL RR); a wheel riding along a kerb counts once until it leaves it. A full crossing (4 wheels) costs 60.
- R-SRF-M2-2 Verge or gravel. While any wheel is on a verge or gravel: 20 points per second (`offRoadPointsPerSecond`), so a 0.5 s excursion costs 10.
- R-SRF-M2-3 Both reset the clean stretch (4.5); neither touches the chain, the chain pot or a drift in progress. The score never drops below 0.
- Feel: drift banked = the drift counter flies into the score like "Chain banked" (12.7); drift lost = the counter greys out and fades, low "dunk", haptic medium 0.12 s; Reduce Motion: the number changes, no fly. Kerb strike uses the "Kerb / rumble" row of 12.7. The drift counter (points and seconds) shows under the chain counter while a drift runs.

**Police.** Shake the Tail is not in M2 (D-51); it is the first item after M3.

### 12.6 Progression hooks in M2
- Pick one of the three starters before a run (D-52); a short stat card (top speed, 0-60, grip, drive) from `cars.json`.
- Best time and medal per section per car class shown on results; leaderboard rules unchanged (ranked = equal tuning).
- Medal first-time Coins become reachable for normal players with the D-46 times; balancer checks the economy target (T-101).

### 12.7 Feel additions (`feel.json: eventsM2`, `continuousM2`)
| Event | Animation | Particles | Sound | Haptic | Camera | Reduce Motion |
|---|---|---|---|---|---|---|
| Accelerate / brake | Body squat / nose dip (`bodyPitchDegPerG`) | none | Engine with virtual gear shifts | none | Pull back / move in | Body motion stays; no camera move |
| Cornering | Body roll (`bodyRollDegPerG`) | none | Tyre squeal from 85% of peak slip | light pulses from 90% | Swing out | No swing |
| Slide / handbrake | Car yaws, tail out | Tyre smoke from 15° rear slip, skid marks | Squeal, handbrake ratchet | light 0.05 s | Look blends to velocity | Smoke stays, no camera blend |
| Near miss tiers | Popup "Close!" / "Razor!" | Air streak | Whoosh panned to side, higher pitch per tier | light / medium | Nudge + FOV kick | Popup fades only |
| Chain banked | Pot flies into score | Sparkle | Bright two-note chord | medium 0.08 s | none | Number changes, no fly |
| Chain lost | Pot shatters | Pieces fall | Low "dunk" | medium 0.12 s | none | Pot greys out |
| Slipstream | Wind streaks round the car | Streaks | Wind hush, then rush | light | FOV +2 | No streaks, no FOV |
| Boost ready | Button glows | none | Rising tone | light | none | Glow steady |
| Kerb / rumble | Wheel judder | Dust puff | Rumble | light pulses | 0.01 m shake | No shake |
| Barrier scrape | Body wobble | Sparks along the contact | Scrape | light 0.1 s | 0.02 m shake | No shake |
| Lane ends ahead | Hint card 2 s | none | Soft chime | none | none | Same |

### 12.8 M2 scope and later list
| Feature | M2 | Later (milestone) |
|---|---|---|
| Driving model, assists, handbrake, collisions (12.1) | ✓ | Wet roads (weather) |
| Controls changes (12.2) | ✓ | Mirror layout (v1) |
| Camera and speed effects (12.3) | ✓ | Far chase, bumper, look back (v1) |
| r1s1 road features 1 to 16 (12.4) | ✓ geometry and simple furniture | Final materials, buildings, lighting (M3) |
| Pace Time Trial, new medals and penalties | ✓ | |
| Platoon traffic and predictability | ✓ | |
| Near-miss tiers, chain pot, slipstream, boost | ✓ | |
| Drift points, kerb and verge penalties (12.5.1, resolves D-53) | ✓ | |
| Starter car pick | ✓ | Buying cars, upgrades, XP, cosmetics (v1) |
| Shake the Tail (police) | | First after M3 (D-51) |
| r1s2, other routes, Clean Licence, Free Roam, Goals, ads, IAP | | v1 as in 9.2 |

## 13. Milestone M3.2 (player feedback)

Source: the user's phone check of m3.1 (D-P32). Tasks: T-146 cameras, T-147 walls, T-148 grip, T-149 roads, T-150 GPS. Every number is a tuning key; new blocks end in `M32`. Where a rule here conflicts with sections 4 or 12, this section wins.

**Decisions (designer, T-145).** D-M32-1: the only drift input is the existing HANDBRAKE button; no new button. D-M32-2: grip mode replaces the tyre model whenever the handbrake has not started a drift, at every assist level (assists now only shape drifts). D-M32-3: grip rises with speed above 25 m/s so 100 mph corners feel planted; the 20 m/s skidpad targets are unchanged. D-M32-4: the GPS is called **Roodle**, with a pigeon mascot, Pip. D-M32-5: the GPS never shows a mobile van earlier than the existing 300 m warning, so the van stays a test of attention. D-M32-6: the GPS is hidden during the first-run tutorial (one thing at a time).

### 13.1 Grip: M1-like, no slide from steering (`cars.json: handling.gripModeM32`)
- R-GRIP-1 Grip mode. While `driftLatch` is off, the car is in grip mode. Rear slip is clamped to `maxRearSlipDegWithoutDriftInput` (3°), and sideways velocity decays with `sideSlipDecaySeconds`. The yaw rate is the kinematic one, v × tan(wheel angle) / wheelbase, capped at lateralLimit / v. lateralLimit = `gripG` × g × aero × `highSpeedGrip` factor × surface grip. Asking for more than the limit makes the car run wide. It never rotates past the path.
- R-GRIP-2 High-speed grip. The factor is 1.0 up to `highSpeedGrip.startMps` (25 m/s) and rises linearly to `fullFactor` (1.25) at `fullMps` (45 m/s). Example: Nippy at 100 mph (44.7 m/s) has 0.95 × 1.10 × 1.25 = 1.31 g, so the tightest full-speed curve is a 155 m radius.
- R-GRIP-3 Drift input. The latch turns on when HANDBRAKE is held at or above `handbrake.minSpeedForSlideMps`. It stays on while `isDrifting` or while the handbrake is held. When it ends, grip mode blends back over `driftLatch.regripSeconds` (0.35 s). Power oversteer and lift-off oversteer happen only while the latch is on. The R-DRV-M2-9 handbrake, the assist caps and drift points (12.5.1) are unchanged.
- R-GRIP-4 Feel. From `understeerCueFromFractionOfLimit` (90%) of the limit, use the 12.7 Cornering row: squeal and light pulses. Body roll stays.
- **Acceptance (T-148):**
  - (a) Nippy, Saunter, Errand and ranked tuning, at 30 to 130 mph in 5 mph steps, held 3 s each, under these inputs: full lock left and right; full lock with full throttle; with full brake; with a lift-off mid-corner; and a 2 Hz full-lock weave. |rear slip| ≤ 3.0° on every tick, `isDrifting` never turns on, and the yaw rate never exceeds lateralLimit / v + 1%.
  - (b) Full lock at 30 m/s reaches ≥ 95% of lateralLimit within 0.5 s.
  - (c) The handbrake drift-entry targets in `starterTargets` still pass, and the existing drift tests stay green.
  - (d) After the handbrake is released with no steer, rear slip is ≤ 3° within 1.0 s at every assist level.
  - (e) The R-DRV-M2-12 lane change (half drag at 30 m/s, 1.0 to 1.6 s) still passes.

### 13.2 Wall contact: glance off, never pinned (`cars.json: contact.wallM32`)
- R-WALL-1 Speed kept. The approach angle is measured between the velocity and the wall tangent. Speed after = pre-impact speed × `retainedSpeedByAngle` (linear between points). A glance (≤ `glanceMaxDeg`, 20°) keeps 85 to 95%. At 45° the car keeps 55%. A head-on hit (≥ `headOnFromDeg`, 60°) loses 70 to 85%: the car bounces straight back at `headOnBounceFraction` × closing speed, at most `headOnBounceMaxMps`.
- R-WALL-2 Direction. Below 60° the new velocity runs along the wall, turned `deflectAwayDeg` (3°) away from it, and the heading eases to it over `alignSeconds`.
- R-WALL-3 Never pinned. The same tick, the car is moved out of the wall to `separationMetres`. No into-wall velocity survives the tick. While touching, only the into-wall component is removed, so drive along or away from the wall is never scrubbed. The old per-tick `barrier.blockedSpeedScrubFactor` (0.97 per tick, which kept 16% of speed per second and pinned the car) is retired. Rubbing costs `rubDecelMps2` (1.5 m/s²). Below `lowSpeedFrictionlessBelowMps` the wall has no friction and does not resist yaw.
- R-WALL-4 Classification. Scrape, crash and wreck still use the normal closing speed (12.1.4). A head-on wall hit above 20 m/s normal is still a wreck with respawn.
- **Acceptance (T-147):**
  - (a) 30 m/s at 10° → 27.0 m/s ±0.3 just after contact. 30 m/s at 20° keeps ≥ 25.5 m/s. 30 m/s at 45° → 16.5 m/s ±0.5.
  - (b) The grid of 30, 70 and 110 mph at 10°, 30° and 60°. Throttle plus full steer away frees the car (no contact for `barrier.clearSeconds`, moving away at ≥ 2 m/s) within `unpinMaxSeconds` (0.5 s) of control returning (after `controlLossSecondsOnCrash` if it was a crash). Above 60° the limit is `unpinHeadOnMaxSeconds` (1.0 s). Reverse frees the car within 0.5 s at any angle.
  - (c) At rest, nose against a wall at 30°, throttle plus steer away frees the car within 0.5 s.

### 13.3 Speed cameras: flash at the line (`enforcement.json: fixedSpeed`, `mobileVan`)
- R-CAM-M32-1 Fixed and average-speed gantries. The trigger line is perpendicular to the carriageway through the camera post's position. The rendered camera prop stands within 1.0 m (route distance) of that line. The speed check, the offence, the flash (at the prop's lens, `flashSeconds`) and the ticket card all happen on the tick the car's front bumper crosses the line, using the speed on that tick. Nothing happens before the line.
- R-CAM-M32-2 Mobile van. The van's line is perpendicular to the carriageway through the van's rear window (the camera). `detectionRangeMetres` (150 m) becomes only the line-of-sight window: the car must be in clear sight on at least one tick of the last 150 m before the line. The speed is measured, and the flash fires from the van's rear window, on the tick the front bumper crosses the van's line. The 300 m warning and the beeps are unchanged. The HUD camera warning clears on the crossing tick.
- R-CAM-M32-3 Feel is unchanged (8 / 12.7). If the prop is off screen at the crossing tick, the ticket card still shows and the flash is skipped.
- **Acceptance (T-146):**
  - (a) For a fixed camera and a van, over speeds 30 to 110 mph, the flash's first tick has the front bumper within [0, +2.0 m] past the line, never before it.
  - (b) An over-limit car that slows below the tolerance before the line gets no offence.
  - (c) A legal car that speeds up just before the line gets one offence.
  - (d) Prop-to-line distance ≤ 1.0 m for every camera record on r1s1.
- **Tuning keys needed in `enforcement.json` (not in this task's paths, so the producer routes them):** `mobileVan.measureAt: "vanLine"`, `lineCrossToleranceMetres: 2.0`, `propToTriggerLineMaxMetres: 1.0`. Until they exist, use these values.

### 13.4 GPS: Roodle (`hud.json: gpsM32`)
**Identity.** Name: **Roodle** (`gpsM32.name`), made from "route" and "doodle". Mascot: **Pip**, a round cartoon pigeon in a flat cap (London). Look: cartoony, rounded and friendly. Cream panels, plum primary, sunny-yellow highlights, a 3 pt dark outline, 20 pt corners and the system rounded font (`style`). Banned: cyan or light-blue panels, speech-bubble shapes, any ghost or blob mascot, any icon copied from a real nav app, and any name close to a real one. Security-compliance clears the name, mascot, colours and icons (T-150). Art-audio draws Pip and the icon set from scratch, and makes an original two-note "boop-bip" chime.

**Parts (all slice).**
| Part | What it shows | Rules |
|---|---|---|
| Turn banner | Manoeuvre arrow, distance, road name | Shows the next manoeuvre within `banner.lookaheadMetres` (1 mile), else "Continue on A406" with the distance to the finish. Distance format: miles to 1 decimal at or above 402 m (0.25 mi), yards rounded to 10 below that, "Now" under 46 m (50 yd). Chime at 805 m and 274 m (0.5 mi, 300 yd). Pulses once at 274 m. A "then" mini-arrow shows when the following manoeuvre is within 150 m of the next one. Pip points the way on each new manoeuvre. |
| Mini-map | Heading-up circle: route line (plum with a white casing), other roads (pale lilac), player puck, finish flag, up to 4 hazard badges | Radius 250 m at or below 30 mph, rising linearly to 600 m at 90 mph, smoothed over 0.6 s. Player at 30% from the bottom. No traffic shown. Redraw at 10 Hz, player marker at 30 Hz. |
| ETA pill | "1.8 mi · 2:10" | Remaining route distance plus time = remaining ÷ speed smoothed over 5 s. Shows "--:--" below 5 m/s. Refreshes at 2 Hz. |
| Alert chip | The nearest hazard ahead: icon badge + distance (+ limit for cameras) | Kinds and ranges in `alerts.maxRangeMetres`: fixed and average cameras 1000 m, van 300 m, police 600 m, lane ends 500 m, roadworks 1000 m. Player's carriageway only. Hidden while the existing upper-centre camera warning shows the same camera (no duplicates). Badges use the status warning colour plus a distinct icon shape (colour-blind safe). |
| Off route | "Turn around" banner | After 20 m on a side road. Clears on rejoining. |
| Lane guidance strip | Lane arrows under the banner at lane drops | v1 |
| Voice prompts | Spoken directions | later |

**Layout (`gpsM32.layout`).** Top-left stack inside the safe area: banner right of pause; mini-map under the banner at the left edge; ETA pill under the mini-map; alert chip right of the mini-map. iPhone landscape: banner 236 × 64 pt, mini-map 116 pt. iPad (landscape and portrait): 320 × 76 pt and 180 pt. Sizes use @ScaledMetric up to `maxScale`. The banner ends at least 12 pt before the timer's left edge: the road name truncates first, then the banner shrinks to arrow + distance (150 pt). The stack never overlaps the items in `neverOverlaps` or the player car. Touches pass through it, so the left-half steer zone still works under it. The pause and Skip buttons keep their places. Settings: "Sat nav" and "Mini-map" toggles, default on. VoiceOver reads the banner ("Keep left in 300 yards"). Reduce Motion: no bob, pulse or zoom easing; Pip shows still frames.

**First run.** Hidden during the first-run tutorial. On the next run it fades in with the tip "Roodle shows the way" for 2 s.

**Feel.**
| Event | Animation | Sound | Haptic | Reduce Motion |
|---|---|---|---|---|
| New manoeuvre | Banner slides in 0.2 s, Pip points | none | none | Instant swap |
| 0.5 mi / 300 yd | Banner pulse 0.3 s at 300 yd | Boop-bip chime | light at 300 yd | No pulse |
| Hazard enters range | Chip pops in 0.2 s, badge on map | Soft tick | none | Fade in |
| Finish | Pip waves 1 s | none | none | Still frame |
| Ticket | Pip covers his eyes 1 s | none | none | Still frame |

**Data the GPS needs from the game (for the architect's contract; T-150).**
- Static per section: the route polyline (world metres, plan view), the polylines of other drivable roads near the route and side roads up to their blocks, the finish point, and road names from OSM `name`/`ref` (brand names stripped, as for shops).
- Per tick (or 10 Hz): player position, heading and speed; route distance and remaining distance; `onRoute` (false after 20 m off route).
- Next manoeuvre and the one after it: kind (`banner.manoeuvreKinds`), distance ahead along the route, road name, and lane info (v1). They are derived from the level's route data: a diverge where the route continues gives keep left/right; a slip exit gives exitLeft/Right; a lane drop in `lanesByStretch` gives laneEndsMove*; the finish gives finish. No hand-authored list.
- Hazards ahead, sorted by distance: id, kind (`alerts.kinds`), route distance ahead, world position, and the limit in mph for cameras. Only on the player's carriageway, only within the ranges above, and vans only once placed and within 300 m. All deterministic from existing run state; the GPS adds no randomness.
- Acceptance: on r1s1 at route distance 1500 m, the banner reads lane ends / move right at 250 m (the 1750 m lane drop) ±1 tick of distance. The ETA at a steady 22.35 m/s with 2235 m left reads 1:40 ±1 s. On every device size in the gate's simulator list, the stack overlaps no `neverOverlaps` item (UI test with frames).

### 13.5 Roads: UK markings, asphalt and crispness (`world.json: roadLookM32`)
Budget £0: a procedural shader, optionally with CC0 detail textures (ambientCG or Poly Haven), credited in `docs/CREDITS.md`. Diagram numbers follow TSRGD 2016 Schedule 11 and the Traffic Signs Manual Chapter 5. T-149 checks each against the gov.uk PDFs and sets `verified` (as in 12.4).

| Marking | Urban (≤ 40 mph) | High speed (41 to 70 mph, incl. A406 50 mph stretches) | Motorway |
|---|---|---|---|
| Lane line (1005 / 1005.1) | 2 m mark, 7 m gap, 100 mm | 3 m mark, 9 m gap, 100 mm | 3 m / 9 m, 150 mm |
| Edge line (1012.1) | continuous 100 mm | continuous 150 mm | continuous 200 mm, raised rib on the hard-shoulder side |
| Lane drop / junction (1010) | 1 m / 1 m, 150 mm | 1 m / 1 m, 300 mm | 1 m / 1 m, 300 mm |
| Hatching | Chevrons (same-direction splits, 1042) or diagonal (opposing, 1040) at 45°, 150 mm stripes every 2 m, 150 mm boundary | 300 mm stripes every 5 m | as high speed |
| Arrows (lane-drop deflection 1014, ahead 1038) | 6 m long | 9 m long | 9 m long |
| Hard shoulder | none | none | 3.3 m wide outside the 200 mm edge line |

- Lane drops: 3 deflection arrows 40 m apart, the first 150 m before the taper. The lane line becomes the wide 1010 line from 200 m before the taper to its end. The lane-ends sign stays at 200 m (12.4 item 8).
- Studs: as `roadFurnitureM2.roadStuds`.
- Marking paint: `#F2F2EE`, alpha 0.80 to 1.00 from wear noise, plus 10% extra wear in the wheel tracks.
- Asphalt (`asphalt`):
  - Colour: new `#36373A` or worn `#4A4B4E`, picked per OSM way (60% worn).
  - Aggregate noise: a 0.5 m and a 4 m layer.
  - Two darker wheel tracks per lane (±0.9 m from the lane centre, 0.6 m wide, 8% darker).
  - Patch repairs: 0.6 per 100 m, 2 to 6 m long, ±6% tone.
  - Crack-seal lines: 1.5 per 100 m.
  - A transverse joint where OSM ways meet.
  - Visual seed = OSM way id, never the run seed.
- Crispness (`crispness`): from the chase camera on iPhone 17 Pro, lane dashes stay distinct out to 120 m and edge lines unbroken out to 200 m. Zero z-fighting pixels in 3 frame captures (decals lifted 0.01 m, or markings drawn in the road shader with derivative antialias). 8× anisotropic filtering. Shimmer test: driving lane 1 of r1s1 at 31.3 m/s for 3 s, the mean frame-to-frame luminance change of marking pixels beyond 60 m stays under 10%. Road GPU cost ≤ 2.0 ms per frame.
- **Acceptance (T-149):** at 3 spots (300 m flyover, 1750 m lane drop, 4751 m on-slip nose), each marking measured in the top-down render is within 5% of the table, and a before-and-after screenshot pair is saved for each spot.

| M3.2 feature | Scope |
|---|---|
| Grip mode, wall contact, camera line, road markings and asphalt | slice (M3.2) |
| Roodle: banner, mini-map, ETA, alert chip, off route | slice (M3.2) |
| Roodle lane guidance strip | v1 |
| Roodle voice prompts | later |
