# T-056 release-manager, fix round 1

Owner: release-manager. Rule: D-P16 (internal TestFlight only; nothing uploaded in this round).

## Changes (scripts/testflight.sh, docs/release/testflight.md)
Must: 1 fail-closed ASC lookup (explicit returns, numeric MAX_BUILD, all tools checked up front); 2 strings scan fails closed; 3 get-task-allow needs codesign exit 0 and a valid plist; 4 `-allowProvisioningUpdates` and the API-key xcodebuild arguments removed, signing failure prints which step and what the flag would create or change; 5 HEAD and clean tree re-checked right before STATE is written.
Should: 6 name-audit exceptions anchored to exact app paths, unknown lines fail; 7 audit tool rebuilt every run, STATE parsed not sourced, bundle id and build re-read from the .ipa; 8 build number upper bound 2100000, paging followed; 9 Apple error text dropped (only http status and error codes shown), bearer token passed to curl on stdin; 10 pipefail-safe error paths; 11 .ipa signing check (distribution certificate, embedded App Store profile, no device list, team and app id match).
Design note: non-numeric build versions in ASC are ignored (they cannot collide with our numeric build); the result must still be numeric.

## Local failure tests
Harness (not in the repo): a throwaway git repo with a copy of the script, fake secrets, stub `curl`, `codesign`, `security`, `strings`, `swift`, `xcrun`/altool and `xcodebuild` on PATH, a fixture .app. No network, no real upload. All results below were as expected (each "fail" test also showed the matching clear message, with altool never called and no secret in the output).
- Positive controls: verify-app passes; archive passes; upload passes and calls altool once.
- Must 1: upload stops (altool not called) when ASC returns HTTP 500, bad JSON, no app, is unreachable, has a foreign paging link, has a build number at or above ours, or jq is missing. Archive stops before xcodebuild for the same cases.
- Must 2: main binary missing; strings tool missing; strings exits non-zero; autopilot string present.
- Must 3: codesign exits non-zero; codesign prints nothing; get-task-allow true.
- Must 4: stub xcodebuild never receives `-allowProvisioningUpdates`; archive and export signing failures print the hint and are not retried.
- Must 5: tree dirtied during export; HEAD moved during export: no STATE written.
- Should 6: allowed lines pass; entry 10 in Assets.car or a png, entry 11 in a route json, wrong directory, entry 12, a `.txt` look-alike, an unknown log line, a missing summary: all fail.
- Should 7: swift build runs on every verify; STATE containing `$(...)` is not executed and is rejected; .ipa with another bundle id or build (and a re-hashed record) is rejected; changed .ipa bytes rejected.
- Should 8: paging followed (highest 900 from page 2); a clock value above the bound stops.
- Should 9/10: Apple error text and ids absent from output; no token on curl's argv; archive failing with no matching log lines and a failing altool both reach the clear error.
- Should 11: no embedded profile, development certificate, device-listing profile, unreadable profile, other team: all rejected.

## Real `archive` run (end of round)
ASC GET checks passed (app record found, 0 builds, 0 beta groups). The xcodebuild archive step signed with the existing development identity and succeeded. The export step stopped: `No signing certificate "iOS Distribution" found`. The Mac has only an Apple Development identity and no provisioning profiles. Export for App Store needs an Apple Distribution certificate plus an App Store profile for the bundle id. Without `-allowProvisioningUpdates` this cannot be done by the script; the flag with the API key would create the distribution certificate (or cloud-managed signing equivalent), the App Store profile and possibly change the App ID capabilities. Not added; producer decides.


# T-056, fix round 2 (reduced scope, D-P17)

No upload, no API-key signing; `-allowProvisioningUpdates` was not run or added anywhere.
- Merged local `main` into the branch (no conflicts).
- `check_entitlements` runs on the archived app before the export. It stops on any key beyond application-identifier, com.apple.developer.team-identifier, get-task-allow, keychain-access-groups (own id only), and when the entitlements cannot be read.
- DEBUG string check now also matches uiFreshSave, uiScenario, DebugLaunch (T-055 C4). BuildLabel and PreviewRunSession not added.
- Failure tests (modified script copy with a stub `codesign`, fixture .app; not in the repo): entitlements ok passes; codesign exits non-zero, prints nothing, prints junk, jq missing, an extra key (aps-environment), a second keychain group: all stop with a clear message. Strings uiFreshSave, uiScenario, DebugLaunch, autopilot fail the scan; clean binary, BuildLabel and PreviewRunSession pass.
- Real `archive` run once: ASC GETs ok, archive signed with development identity, entitlements check passed, export stopped with `No signing certificate "iOS Distribution" found` and the clear message. No .ipa, nothing uploaded.
- docs/release/testflight.md: new section "Two ways forward on App Store signing" (a: user creates certificate and profile in Xcode; b: user approves the API key for the export step, with what it can create or change). The script's signing hint now points there.
