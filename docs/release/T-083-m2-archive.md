# T-083 archive attempt on the M2 Mac (blocked)

Owner: release-manager. Commit: 9a3e452. Build number tried: 509162.

Command: the same `xcodebuild archive` as `mode_archive` (Release, generic/platform=iOS, team from secrets, `CURRENT_PROJECT_VERSION=509162`), no `-allowProvisioningUpdates`.

Result: FAILED at signing, exit 65.
`No profiles for 'com.adarshanil.londondrive' were found: Xcode couldn't find any iOS App Development provisioning profiles ... Automatic signing is disabled and unable to generate a profile.`

This Mac has an Apple Development identity but no provisioning profile for the app, so Xcode cannot sign the archive. Creating one needs `-allowProvisioningUpdates` (not allowed here) or Xcode signed in under Settings > Accounts.

Checks not run (no archive exists): entitlement defaults, verify_app checks, name audit, `grep -ac /Users/` on the binary. Nothing was copied to the Xcode Organizer. Nothing was uploaded.

To unblock (user): in Xcode, open LondonDrive.xcodeproj, Settings > Accounts, sign in, and let Xcode create the development profile for the bundle id (or approve option (b) in testflight.md). Then re-run this task.

## Attempt 2 (archive succeeded)

Commit b99ab8b398 (tree clean, no tracked file changed by the Xcode session). Build number 509168, version 0.1.0. Same `xcodebuild archive` as `mode_archive` (Release, generic/platform=iOS, team from secrets, no `-allowProvisioningUpdates`): `** ARCHIVE SUCCEEDED **`.

Archive: `build/testflight/b99ab8b398-509168/LondonDrive.xcarchive`. Copy for Organizer: `~/Library/Developer/Xcode/Archives/2026-12-20/LondonDrive 2026-12-20 509168.xcarchive`. Not exported, not uploaded.

Checks (done by hand, because `testflight.sh verify-app` needs the API key file, which is not on this Mac):
- Entitlements: only application-identifier, team-identifier, get-task-allow. Nothing else. Pass.
- Bundle id, version 0.1.0, build 509168, ITSAppUsesNonExemptEncryption false, AppIcon + Assets.car, PrivacyInfo.xcprivacy: pass.
- DEBUG/autopilot string scan of the executable: 0 hits. Pass.
- Route files: 1 present, OpenStreetMap attribution present. Pass.
- Name audit: 55 files, 6 hits, all accepted per "Known audit note" (entry 10 in the executable; entry 11 in the executable, Assets.car, and .png files inside the app). No other hits. Pass.
- `grep -ac /Users/ LondonDrive` = 0. Pass.
- get-task-allow is true in the archive: expected, as the archive is signed with the development profile. The export to App Store Connect re-signs with Apple Distribution, which sets it false. The user should confirm the exported build is distribution-signed in Organizer.
