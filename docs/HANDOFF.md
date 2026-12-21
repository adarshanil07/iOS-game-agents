# Handoff (producer) · updated 2026-12-21 00:40
Resume: read this, docs/TASKS.md, docs/DECISIONS.md (D-P18 = user's direction and defaults), docs/LESSONS.md; continue M2 as producer.
M1 build 509168 is on internal TestFlight. Nothing may be uploaded, bought or published; the user uploads builds from Xcode Organizer.

## On main
T-090 tuning, T-091 art style, T-092 audit, T-093 contracts, T-106 materials. T-098 planned.

## In flight (check each worktree's `git log -3` and `git status` first; commit leftovers)
1. T-095 physics + T-099 keys: MERGED to main.
2. (done)
3. **T-100 mesher** `.claude/worktrees/t100-mesher` (branch from T-097 map v2 + T-097b tests): engineer running. Needs draw estimate ≤150 at all presets. When done: code review, look at docs/reports/screens/T-100-charlie-browns.png, then merge T-097 branch + T-100 together after T-095 is on main (DrivingKerbTests 5-vs-4 through streets needs a decision; see T-098).
## Next
T-098 RoadNetwork v2 → T-101 traffic on v2 → T-103 scoring depth/HUD → T-104 settings → T-112 audit → QA (T-032-style) → release-manager archive for the user to upload.
## Rules of thumb
Max 2 gates at once on this 8 GB Mac; deciding gate alone. Agents stop at 80 turns: brief them to report early. Clear ~/Library/Developer/Xcode/DerivedData if disk < 4 GB.

## Update 2026-12-21: T-113
- T-113 code is committed at 826c706 on branch worktree-agent-a23be682cc49429e6. It adds a DEBUG `-holdSplash` flag and the `launchPastSplash` helper.
- Still owed before merge:
  - 5 clean runs of the Credits/SliceFlow/Pause UI tests, plus the gate, on a quiet simulator, run after the T-100 gate has finished;
  - a splash screenshot;
  - code review: APPROVED (follow-up is T-114).
- Then merge it and delete build/ in that worktree.
