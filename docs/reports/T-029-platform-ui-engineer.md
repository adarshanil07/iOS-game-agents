# T-029 Saves and feel (platform-ui-engineer)

## Delivered (Packages/GameServices only)
- `Saves/FileSaveStore.swift` actor `FileSaveStore: SaveStore`; `Saves/SaveSupport.swift` (SaveLimits, SaveError, SaveRepair, SaveMigrator, SaveEnvelope, KeychainSaveKeyStore, SaveKeyStoring).
- `Feel/FeelTuning.swift` (feel.json types, `FeelPlanner` pure mapping), `Feel/FeelPlayer.swift` (`FeelPlayer: FeelPlaying`), `Feel/FeelOutputs.swift` (Core Haptics, synthesized placeholder audio, `FeelPlayer.live`).
- Tests: `SaveStoreTests` (12 incl. tampered MAC, restore with different key = 0 repairs, Keychain failure no key/no write, out-of-range Coins, missing file, corrupt JSON +/- backup, migration step, newer format), `FeelTests` (11).

## Save design
- Envelope `{formatVersion, payload (sorted-key JSON text as a string), mac}`; payload is a string so the MAC covers exact bytes.
- Load order: primary (any MAC) then backup. MAC failure + decodable = restore: keep values, per-field range repair, re-sign, no report. Keychain `.notFound` creates a key (restore on new device); `.unavailable` loads read-only, creates and writes nothing, `save` throws `keyUnavailable` until the Keychain answers.
- A file with `formatVersion` newer than known is never overwritten (`unsupportedNewerFormat`).
- Out-of-range fields reset to fresh defaults individually (coins/xp to 0, unknown cars dropped, impossible times nil, settings to defaults).

## Needs from others
1. **Architect/designer:** `economy.json` has no Coins cap or XP cap, and no per-section minimum physical time exists as data. `SaveLimits` takes them as required inputs (no defaults, no literals). T-031 must build `SaveLimits` from tuning; a coin cap and minimum time need adding to tuning.
2. **Architect (Package.swift):** GameServices does not depend on WorldAssets and WorldAssets has no sounds. FeelPlayer therefore uses synthesized placeholder cues (`PlaceholderSynth`); real files need the dependency plus art-audio assets, then swap in `SynthFeelAudio`.
3. **Consumers (T-031/T-027):** `FeelPlayer.onVisualEffect` delivers Reduce-Motion-adjusted shake, FOV kick, flash, slow-mo and popup values; `speedState(speedMps:)` gives speed lines/blur. `FeelPlaying` has no reduce-motion setter, so use the concrete `setReduceMotion` / `setEffectsVolume`. "Accelerating" and "high speed" are the continuous engine-pitch and wind layers driven from the HUD speed.
4. Save changes: security-compliance review required (saves/Keychain).
5. App target must pass a Keychain service string (for example the bundle id) to `KeychainSaveKeyStore`; Keychain and haptics are not exercised in unit tests (fakes), only on device.

## Fix round 1 (review musts 1-2, shoulds 3-6, 8)
- Must 1: `load` blocks on a newer-format file in either slot; `write` refuses to replace a newer primary (covers save-before-load). Test added.
- Must 2: SynthFeelAudio requeues loops on engine configuration change, session interruption and engine restart; observers removed in deinit.
- Should 3: `FeelPlayer.warmUp()` / `FeelAudioOutput.warmUp()`. App must call it at load (App/ is not in this task's paths).
- Should 4: Reduce Motion read only when cues exist; `updateContinuous` skipped when running, 1/64 speed step and high flag are unchanged.
- Should 5: CoreHapticsOutput stopped/reset handlers and cached running state.
- Should 6: `heatChanged` gives `heatUp` only when heat rises. `caughtMeterTick` (no game event) and `uiTap` (menu code) stay unmapped, documented in FeelPlanner.
- Should 8: tests read feel.json values; haptics and synth audio tests added. Should 7 left for the designer.

## Fix round 2 (security shoulds 1, 2, 3, 5)
1. `FeelAudioOutput.needsContinuousRefresh` (default false; `SynthFeelAudio` sets it when loops are requeued). `FeelPlayer.react` resends the continuous update when it is true, so loops resume at a steady speed. Test added.
2. `KeychainSaveKeyStore.interpret`: a stored key that is not 32 bytes is deleted and reported `.notFound`. Test added.
3. `write()` refuses to rotate when the backup is a newer-format file. Test added.
5. `kSecAttrSynchronizable: false` is in the base Keychain query.
Should 4 (save.corrupt.json) skipped.
