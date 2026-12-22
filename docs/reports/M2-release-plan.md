# M2 internal TestFlight archive: plan (release-manager)

Status: plan only. Nothing built, nothing uploaded. Secrets (Team ID, key ids, banned names) are never printed; commands below read them from files.
Sources: D-P17 (never `-allowProvisioningUpdates` with the API key), D-P25 (tag `m2`, branch `release/m2`, archive into ~/LondonDrive-archives/, the user uploads), D-P26, scripts/testflight.sh, docs/reports/T-083 (docs/release/T-083-m2-archive.md), T-112 report.

## 0. Preconditions
- Combined gate and QA passed on the commit that `release/m2` points at; tag `m2` exists; tree clean (`git status --porcelain` empty). Do not re-run the gate if nothing changed.
- Version: `Config/App.xcconfig` has `MARKETING_VERSION = 0.1.0` and `CURRENT_PROJECT_VERSION = 1`. Set `MARKETING_VERSION = 0.2.0` on `release/m2` as a technical-architect commit (xcconfig is theirs). Do not override it on the command line: `verify_app` compares the built version with this file and would fail.
- Known M1 problem (T-083): on this Mac the archive failed with "No profiles for com.adarshanil.londondrive" because there is no provisioning profile and `-allowProvisioningUpdates` is not allowed. If it fails again, stop and give the user the Xcode fix (section 3, option B). Also `testflight.sh` needs `secrets/asc-api.txt`, `AuthKey_<id>.p8`, `apple-team-id.txt`, `banned-names.txt` in the main folder's `secrets/`. T-083 found the key file was not on this Mac; `verify-app` and `archive` die if any is missing.

## 1. Archive commands (from `release/m2`)
Build number follows the M1 scheme: minutes since 2026-01-01 00:00 UTC (M1 was 509168). It is passed on the command line, so no project edit is needed (it overrides the xcconfig value `CURRENT_PROJECT_VERSION = 1`). It must exceed the highest build in App Store Connect (509168 so far); a build made today (22 Dec 2026) is about 51xxxx, so this holds.

```bash
cd /Users/adarshanil/Projects/ios-game-agents
git switch release/m2 && git status --porcelain      # must print nothing
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
BUILD=$(( ( $(date -u +%s) - 1767225600 ) / 60 ))
TEAM=$(tr -d '[:space:]' < secrets/apple-team-id.txt)   # value is never echoed
DEST=~/LondonDrive-archives/M2; mkdir -p "$DEST"
xcodebuild archive -project LondonDrive.xcodeproj -scheme LondonDrive -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$DEST/LondonDrive-0.2.0-$BUILD.xcarchive" \
  -derivedDataPath build/DerivedData-release \
  DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$BUILD" > "$DEST/archive-$BUILD.log" 2>&1
```
No `-allowProvisioningUpdates` anywhere. Only the `grep -E "error:|warning:"` lines of the log are looked at, with the team id masked.

Preferred path: `scripts/testflight.sh archive` does the same archive plus export and all checks, but writes to `build/testflight/<commit10>-<build>/` (not ~/LondonDrive-archives). After it passes, copy the folder's `.xcarchive` and `export/*.ipa` to `$DEST`. Its export step needs an Apple Distribution certificate and App Store profile already on the Mac, because the script will not create them.

Optional export (only if signing exists), same options as the script:
```bash
xcodebuild -exportArchive -archivePath "$DEST/LondonDrive-0.2.0-$BUILD.xcarchive" -exportPath "$DEST/export" \
  -exportOptionsPlist build/testflight/<dir>/ExportOptions.plist     # method app-store-connect, destination export
```
If the export cannot sign, leave the archive and let the user export from Organizer (section 3). Also copy the archive to `~/Library/Developer/Xcode/Archives/<date>/` so Organizer lists it, as was done for M1.

