# Handoff: Milestone 1 to internal TestFlight
Owner: producer · Written 2026-12-20 about 07:35. Statuses live in docs/TASKS.md.

## Resume
Say "continue". Look at each worktree in `.claude/worktrees/` first (`git log`, `git status`); commit anything left over. Builds need `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## State
- The build for internal TestFlight is on `main` and pushed. Gate passed on a41eded (clean build, quiet Mac); QA (T-032) passed; security approved 61a46c4 and later commits that only touch docs/.
- **Nothing has been uploaded.** The only thing missing is the user's signing decision.

## Left before the upload
1. **The user decides App Store signing (D-P17, open).** Options: docs/release/testflight.md, "Two ways forward on App Store signing". Do not add `-allowProvisioningUpdates` before that. If it is approved, the script change needs a code and security review.
2. `scripts/testflight.sh archive`; check that `grep -ac /Users/ <archived app>/LondonDrive` prints 0; then `upload <full commit hash>` (allowed by D-P16: internal testers only).
3. If Apple rejects the iPad settings (ITMS-90474), see T-081.
4. The user creates an internal tester group in App Store Connect (none yet) and adds themselves.
5. After the upload: the user revokes the `londondrive-upload` key; delete the .p8 from this Mac.

## Next after the upload
T-080 (memory grows about 15 MB per run) before anyone outside the team; then T-075, T-078, T-079, T-082 and the older follow-ups in docs/TASKS.md.

## Decisions waiting for the user
- A run takes about 4:30; the GDD aims for 2 to 3 minutes (T-070 F3). docs/MONETIZATION.md line 91 (200 Coin bonus, 2 to 3 minute run) follows from that choice.
- The public history holds real shop names (R-19): make the repository private or rewrite the history.
- Before external testers: public name, privacy policy, contact address, T-065, T-066.

## Operating notes
- At most 3 agents at once, each with its own simulator. Run the deciding gate alone, from a clean build.
- QA and review agents stop at 60 turns, engineers at 80: ask for the report early and split long jobs.
- Agents without a shell (game-designer) cannot wait for a worktree: create it first. The producer commits their work.
