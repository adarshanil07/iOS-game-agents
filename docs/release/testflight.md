# Internal TestFlight build (T-056)

Owner: release-manager. Covers D-P11 and D-P16: internal testers only, no App Review. The script never uploads unless it is given the exact commit hash, and only the producer runs that after the user says "go".

## Steps

1. Producer confirms the gate, QA (T-032) and the security audit (T-055) passed on the commit to ship, and the branch is merged.
2. `scripts/testflight.sh check` (read-only): tools, secrets, and App Store Connect (app record, builds, beta groups).
3. `scripts/testflight.sh archive` (about 1-2 minutes; needs a clean tree). Release archive, local `.ipa`, then checks: bundle id, version, build number, app icon, privacy manifest, no export-compliance prompt, no DEBUG or autopilot strings, route files and OSM attribution, no debug entitlement, name audit on the `.app` (tool rebuilt from the current commit), and a distribution-signing check on the exported `.ipa` (distribution certificate, embedded App Store profile). Every check fails closed: a missing tool, binary or unreadable answer stops the run. Build number is the minutes since 2026-01-01 UTC, passed on the command line, so it only goes up and no tracked file changes. Output: `build/testflight/<commit>-<build>/`.
4. The user says go. Then `scripts/testflight.sh upload <full 40-character hash of HEAD>`. It refuses if the hash is not HEAD, the archive is from another commit, the `.ipa` changed, or the build number or bundle id inside the `.ipa` differs from the record, or App Store Connect cannot be read, or the build number is not above what it already has (all pages of builds are read).
5. Apple processes the build (usually 5-30 minutes). The user gets an email.

Secrets stay in the main folder's git-ignored `secrets/` (`asc-api.txt`, `AuthKey_<id>.p8`, `apple-team-id.txt`, `banned-names.txt`). The script masks them in output. Worktrees pass the team on the command line, so `Config/Signing.local.xcconfig` is not needed.

## What the user does once (only the user can)

- In App Store Connect, open the app, then TestFlight, Internal Testing, and create an internal group (for example "Team"). Turn on "Automatically distribute to all builds" and add yourself. Until a group exists, a processed build is not offered to anyone.
- Install the TestFlight app on the iPhone and sign in with the same Apple ID.
- If the upload says an agreement is not accepted, accept it in App Store Connect under Business (or Agreements, Tax, and Banking).

## What the user sees

1. Email "Your build has completed processing" (the build shows "Processing" first in TestFlight).
2. Possibly a Missing Compliance prompt: this build sets the encryption key to "No", so it should not appear. If it does, answer that the app uses no non-exempt encryption.
3. On the iPhone, the TestFlight app shows the app (home-screen name from `APP_DISPLAY_NAME`, currently "Slip Away", a working title). Tap Install or Update.
4. Builds expire after 90 days.

## What to test (paste into TestFlight "What to Test")

```
First playable slice of Slip Away (working title). Please try:
- Start a drive from the menu and finish the route.
- Steer and brake. Does it feel easy to control?
- Watch the speed limit and the traffic cameras. Does the warning make sense?
- Open Settings and Credits.
Tell us if anything crashes, stutters, is hard to read, or confuses you.
```

## If processing fails

1. Read the email or the build's status in TestFlight. "Invalid Binary" lists the reason (icon, privacy manifest, version, missing or wrong signing).
2. A "build number already used" error means the clock-based number was not above an earlier upload. Run `archive` again (a new minute gives a new number).
3. Fix the cause on a branch, get the gate green, and run `archive` again. Never edit the version by hand in the `.ipa` and never reuse an old `.ipa`.
4. If signing fails: the script never passes `-allowProvisioningUpdates` (with the API key it can create or change certificates, profiles and App IDs). It stops and says which step (archive or export) could not sign. An App Store build needs an Apple Distribution certificate and an App Store profile for the bundle id on this Mac; create them in Xcode yourself, or the producer decides whether to allow the flag for one run.
5. Still stuck: producer reports the exact message (not the key or Team ID) to the user.

## Known audit note

The name audit on the `.app` hits entries 10 and 11 of the banned list. The script accepts only: entry 10 in the main executable; entry 11 in the main executable, `Assets.car` and `.png` files inside the app. Any other hit, any unknown audit log line, or a hit count that differs from the summary fails the archive. security-compliance should confirm this, or the app type behind entry 10 is renamed.
