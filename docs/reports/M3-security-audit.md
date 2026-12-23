# M3 pre-release security and compliance audit

Owner: security-compliance. Date: 23 Dec 2026. Scope: `main` at `8ebdac7` against tag `m2` (`df81ae1`), 115 files
(`git diff m2..HEAD --stat`). Target: internal TestFlight only. No build and no gate run for this audit (source
and asset review only). Banned names are given by list entry number only. Secret values are never printed.
I flag legal risk; I am not a lawyer.

## Verdict for the M3 upload

**Not ready: 1 blocker, quick fix.** Once B1 is fixed (and T-140b is re-checked on merge), M3 can go to internal
TestFlight.

| # | Blocker | Fix | Owner |
|---|---|---|---|
| B1 | `Packages/GameServices/Sources/GameServices/Feel/FeelOutputs.swift:500` reads `UserDefaults.standard.bool(forKey: "uiFreshSave")` in **Release** code. (1) UserDefaults is a required-reason API, but `App/PrivacyInfo.xcprivacy` declares none (`NSPrivacyAccessedAPITypes` is empty). App Store Connect flags this on upload (ITMS-91053). (2) The `uiFreshSave` string ends up in the Release binary, so the debug-string check in `scripts/testflight.sh:181` fails. This line came in with T-131 and was already in M2. The M2 hand check did not run the debug-string step. | Put the switch inside `#if DEBUG` (UI tests use Debug builds): `#if DEBUG` use the `uiFreshSave ? SilentFeelAudio() : SynthFeelAudio(...)` choice, `#else` always use the real audio. Do **not** declare CA92.1 to work around it: the read is a test hook, not an app feature. This file is inside T-140b's paths, so do it as part of T-140b. Acceptance: no `UserDefaults` outside `#if DEBUG` in App/Packages sources (tests excluded). | platform-ui-engineer (T-140b) |

To re-check on merge: **T-140b** (audio wiring, GameServices Feel). It is still `todo`/in progress. When it merges, check
B1 is fixed, that clips load only from the WorldAssets bundle (no network, no file writes), and that the
manifest is range-checked (missing clip falls back to synth).

## Should-fix (not blocking M3)

| # | Finding | Fix | Owner |
|---|---|---|---|
| S1 | **Team ID in git history, already pushed to `origin/main`.** Commit `e4dabc6` added `build-t136.log`, which holds the Apple Team ID at lines 1344 and 1346. `477d01d` deleted the file, so HEAD is clean, but history still has it. No signing identity, profile, device ID or email is in the log. It does contain local `/Users/...` paths. Apple says the Team ID is not a secret (it is visible in every signed app), but D-P12 keeps it out of this public repo. | (a) Add `*.log` to `.gitignore` (architect). (b) Rewriting history needs a force-push, which this setup does not allow. **The user decides** whether to accept it (my advice: accept, the risk is low) or to rewrite and force-push themselves. Add a lesson: agents write build logs to `build/` or the scratchpad, never the repo root. | technical-architect, producer, user |
| S2 | CREDITS lists Pillow for the generator scripts, but not numpy and scipy (used by `gen_buildings.py` and `gen_audio.py`). They are build-time tools under BSD, not shipped. | Add them to the tools note in CREDITS. | art-audio |
| S3 | Name audit (below): entry 10 still appears as an ordinary word or our own type name in 5 source files and 2 tests. This was already accepted. It matches M2 exactly. | B6 from T-055 still stands (rename the controller type before public release). | platform-ui-engineer |

## Checklist

### 1. Exploits and cheating

| Item | Result | Evidence |
|---|---|---|
| Purchases only from verified StoreKit 2 transactions; refunds | n/a (unchanged) | No StoreKit, Transaction or Product code changed since m2. |
| Saves: tamper detection, range checks on load | **pass** | T-129: `SaveSupport.swift` adds `SensitivityRange` (from `controls.json: steeringM2.sensitivityRange`, wired in `GameConfig.swift:56`). If tuning gives no options, `SaveRepair` clamps with it. Non-finite or <= 0 becomes the default. An invalid range falls back to the pinned 0.5 to 2.0. Tests: `nonDefaultSensitivityRangeIsUsedWhenOptionsAreEmpty`, `sensitivityRangeFallbackMatchesShippedFile`. `InputProcessor` clamps again with the same range (two layers of defence). The save format, checksum and HMAC are unchanged. A saved `tilt` on a device without motion sensors plays as drag (`SteeringOptions.effectiveScheme`), so nothing crashes. |
| Currency only through GameCore | pass (unchanged) | No economy changes. |
| Leaderboard plausibility, App Attest | n/a (unchanged) | No Game Center changes. R-06 (App Attest out of scope in v1) stands. |
| No secrets in bundle or repo; git log | **pass at HEAD / S1 in history** | TfL key (checked against the Keychain value, not printed): 0 commits in all history, 0 files in the working tree. No `AKIA`, private key, `app_key=`/`api_key=` value or subscription-key header in history. The new 32-hex strings since m2 are all MD5 checksums (`M2-hdr-audit-security.md`). `DEVELOPMENT_TEAM` is empty in `Config/Shared.xcconfig:45`, and `Signing.local.xcconfig` and `secrets/` are git-ignored. Team ID: see S1. |
| Third-party code / SDKs | pass | No new packages or SDKs. numpy, scipy and Pillow are offline build tools only (S2). |

### 2. Keeping the user out of trouble

