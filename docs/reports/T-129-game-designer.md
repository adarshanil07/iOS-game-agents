# T-129 game-designer: tuning keys for device tier and sensitivity range
Owner: game-designer

## Keys to wire (platform-ui-engineer)

`data/tuning/graphics.json` (new file; it may need adding to whatever bundles tuning into the app, like hud.json via UITuning):
- `deviceTier.highTierModels`: [String], model identifiers (utsname.machine) that get `.high`.
- `deviceTier.minPhysicalMemoryGBForHigh`: 7 (GiB, i.e. x 1024^3 bytes; the same as the current `7 * 1024 * 1024 * 1024`).
- `deviceTier.defaultTier`: "low"
- `deviceTier.tiers`: ["low", "high"], the valid values for defaultTier.

Rule (replaces `QualityApplier.detectDeviceTier`): model in highTierModels -> high; else memory >= min x 1024^3 -> high; else defaultTier.
The allowlist is iPhone16,1-16,2, iPhone17,1-17,5 and iPhone18,1-18,5. All of them have 8 GB, so today's result is identical to the memory-only rule. On the simulator, machine is "arm64"/"x86_64", so the memory rule applies there, just as it does now. If the file is missing or unreadable, fail to the current behaviour (memory 7 GiB, default low).

`data/tuning/controls.json`:
- `steeringM2.sensitivityRange.min`: 0.5
- `steeringM2.sensitivityRange.max`: 2.0
- `steeringM2.sensitivityRange.default`: 1.0

These replace `InputProcessor.sensitivityRange` (0.5...2.0) and `standardSensitivity` (1.0), and the literal `min(max(s, 0.5), 2.0)` in `SaveRepair.repairSteering` (the empty-options branch). Use one shared source for both (acceptance). Existing `steeringM2.sensitivityOptions` [0.8, 1.0, 1.25] and `defaultSensitivity` 1.0 are unchanged and lie inside the range.

## Not done here
I had no shell in this run, so `python3 -m json.tool` and the commit were not run. Both files were written by hand to valid JSON (2-space style, `_`-prefixed notes).
