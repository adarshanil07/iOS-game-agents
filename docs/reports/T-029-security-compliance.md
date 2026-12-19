# T-029 security review (saves and feel, after fix round 1)
Owner: security-compliance · Date: 2026-12-19 · Diff: build/review/T-029.diff (worktree commit 61250ff)
Verdict: **approve** · 0 must · 5 should · 3 conditions carried to later tasks

## Checklist

| Item | Result | Notes |
|---|---|---|
| HMAC envelope | pass | HMAC-SHA256 (CryptoKit) over the exact payload string; verify uses `isValidAuthenticationCode` (constant time). Sorted-key encoding. |
| Key generation and storage | pass | 32 bytes from `SecRandomCopyBytes`; Keychain generic password, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, not synchronizable (default). `create()` never overwrites (`SecItemAdd`, duplicate → `.unavailable`). |
| Key not in file, logs or network | pass | No logging, `print`, `Logger` or networking anywhere in GameServices sources. Key only in memory during sign/verify. |
| Fail closed on Keychain failure | pass | `.unavailable` → no key created, no re-sign, no write; `save` throws `keyUnavailable` and retries later. Test `failedKeychainReadNeverCreatesKeyOrWrites`. |
| Restore is not tampering (§9, T-003 M4) | pass | MAC failure + decodable payload → keep values, range-repair only, re-sign, no report. Required test `validSaveLoadedWithDifferentKeyHasZeroRepairs` present. Re-sign only from the primary slot and never when a newer file exists. |
| Per-field repair, no wipe | pass | Coins, XP, owned/selected car, best times (non-finite or below minimum), negative points, control scale, volumes (NaN-safe), colour-blind mode each reset individually and reported. |
| SaveLimits from data | pass (pending T-035) | No literals or defaults in `SaveLimits`; caps and minimum time are required inputs. T-031 builds them, T-035 adds them to tuning. |
| Atomic write and backup | pass | tmp → `replaceItemAt`; only a readable primary becomes the backup. File protection `completeUntilFirstUserAuthentication`. |
| Newer-format files never overwritten | pass | See code-review must 1 below. |
| PII / network | pass | None. Save stays on device (matches privacy label row "Save file"). |
| Privacy manifest | pass, no change | No required-reason API used: no `UserDefaults`, no file timestamp attributes (`creationDate`, `modificationDate`, `attributesOfItem`, `stat`), no boot time, no disk space. `App/PrivacyInfo.xcprivacy` keeps an empty `NSPrivacyAccessedAPITypes`. Any later task that adds one of these must add the reason code. |
| Audio session | pass | `.ambient` + `.mixWithOthers`: respects the silent switch, never interrupts other apps' audio, no background audio. Reactivates only after an interruption ends. |
| Haptics | pass | Honour the in-game toggle; no-op without hardware. |
| Third-party code | n/a | Apple frameworks only. |

## Code-review musts

1. **Fixed.** `load` sets `blocked = .unsupportedNewerFormat` whenever either slot is newer; `write()` re-reads the primary and refuses to replace a newer one (covers `save` before `load`). Test `newerPrimaryWithReadableBackupIsStillNeverOverwritten` covers both paths.
2. **Fixed.** `SynthFeelAudio` observes `AVAudioEngineConfigurationChange` (scoped to its engine) and `AVAudioSession.interruptionNotification`, requeues loops and clears `loopsStarted`; `ensureRunning` requeues after a restart; observers removed in `deinit`. Residual gap in should 1.

## Should (not blocking)

1. `FeelPlayer.react` skips `updateContinuous` when the quantised key is unchanged, so after an interruption or route change at a steady speed (for example held at top speed, step 64) the engine and wind loops stay silent until speed changes. Fix: have `SynthFeelAudio` reset expose a signal (or have `FeelPlayer.stopAll`/a new `audioDidReset()` clear `lastContinuous`); simplest is to call `updateContinuous` unconditionally when `loopsStarted` is false, by letting the audio output report `needsContinuousRefresh`. Owner: platform-ui-engineer.
2. `KeychainSaveKeyStore.lookup` returns `.unavailable` forever if an item exists with a length other than 32 bytes: saving would be blocked permanently and progress silently lost. Fix: on a malformed item, delete it and return `.notFound` (the save then loads as a restore with zero repairs, which is safe), or surface a one-time non-accusing "saving unavailable" notice.
3. `write()` rotates the primary into `save.backup.json` without checking whether the backup is a newer-format file. Only reachable when `save` runs before `load` with a newer backup; add `if case .newer = read(backupURL)` to the guard in `write()`.
4. A primary that fails to decode (for example an unknown enum value after a hand edit) is replaced by the next save, so the original bytes are lost. Optional: move it to `save.corrupt.json` once before overwriting, so support can recover it.
5. `KeychainSaveKeyStore` sets no `kSecAttrSynchronizable`; correct today (defaults to false). Add `kSecAttrSynchronizable: false` explicitly to the query so a future edit cannot make the key sync to iCloud Keychain.

## Conditions for later tasks

- **T-031:** pass the bundle id as the Keychain service; build `SaveLimits` only from tuning; the UI message for `repairedFields` (including `["save"]`) must be neutral ("Some progress could not be read and was reset"), never "tamper" or "cheat". Settings persistence must go through the save, not `UserDefaults`, or the manifest needs `CA92.1`.
- **T-035:** the Coins and XP caps must sit well above anything legitimately earnable (suggest at least 10x the most a player can earn in v1), because an over-cap value resets to 0; minimum times must be per section, not one global value.
- **Game Center / ranked (later):** because every MAC failure is accepted as a restore (by design), the MAC gives no tamper protection on its own; integrity rests on range checks. Leaderboard submissions must come from the in-run `RunResult` with GameCore plausibility checks, never from values read from the save. Producer: add this line to docs/SECURITY.md section on saves.
- **Gate:** docs/TASKS.md line 67 notes GameServices tests were skipped by `scripts/gate.sh` in T-029. This approval assumes the 23 GameServices tests run and pass in the merge gate.

## Risks for the user

None new. The save stays on the device, no data is collected, and the audio does not interrupt other apps.
