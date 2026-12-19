# T-052 DEBUG autopilot reaches the finish
- RunSession.autopilotInput now follows the route roads (RoadGraph.sections routePath.roads, lane 1), tracking progress along the lane like the GameCore RouteFollower, so it never takes a slip road.
- Speed: 90 percent of the tightest posted limit over the next 40 m (cap 22 m/s), brakes if over; no camera flashes.
- Stops for any vehicle in its lane inside the stopping distance and for non-green signals before the stop line.
- All of it (autopilot, autopilotRoad, autopilotProgress and their reset in restart) is inside #if DEBUG, so it is compiled out of Release.
- Test: RunSessionTests.autopilotFinishes, vanSeeds 11 and 987654, 20 ticks/s frames: both .finished at 282.45 s simulated (about 19 s wall). Only 2 crash penalties (kerb scrapes near tick 12094 and 12361); no camera or red-light fines.
- UI test wait: allow about 285 s simulated after GO (plus the 3 s countdown); real time is the same, 1x speed.