## 2. Checks `testflight.sh` runs (`archive` and `verify-app <.app> <build>`)
Before: tools present, secrets present, clean tree, App Store Connect GET lookup (app record, all builds, beta groups), build number above the highest existing.
After the archive: entitlements are only application-identifier, team-identifier, get-task-allow, keychain-access-groups (own id). Then `verify_app` on both the archived .app and the .ipa's .app:
- bundle id, version equals `MARKETING_VERSION` (0.2.0), build equals the number above, `ITSAppUsesNonExemptEncryption` false, AppIcon in Assets.car, `PrivacyInfo.xcprivacy` present;
- no debug strings (autopilot, worldDrive, DriveDebugView, uiFreshSave, DebugLaunch and similar) in the binary or frameworks;
- route files present with OpenStreetMap attribution; `get-task-allow` not true (the export re-signs it false);
- name audit via the map-pipeline tool against `secrets/banned-names.txt`. Since T-112, images (JPEG, PNG, KTX) are audited by metadata only (comments, text chunks, EXIF, key/values, trailing data), not pixels; unrecognised files are scanned whole. Accepted hits are by list entry number only: entry 10 in the main executable; entry 11 in the executable or `Assets.car`. The `.png` allowance was removed, so any image hit now fails. Names drawn in pixels remain a human review item.
- ipa: embedded App Store profile, no device list, get-task-allow false, signed by Apple Distribution, team matches, signature verifies.
By hand afterwards: `grep -ac /Users/` on the executable must be 0 (as for M1). The result is recorded in `build/testflight/latest.env` (commit, build, sha256).

## 3. Steps for the USER to upload (we never upload)
Option A, Xcode Organizer (used for M1):
1. Open Xcode, then Window > Organizer > Archives. Select "LondonDrive" 0.2.0 (build number from the archive name).
2. Distribute App > App Store Connect > Upload. Let Xcode manage signing, keep "Upload symbols" on. Confirm it is signed with Apple Distribution, then Upload.
3. Wait 5 to 30 minutes for the processing email. In App Store Connect > TestFlight, add the build to the internal group and paste the "What to test" text below.
Option B, if the archive failed on signing: Xcode > Settings > Accounts, sign in with the developer account; select the LondonDrive target > Signing & Capabilities, tick Automatically manage signing and choose the team. Then tell the producer so the archive is rerun.
Option C, own command (only the user runs it; the key lives in their secrets/):
`scripts/testflight.sh upload <full 40-char hash of HEAD>`. It re-checks the ipa, hash, build number and signing before `altool --upload-app`.

## 4. What to test (draft, paste into TestFlight)
Slip Away 0.2.0: the big driving update. Please drive a few runs on the A406 and tell us how it feels.
- New car physics: real weight and grip, still forgiving. Try hard braking, lifting off mid-corner, kerbs and the grass.
- Roads and junctions: the A406 is rebuilt from real road data with proper lanes, junctions and kerbs. Look for gaps, floating road, odd corners or places you get stuck.
- Lighting and sky: new sun, sky and shadows. Report flicker, dark patches or anything too bright.
- New car models: check each car in the garage and on the road for missing parts or odd wheels.
- Traffic: cars now flow in lanes and react to you. Report crashes that feel unfair, cars driving through each other or blocking the road for long.
- Scoring: drift scoring (hold a slide to build points) and near-miss bonuses for passing close to traffic. Do the numbers feel fair?
- HUD: the gear indicator, rev bar and drift pill. Are they readable and accurate?
- Settings: Graphics quality, button steering as an alternative to tilt or touch, and steering sensitivity. Try each and say what you prefer.
- Fixed: the soft-lock where the car could get stuck against a barrier near the middle of the route.
Please also tell us: your device and iOS version, how the framerate feels, and whether medal times (bronze, silver, gold) feel reachable.

