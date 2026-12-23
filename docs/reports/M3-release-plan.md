# M3 internal TestFlight archive: plan (release-manager)

Status: plan only. Nothing built, nothing uploaded, nothing sent. Secrets (Team ID, key ids, banned names) are never printed. Template: docs/reports/M2-release-plan.md; the archive, check and upload mechanics are identical unless stated here.

## 0. Version
- MARKETING_VERSION 0.3.0 (M2 was 0.2.0).
- CURRENT_PROJECT_VERSION 3 for hand archives in Xcode (Organizer). For command-line archives keep the M2 scheme (minutes since 2026-01-01 00:00 UTC, passed on the command line); it must exceed the highest build in App Store Connect.
- The `Config/App.xcconfig` version bump is a technical-architect task, done as an architect commit at freeze time. The release-manager does not edit it. Do not override the version on the command line: `verify_app` compares the built version with the file.

## 1. Pre-upload gates still pending
1. QA pass on the M3 candidate commit.
2. Balance pass (medal times and traffic tuning).
3. app-review-preflight reports `ready` for 0.3.0.
4. security-compliance re-check of T-140b (audio clips) and T-142 (B1 closed), plus the name audit against `secrets/banned-names.txt` on the archived app.
5. Final `scripts/gate.sh` green on the freeze commit (do not re-run if nothing changed).

## 2. Freeze steps (after all gates pass)
1. Confirm main is clean and at the commit that passed the final gate.
2. Architect commits the Config/App.xcconfig bump (0.3.0, build 3); re-run the gate only if that commit changes anything the gate covers.
3. Tag `m3` on that commit; create branch `release/m3` from it (`git branch release/m3 m3`).
4. Archive only from `release/m3` with a clean tree (`git status --porcelain` prints nothing).

## 3. Steps for the USER: Xcode archive and upload
1. In Terminal: `cd /Users/adarshanil/Projects/ios-game-agents`, `git switch release/m3`, confirm `git branch --show-current` prints release/m3, then open `LondonDrive.xcodeproj`.
2. Select the LondonDrive scheme and "Any iOS Device (arm64)". Target LondonDrive > Signing & Capabilities: Automatically manage signing ticked, your team chosen.
3. Product > Archive. If macOS asks for the keychain password, choose Always Allow (this was the M2 errSecInternalComponent fix).
4. Organizer opens. Select the archive (version 0.3.0, build 3) > Distribute App > App Store Connect > TestFlight Internal Only (or Upload). Keep automatic signing and Upload symbols on, then Distribute.
5. Wait for the processing email. In App Store Connect > TestFlight, add the build to the internal group and paste docs/store/testflight-M3-whats-new.txt into "What to test".
6. Tell the producer when done. Build numbers must be unique per version in App Store Connect; if 3 is rejected, bump and re-archive.
Nothing is uploaded or submitted without the user's explicit go-ahead.

## 4. Device checks for the user (real iPhone)
1. Tilt steering: centre, sensitivity, both landscape directions.
2. Audio: engine, skid, wind and traffic sounds; cold launch has no freeze or silence in the first 10 seconds (ringer silent, headphones, other app playing).
3. Frame rate on Graphics Low vs High: they should look and perform visibly differently.
4. Buildings: real-map buildings appear, with no floating or missing blocks.
5. New app icon shows on the home screen and in TestFlight.
