# Handoff (producer) · 2026-12-20 late · usage limit reached
Resume: "Read docs/HANDOFF.md, TASKS.md, DECISIONS.md (D-P18), LESSONS.md and continue M2 as producer."
M1 build 509168 is on internal TestFlight (user uploaded via Xcode Organizer; signing option (a)).

## Merged on main (M2 so far)
T-090 design + tuning (pace Time Trial, penalties 10/5/8 s, medals), T-091 art style, T-092 audit, T-093 contracts (route v2, DMath), T-106 PBR materials.

## Branches waiting (worktrees in .claude/worktrees/)
- **T-095 physics** `worktree-agent-a30cf27b7842b18cd`: model done, review = physics correct. Open: T-095 part 3 agent was retuning the app autopilot (GameWorld Run/**) + DEBUG overlay — check its commit/report. Then fix round for review shoulds 3-8 (docs: see review summary in T-095 report or re-review), architect bumps SimulationVersion to 2 (Replay.swift) and signs off C9, DrivingKerbTests 5-vs-4 through streets once T-097 merges.
- **T-097 map v2** `worktree-agent-a73e0183c4d75fa0d` (+ T-097b test updates 49095b5): full Charlie Brown's ring, edges, structures; MapPipeline 65/65. Blocked on draw budget (164-186 vs 150) → needs T-100.
- **T-100 mesher** worktree `t100-mesher` (branch from T-097) created, NOT started. Brief = TASKS "T-100".
- **T-099 handling keys** worktree `t099-handling` created, NOT started (designer, no shell: producer commits).
Merge order: T-095 → (T-097 + T-100 together) → T-098 RoadNetwork v2 → T-101 traffic → T-103 scoring depth → QA → TestFlight build (user uploads).

## Notes
- 8 GB M2: max 2 gates at once; deciding gate alone (LESSONS). Agents stop at 80 turns: brief them to report early.
- T-112 (audit scans image metadata only) must land before the next TestFlight verify.