| Item | Result | Evidence |
|---|---|---|
| New assets: licences and CREDITS completeness | **pass** | All 47 added asset files have a CREDITS row: 21 building USDZ, 5 facade atlases (CC0 Poly Haven base tiles `mat_brick`/`mat_render`/`mat_cladding`, rows 44 to 47, plus our own drawing), the roof texture inside the roof USDZ (`roof_tiles_14`, CC0), 7 CAF clips (procedural, `gen_audio.py`, no samples) and 3 icon PNGs (`make_icon.py`). The manifests are our own data. The generator scripts import only numpy, scipy and PIL (no downloads). Visual check: facades have no shop fascia text, signage or logos. The icon has a blank sign, a generic car and no marks or text. |
| Name audit with the real list (`secrets/banned-names.txt`, 51 names, MapPipeline built then `.build` deleted) | **pass** | New assets, icon, `data/`, `docs/store`, `Config`, CREDITS: 74 files, **0 hits**. `Assets/`, `scripts/`, pipeline sources: 44 files, 0 hits. All of `Packages`, `App`, `data`, `docs/store`, `Config`: 426 files, 7 hits, all entry 10 (5 source files, 2 tests). These are the same 7 files as the same scan of the `m2` tree, with the same per-file line counts, so nothing new (S3). Entries other than 10 are not found anywhere. The audit on the built `.app` is still release-manager's step in `testflight.sh`. |
| Game name and trademark | pass for internal | `APP_DISPLAY_NAME = Slip Away` is still internal only (SECURITY.md item 13). It must be cleared before external TestFlight or the store. |
| App Store guidelines: new features | pass for internal | Internal TestFlight needs no beta review. Tilt steering uses device motion only. Buildings are generic and unbranded. Audio is original. Nothing touches IAP, loot boxes, ads or UGC. Before external beta: the icon and screenshots must match the game (2.3.7, metadata accuracy). A "do not play while driving" line on the tilt help screen is a sensible extra, not a requirement. |
| Privacy: CoreMotion | **pass** | `ControlsView.swift:157-180` uses `CMMotionManager.startDeviceMotionUpdates` (gravity vector only, 60 Hz), stops on stream end and stays in memory (no logging, saving or sending). Device motion (accelerometer/gyro) needs no permission prompt and no `NSMotionUsageDescription` (only motion-activity, pedometer and altimeter data do). On-device input is not "collected", so the privacy label stays "Data Not Collected". |
| `PrivacyInfo.xcprivacy` accurate | **fail (B1)** | Tracking false, no domains, nothing collected: still true. No new network code (`URLSession`/`Network` not added) and no ATT or IDFA. But see B1: there is a required-reason API in Release code. |
| ATT before tracking | n/a | No tracking. |
| Privacy policy link | unchanged | Needed before external TestFlight or the store (SECURITY.md). |
| Age rating, state and country laws | unchanged / watch | No new content. The plan stays 13+ (Contests: Frequent). Re-checked 23 Dec 2026 (web, needs confirming): **Texas** app-store law is reported to be **in effect while the appeal continues** (Fifth Circuit stay; Supreme Court declined to vacate, 6 Jul 2026). **Utah** moved to 6 May 2027, **Louisiana** to 1 Jul 2027. **California** amended (AB 1856), OS age signal model. **Alabama** from 1 Jan 2027 (being challenged). Apple's Declared Age Range API is available on iOS 26+. No effect on internal TestFlight. Before public release, update SECURITY.md (the baseline said Texas was blocked) and **ask a lawyer** about the Texas duties. |
| Children / COPPA, EU/UK consumer law | unchanged | No change since T-055. |

## Non-security note for release-manager

`MARKETING_VERSION` is still 0.2.0, the same as M2. That is fine if the build number goes up (`testflight.sh`
stamps it). Bump it only if the producer wants M3 to show as 0.3.0.

Sources for the law check: Wiley "Key Developments With State App Store Accountability Acts as Texas Act Takes
Effect" (wiley.law), Apple developer news id=8jzbigf4, FPF TX/UT/LA comparison chart (Jun 2026).

## Re-check bd57fec (23 Dec 2026)

Scope: T-140b (`7fe40b3`) and T-142 (`abc4f93`) merged on `main` at `bd57fec`. Static review only, no build.

| Item | Result | Evidence |
|---|---|---|
| B1: no Release `UserDefaults` reads in `Packages/*/Sources` or `App` | **closed** | `FeelOutputs.swift:568-572`: the `uiFreshSave` read is in `#if DEBUG`, the `#else` branch builds `SynthFeelAudio` with no read. The other 7 reads (`BuildingStreamer:157`, `RunSession:202`, `GameWorldView:32`, `WorldPreviewView`, `DebugLaunchers`, `VehicleLineupDebug`, `LookDebug`) all sit inside `#if DEBUG` (inline or file-wide). `App/`: 0 reads. |
| T-140b: network, personal-data logging, required-reason APIs | **pass** | Diff `4899ae9..bd57fec` (`FeelClipMix.swift` new, `FeelOutputs.swift`, `FeelPlayer.swift`): no `URLSession`/`Network`, no `Logger`/`print`/`NSLog`, no file timestamps, disk space, boot time or `UserDefaults` (in Release). Clips load from the `WorldAssets` bundle with `AVAudioFile`, with a size cap (< 10M frames) and nil on failure. |
| `App/PrivacyInfo.xcprivacy` accurate | **pass** | Tracking false, no domains, nothing collected, `NSPrivacyAccessedAPITypes` empty. This is now true for Release code. Privacy label stays "Data Not Collected". |

**Verdict for M3 internal TestFlight upload: ready.** No security blockers. S1 (Team ID in history, user decides), S2 and S3 stay open as non-blocking. The build-level banned-name scan of the `.app` is still release-manager's step in `testflight.sh`.