## 5. Device checks for the user (needs a real iPhone; the simulator cannot show these)
1. Audio on a cold launch (T-131, D-P26): force-quit the app, reboot the phone once if possible, launch, and confirm there is no freeze, crash or silence in the first 10 seconds. Repeat 3 times, once with the ringer switch silent, once with headphones, once with another app playing music. D-P26 means UI tests ran silent, so only the device proves audio. A crash here is a release stopper.
2. Sound loops: engine idle and rev loop with no click or gap at the loop point, tyre or drift loop starts and stops cleanly, volume follows speed.
3. Drift feel: can you start, hold and exit a drift smoothly? Does the drift pill match what the car does?
4. Medal pace: the bots could not reach bronze (best 244 s against 215 s, D-P27), so the medal times are unchecked. Do 2 or 3 clean runs and note your times; reply if bronze feels impossible or too easy.
5. Button steering: on screen buttons respond instantly, hold gives smooth steering, release returns to centre, works in both landscape directions, sensitivity setting changes it.
Report results to the producer; the release-manager does not proceed to anything beyond the archive without an explicit go-ahead.

## Result (release-manager, 22 Dec 2026)
Outcome: BLOCKED on signing. No .xcarchive and no .ipa were produced. Nothing was uploaded or sent.
- Source: worktree release/m2 at 1cfc8fa, tree clean, MARKETING_VERSION 0.2.0. Build number used: 511571 (above M1's 509168).
- `scripts/testflight.sh archive` cannot run: `secrets/asc-api.txt` and `AuthKey_<id>.p8` are not on this Mac (only apple-team-id.txt, banned-names.txt and notes). So the script's pre-flight, entitlement check, `verify_app` and the name audit did NOT run. The audit result for this build is therefore "not run", not "passed".
- Direct `xcodebuild archive` (Release, generic iOS, no `-allowProvisioningUpdates`) compiled everything and failed only at CodeSign of LondonDrive.app:
  `errSecInternalComponent` (Apple Development identity, "iOS Team Provisioning Profile"). This is the login keychain refusing the private key in a non-interactive session (locked keychain or key access not approved). Unlike T-083 the profile was found. Certificates and profiles were not touched.
- Cleanup: build/DerivedData-release deleted. Only the log is kept: ~/LondonDrive-archives/M2/archive-511571.log.

### Steps for the user (about 5 minutes, in Xcode, on this Mac while logged in)
1. In Terminal: `cd /Users/adarshanil/Projects/ios-game-agents/.claude/worktrees/release-m2` and confirm `git branch --show-current` prints release/m2. Open `LondonDrive.xcodeproj`.
2. Select the LondonDrive scheme and "Any iOS Device (arm64)". Target LondonDrive > Signing & Capabilities: Automatically manage signing ticked, your team chosen.
3. Product > Archive. If macOS asks for the keychain password, choose Always Allow.
4. Organizer opens. Select the archive (version 0.2.0) > Distribute App > App Store Connect > TestFlight Internal Only (or Upload). Keep automatic signing and Upload symbols on, then Distribute.
5. Wait for the processing email, then in App Store Connect > TestFlight add the build to the internal group and paste docs/store/testflight-M2-whats-new.txt.
6. Tell the producer when done. If you want the name audit on the archive, copy the key files into the main secrets/ and the release-manager will run `scripts/testflight.sh archive`. Section 5 device checks still apply.

### Unsigned name audit and verify (release-manager, 22 Dec 2026)
Built release/m2 at 1cfc8fa, Release, iphoneos SDK, CODE_SIGNING_ALLOWED=NO, build number 511571. DerivedData deleted afterwards. `testflight.sh verify-app` needs the API key files, so the same checks were run by hand.
- Name audit (MapPipeline `audit --banned secrets/banned-names.txt <app>`): 121 files, 51 names, 4 hits. FAIL by testflight.sh rules. Three hits are the accepted ones (entry 11 in Assets.car, entry 11 in the main executable, entry 10 in the main executable). The fourth is NEW: entry 11 in WorldAssets_WorldAssets.bundle/sky_clear.hdr. It is not in the allowlist, so the script would reject the archive. Probably binary noise in an HDR (entry 11 is already known as noise elsewhere), but security-compliance must confirm and decide before upload. No names printed.
- Version 0.2.0, build 511571, bundle id, ITSAppUsesNonExemptEncryption false, AppIcon in Assets.car, PrivacyInfo.xcprivacy present: all pass.
- Not run (need signing): get-task-allow and entitlements checks.
- Log: ~/LondonDrive-archives/M2/audit.log
