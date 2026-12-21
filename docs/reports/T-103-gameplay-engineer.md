# T-103 GameCore part (gameplay-engineer)

Built: drift scoring (`Scoring/DriftScoring.swift`), kerb and off-road penalties with the `kerbStrike` event (`Scoring/SurfaceScoring.swift`), `CoreTuning.redlineRpm` for the HUD (`Scoring/HUDTuning.swift`), `RunSession` passes `redlineRpm:` at its 3 snapshot sites.

## Rules (as built)
- Drift starts when `dynamics.isDrifting` turns on (thresholds already in `cars.json: handling.drift`); `driftStarted`, then `ScoreState.drift` runs each tick.
- Points per tick = pointsPerSecond x angleFactor(rear slip / 20 deg, 0.5..2) x speedFactor(speed / 20 m/s, 0..2) x chain multiplier x dt.
- Ends `banked` when slip falls below the exit threshold, or the run ends by finish line or time cap (emitted before `ended`). Ends `lost` on any contact, reset, or rear slip over 75 deg (spin). A drift shorter than 0.4 s banks 0.
- Kerb: one `kerbStrike` per wheel that newly reaches `.kerb` (wheel order FL FR RL RR); costs points per wheel; clean stretch resets. Verge/gravel under any wheel costs points per second and resets the clean stretch. Score never drops below 0.
- Near-miss scoring already existed (T-026); a test now proves one pass scores once.
- Golden digest of a no-drift weaving run is pinned (7850485502497423028, taken before any change) and unchanged.

## Proposed tuning keys (designer to add; code uses `.standard` defaults until then)
`scoring.json`:
```
"driftM2": { "pointsPerSecond": 40, "referenceAngleDeg": 20, "angleFactorMin": 0.5, "angleFactorMax": 2,
             "referenceSpeedMps": 20, "speedFactorMax": 2, "minSeconds": 0.4, "spinLimitDeg": 75 },
"surfacePenaltiesM2": { "kerbStrikePoints": 20, "offRoadPointsPerSecond": 10 }
```
The GDD (12, D-53) defers drift points and has no kerb/verge points penalty, so all of these numbers are my proposals.

## Known gaps
- A run ended inside `stepRunning` (speed-camera offence) or by `quit()` cannot emit `driftEnded` before `ended` from my paths. The offence case banks the drift the same tick, after `ended`; `quit()` (Simulation.swift) leaves it open. Fix needs a small edit in Simulation.swift / Simulation+Running.swift.
- Chain pot (`chainPotM2`) and near-miss tiers are not part of this task and are not implemented.
- Kerb wheel positions in `kerbStrike` use fixed fractions of the car size (feel only).
- Digest note: `ScoreState.drift` is nil without a drift, so existing digests hold.
