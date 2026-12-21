# T-124 wire new car models (gameplay-engineer)
Done: model mapping, wheel spin and steer, lamps, body pitch and roll, detailed models for the player and nearest 2 cars (worst draws about 140), VehicleMergeTests re-pin, RunSessionTests ModelTests estate -> traffic_estate.
Verified after merging main: build-for-testing ok on iPhone Air (VehicleLineupDebug and its DEBUG hook compile); GameWorldTests (includes RunSessionTests) 96/96 pass.
Screenshot: docs/reports/screens/T-124-traffic.png, `-uiFreshSave YES -vehicleLineup YES`, no HUD, four traffic models.
Not run: scripts/gate.sh (by instruction); GameCore/GameUI suites not re-run.
