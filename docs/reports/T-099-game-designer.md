# T-099 Handling tuning keys (game-designer)

Owner: game-designer. Branch t099-handling. Not committed (producer commits).

## Changed
- `data/tuning/cars.json` only. `controls.json` unchanged: every key `SteeringM2Tuning` reads (inputCurveExponent, lockFractionPerSecond, returnFractionPerSecond, minSteerDegreesAtSpeed, lateralOverdrive) already exists.

## Keys added (all under `handling`, nesting matches HandlingTuning.swift in T-095)
All values equal the current code defaults in HandlingParams.swift, so behaviour and the T-095 tests do not change. GDD 12.1 sets none of these numbers, so nothing overrides them.

| Key | Value | Note |
|---|---|---|
| tyres.wheelspinDriveLossFraction | 0.15 | + `_wheelspinRule` |
| handbrake.rearBrakeCapFractionOfPeak | 0.6 | rule added to handbrake `_rule` |
| handbrake.steerBoostAtSpeed | 3.0 | see issue 1 |
| assists.casual.stabilityMomentGain | 8 | + `_casualExtraRule` |
| assists.casual.stabilityOnsetFraction | 0.5 | = the "half of maxRearSlipAngleDeg" already in assists `_rule` |
| assists.casual.tractionAllowanceFraction | 0.6 | |
| body.trackWidthFractionOfWidth / yawInertiaScale / surfaceProbeHalfTrackFractionOfWidth | 0.85 / 0.95 / 0.42 | new block + `_rule` |
| barrier.blockedSpeedScrubFactor / clearSeconds / rubDecayPerSecond / rubMaxSineOfAngle | 0.97 / 0.3 / 0.25 / 0.35 | new block + `_rule` |
| gearbox.* | [0.2,0.36,0.54,0.76,1.0], idle 900, redline 6500, up 6000, down 2600, shift 0.12 s, drive 0.2 | new block + `_rule` |
| drift.enterSlipAngleDeg / exitSlipAngleDeg / minSpeedMps | 10 / 6 / 6 | new block + `_rule` |
| trafficMassKg | same 9 types and values as traffic.json massKgByType | see issue 2 |

Notes live in `_`-prefixed sibling keys (decoders ignore unknown keys). `trafficMassKg` is decoded as `[String: Double]`, so its note sits outside it as `handling._trafficMassKgNote`.

## Decisions
- **Dead keys** `contact.crashSpeedRetainedFraction`, `contact.crashSpinSeconds`: **marked, not removed.** `CoreTuning.swift:86-87` decodes them as non-optional `Double`, so removing them now would fail tuning load. Added `contact._deprecated`. Remove keys and fields together in T-100 (already listed there by T-090).
- **Drift-entry window:** the test used saunter 0.4 s x 1.25 = 0.5 s; the model reaches 15 deg in about 0.47 s. **Target changed to 0.5 s** (`starterTargets.saunter.driftEntry`), same as Nippy. A 70 ms difference cannot be felt and is not part of the saunter's identity (its difference is the rear-drive power slide at pro, which stays). Follow-up for test owner: drop the `* 1.25` and read 0.5 s straight, so data and test agree.

## Issues for the producer
1. `PlayerDynamics.swift:301` comment says the handbrake flick is "twice the usual wheel angle", the default is 3.0. I kept 3.0 (the tested behaviour). Engineer should fix the comment.
2. Traffic masses now exist twice (cars.json `handling.trafficMassKg`, traffic.json `massKgByType`, values identical). GDD 12.1.4 names traffic.json as the source. Recommend HandlingParams reads `traffic.json: massKgByType` and the cars.json copy is deleted in T-100. Until then a balancer must change both.
3. `upgrades.perLevelEffect.tyres.crashSpeedRetainedPercent` (5% per level) has no effect under M2 because crashSpeedRetainedFraction is dead. Tyre upgrades still give gripPercent 2, so they are not worthless, but the shop text must not promise crash protection. Proposed replacement for T-100 (balancer to confirm): `controlLossSecondsPercent: -5` per level (shorter loss of control after a crash). Not applied here.
