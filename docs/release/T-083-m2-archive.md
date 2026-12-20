# T-083 archive attempt on the M2 Mac (blocked)

Owner: release-manager. Commit: 9a3e452. Build number tried: 509162.

Command: the same `xcodebuild archive` as `mode_archive` (Release, generic/platform=iOS, team from secrets, `CURRENT_PROJECT_VERSION=509162`), no `-allowProvisioningUpdates`.

Result: FAILED at signing, exit 65.
`No profiles for 'com.adarshanil.londondrive' were found: Xcode couldn't find any iOS App Development provisioning profiles ... Automatic signing is disabled and unable to generate a profile.`

This Mac has an Apple Development identity but no provisioning profile for the app, so Xcode cannot sign the archive. Creating one needs `-allowProvisioningUpdates` (not allowed here) or Xcode signed in under Settings > Accounts.

Checks not run (no archive exists): entitlement defaults, verify_app checks, name audit, `grep -ac /Users/` on the binary. Nothing was copied to the Xcode Organizer. Nothing was uploaded.

To unblock (user): in Xcode, open LondonDrive.xcodeproj, Settings > Accounts, sign in, and let Xcode create the development profile for the bundle id (or approve option (b) in testflight.md). Then re-run this task.
