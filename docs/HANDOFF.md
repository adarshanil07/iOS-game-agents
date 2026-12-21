# Handoff (producer) · updated 2026-12-21 00:40
Resume: read this, docs/TASKS.md, docs/DECISIONS.md (D-P18 = user's direction and defaults), docs/LESSONS.md; continue M2 as producer.
M1 build 509168 is on internal TestFlight. Nothing may be uploaded, bought or published; the user uploads builds from Xcode Organizer.

## On main
T-090 tuning, T-091 art style, T-092 audit, T-093 contracts, T-106 materials. T-098 planned.

## In flight (check each worktree's `git log -3` and `git status` first; commit leftovers)
1. **T-095 physics** `.claude/worktrees/agent-a30cf27b7842b18cd`: fix round e9cee0e gate PASS; code review APPROVED (2 shoulds folded into T-098). Pending when this was written: architect commit for SimulationVersion 2 + C9 M1-replay handling. Then: merge main in, run `SIM="iPhone 17 Pro" scripts/gate.sh` ALONE, merge `--no-ff`, mark T-095 done.
2. **T-099 handling keys** `.claude/worktrees/t099-handling`: designer edits JSON (no shell). Producer: `python3 -m json.tool` each file, commit, gate, merge (after T-095 merges so keys are read).
3. **T-100 mesher** `.claude/worktrees/t100-mesher` (branch from T-097 map v2 + T-097b tests): engineer running. Needs draw estimate ≤150 at all presets. When done: code review, look at docs/reports/screens/T-100-charlie-browns.png, then merge T-097 branch + T-100 together after T-095 is on main (DrivingKerbTests 5-vs-4 through streets needs a decision; see T-098).
## Next
T-098 RoadNetwork v2 → T-101 traffic on v2 → T-103 scoring depth/HUD → T-104 settings → T-112 audit → QA (T-032-style) → release-manager archive for the user to upload.
## Rules of thumb
Max 2 gates at once on this 8 GB Mac; deciding gate alone. Agents stop at 80 turns: brief them to report early. Clear ~/Library/Developer/Xcode/DerivedData if disk < 4 GB.
