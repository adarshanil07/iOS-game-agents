# T-024b Traffic: opposing carriageway, signals, slice gaps (gameplay-engineer)

Done in Packages/GameCore/Sources/TrafficAI and Tests/TrafficAITests.

- Opposing carriageway (R-TRF-1..3 on both roads): `TrafficRoadTags.opposing` (new, default empty) maps a route road to its opposing roads. The simulation (T-023) must pass `RoadGraph.opposingRoads` into the tags; the initialiser signature `TrafficDirector(tuning:mphToMps:tags:)` is unchanged. The player's position on the opposing road is matched by sampling lane 0 (full scan every 30 ticks only while unmatched, otherwise a +-12 m local search). Oncoming cars spawn ahead (smaller distance), drive towards the player and despawn behind. The 40-vehicle cap is shared.
- Signals (R-TRF-4): a car caches `signal(controlling:)` when it joins a road or lane. Red and red-amber stop at the line like a parked leader (minGap + v*headway); amber stops only if comfortable braking allows; a car that cannot stop even at maxBrake, or is already past the line, goes on.
- R-TRF-8: sizes only from `sizesMetres`; the placeholder table is removed and a missing size throws. R-TRF-9: `following.accelMps2` limits speed-up. R-TRF-10: `laneChange.laneOwnershipThreshold` replaces 0.5. Both validated.
- Cars on a road the player has left now despawn when far away and out of view.

Open items for the producer
- TrafficAITests cannot depend on RoadNetwork (Package.swift is architect-owned), so r1s1 is not tested here. Tests use synthetic `DualRoad`. An r1s1 test (signals, opposing) belongs in GameCore integration, after T-022b fixes `signal(controlling:)`.
- `TrafficDirector.medianAllowanceMetres` (12 m, how far apart two carriageways may be and still count as beside the player) is a constant; the designer may move it to traffic.json.
- Not modelled (not in GDD 4.3): horns, siren pull-over, parked cars.

## Fix round 1: DrivingR1S1Tests cam1/cam2 after merging T-023

Root cause: traffic is right, the test bot was wrong. Since T-024b, same-direction traffic obeys signals and queues
(GDD 4.3). The T-023 lane bot never looked at other vehicles; at 70 mph it ran into a car stopped at a red light
near 3.86 km and sat pushing it (dozens of `crash` contacts with v34 at one spot), so progress stopped at 3857 m.
On main the traffic never stopped, so the bot got through.

Fix (test only, Packages/GameCore/Tests/GameCoreTests/DrivingR1S1Tests.swift): `driveRoute` now passes the bot input through
`yieldingToTraffic`, which brakes to a halt when any vehicle is in the lane ahead inside the stopping distance. The
camera assertion is strengthened, not lowered: the bot must now reach routeLength - 60 m (past cam1 and cam2),
instead of 4500 m, and still no cam1/cam2 flash, ticket or warning. No TrafficAI change.
