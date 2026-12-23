# Bugs (qa-engineer)
See docs/reports/M2-qa-report.md for the M2 pass: M2-BUG-A (button steering pads cover the speedometer, high, blocks M2), M2-BUG-B (non-silent launch audio RPC abort, D-P26, device check), M2-BUG-C (graphics Low and High look identical, medium).

## M3 QA pass (docs/reports/M3-qa-report.md)
### M3-BUG-1 M2QAPassUITests.testSettingsWalk fails: "Driving assists" no longer a Button
severity: low (test drift, not an app defect) · found in: M3 QA · seed: n/a
steps: 1. TEST_RUNNER_QA_M2=1 run LondonDriveUITests/M2QAPassUITests on iPhone 17. 2. testSettingsWalk, after opening Settings from pause.
expected: query finds the row · actual: "No matches ... Button label CONTAINS 'Driving assists'" (the row labels do exist in the accessibility dump, so the element type changed). Opt-in test only, the gate is not affected.
failing test: M2QAPassUITests/testSettingsWalk (opt-in)
