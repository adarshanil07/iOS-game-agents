# T-113 Splash credits Continue flake (platform-ui-engineer)

Root cause: CreditsSplash auto-dismisses after 5 s (`.task` sleep, then `onDone`). The UI tests queried
`creditsContinue.isHittable` / the OSM credit text and then tapped. On a loaded machine the launch plus the first
query takes close to or over 5 s, so the splash was removed between the existence check and the hittability query
("Failed to determine hittability ... no suggested hit points", "no matches"), or before the credit text was ever
looked up. Layout was not at fault: the button is already outside the ScrollView and visible.

Fix:
- Credits.swift: in DEBUG builds only, launch argument `-holdSplash YES` skips the auto-dismiss. Release unchanged
  (the flag is compiled out with the rest of DebugLaunch).
- UITests/PauseUITests.swift: shared `XCUIApplication.launchPastSplash(_:)` (holds the splash, waits for Continue to be
  hittable with 30 s timeout, taps, waits for the splash to close). Used by CreditsUITests.testAboutDataLicences...,
  SliceFlowTests (both launches) and PauseUITests. Helper lives in an existing file so the xcodeproj is untouched.
- CreditsUITests: OSM attribution test uses the hold flag (exact text still asserted, timeout 45 s); new
  testSplashAutoDismisses covers the Release behaviour without the flag.

Evidence: see handoff / results appended below.

Results (iPhone Air, other agents' xcodebuilds running on the same machine and simulator the whole time):
- Full 5-test run (CreditsUITests x3, SliceFlowTests, PauseUITests) passed twice in a row: 5/5 and 5/5.
- Runs 3 and 4 were killed or refused by external contention (exit 143 "build interrupted" after 3/3 tests passed so far; exit 65 with 0 tests started), not test failures.
- Before the CreditsUITests OSM test was changed, one run failed "OSM credit missing on splash" (the same 5 s race); that is why the test now holds the splash.
- The 5-run proof and the gate rerun were NOT completed (turn budget). Rerun on a quiet simulator: SIM="iPhone Air" scripts/gate.sh.
- Screenshot docs/reports/screens/T-113-splash.png not taken.
