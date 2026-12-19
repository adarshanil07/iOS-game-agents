# T-020e technical-architect notes
owner: technical-architect · 2026-12-19

## Done
- **Fail closed (scripts/gate.sh):** the per-bundle summary (python3) must exit 0 and print a third line `GATE-SUMMARY-OK`. Otherwise `Bundles: unparsed` and `TEST TARGETS THAT DID NOT RUN: (could not parse build/gate.xcresult; python3 exit N)`, so the gate fails. An unreadable result bundle already failed the same way.
- **Multi-line `.testTarget(`:** names are read with a whole-file perl match (`\.testTarget\(\s*name:\s*"..."`), so declarations split over lines are found. `name:` must be the first argument (SwiftPM's own order). The gate also counts raw `.testTarget(` occurrences and fails with `(parsed P of D .testTarget declarations; put name: first)` if the counts differ. That covers a declaration it can't read (or `.testTarget(` in a comment, which fails safe). Checked on a sample: one-line and multi-line found, name-not-first counted 2 of 3 -> fail. Repo: 11 of 11.
- **ARCHITECTURE §14** documents both rules and links D-A10 and D-A16.
- **DECISIONS:** D-A11 (CameraData.placement, mobileSpeed alias), D-A12 (FeelPlaying setters), D-A13 (RunSetup.vanSeed encoding), D-A14 (HUDSnapshot nearest traffic ahead), D-A15 (routes folder reference, optional signing include), D-A16 (gate: every target runs, fails closed).

## Forced parse failure (done once, not left in)
A temporary copy of gate.sh had `print("GATE-SUMMARY-OK")` replaced by `sys.exit(3)`.
- Full run: `Bundles: unparsed`, `TEST TARGETS THAT DID NOT RUN: (could not parse build/gate.xcresult; python3 exit 3)`, FAIL.
- Isolated replay: build and test steps were stubbed to success and the real result bundle was reused. The unmodified script printed `GATE: PASS` and exited 0. The forced copy printed `GATE: FAIL (xcodebuild exit 0)` and exited 1. So the summary failure alone fails the gate. All temporary copies are deleted.

## Gate: FAIL, not caused by this task (blocker for the producer)
`SIM="iPhone 17 Pro" scripts/gate.sh`: every bundle is green except **EnforcementTests 15/28**. GameCore `swift test` fails on the Mac for the same reason.
- Most failures: `DataError.invalid(route: "mobile vans are enabled but the section has no van candidates")`. Fixed-camera tests build an enforcer with no van candidates. The tuning now enables vans in Clean Licence (`enforcement.json mobileVan.modes` includes `cleanLicence`, `vansPerSection: 2`).
- `MobileVanTests`: the tests expect 1 active van and get 2. A non-listed Time Trial section expects none and gets vans.
- Cause: T-035 (4e6e227, tuning: van modes and vansPerSection) and T-025 (26b6ef8, Enforcement and its tests) were green separately and break together after the merge (see the LESSONS [producer] line). The branch base 7249c12 has the same code as main, so **main is red too**.
- The fix is in Packages/GameCore/Sources/Enforcement/** and Tests/EnforcementTests/** (gameplay-engineer, T-025 follow-up). The tests should either use a Time Trial run or tuning with vans off for fixed-camera cases, or the code should treat "no candidates" as no van. This is a design call for the game designer and gameplay engineer; I did not edit those paths.
