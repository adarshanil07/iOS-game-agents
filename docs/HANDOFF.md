# Handoff: Milestone 1 to internal TestFlight
Owner: producer · Written 2026-12-19 about 20:20 when the usage limit hit.

## Resume
Say "continue". First look at each worktree in `.claude/worktrees/` (`git log`, `git status`): agents below were still running and may have finished, or died with uncommitted work (commit it, then relaunch). Builds need `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## On main (gate passed)
T-024b, T-026, T-027, T-042, T-044 to T-049, T-051. Nothing has been pushed this session; nothing uploaded.

## In flight (branch = task/<id>-*)
| Task | State | Next |
|---|---|---|
| T-031 integration | Playable run, results, saves, tutorial; finishing pass running | Merge T-052, prove a real finish + relaunch in SliceFlowTests, gate, code review, security check, producer looks at screenshots |
| T-043 roundabout | Gate passed before the review; must: faster JunctionClipper | Confirm same mesh and timings, re-review, gate, merge |
| T-052 autopilot | eb3dedc, gate passed, finishes with no penalties; confirm review running | Merge |
| T-055 security audit | Part 1 running, report goes to docs/reports/ in the main folder (uncommitted) | Fix musts, then a final pass on the release commit and built .app |
| T-056 TestFlight script | Part 1 running (no upload) | Review script, merge |
| T-057 lane taper contract | Architect running | Review, merge, then start T-058 |
| T-058 lane taper | Not started | **Blocks TestFlight**: invisible walls at 1750 m and 3807 m where lanes drop |

## Order to the upload
T-052 -> T-043 -> T-057 -> T-058 -> T-031 (merge main, gate) -> T-032 QA -> T-055 final pass -> T-056 archive and upload.
QA extras: run the 0.5 ms traffic benchmark on a quiet Mac; close look at the speed-camera van stripe; Release load time.

## Permissions from the user
D-P16: upload to internal testers is approved only once the gate, QA and security audit all pass. API key and ids are in git-ignored `secrets/`; signing test passed (local export only).
After the upload, remind the user to revoke the `londondrive-upload` key and delete the .p8 from this Mac.

## Operating notes
At most about 3 gates at once on this Mac: more causes false timing failures. Agents stop at 80 turns: tell them to commit early.
