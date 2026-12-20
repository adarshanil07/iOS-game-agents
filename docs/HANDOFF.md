# Handoff: Milestone 1 to internal TestFlight
Owner: producer · Written 2026-12-20 about 05:50. Statuses live in docs/TASKS.md.

## Resume
Say "continue". Look at each worktree in `.claude/worktrees/` first (`git log`, `git status`); commit anything left over. Builds need `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## State
- The whole slice is on `main`: driving, traffic, roundabout, lane drops, saves, medals, on-screen messages. Full gate passed on be49ced (clean build, quiet Mac, no test app restarts).
- Running: T-032 part B (QA of Release, iPad, small iPhone; branch task/T-032-part-b) and the T-055 final security pass (branch task/T-055-final).
- **Nothing has been uploaded.**

## Left before the upload
1. Fix any blocker from those two; after a code change, gate again and repeat the security pass on the changed files.
2. **The user decides App Store signing (D-P17, open).** The options are in docs/release/testflight.md, "Two ways forward on App Store signing". Do not add `-allowProvisioningUpdates` before that.
3. `scripts/testflight.sh archive`, then `upload <full commit hash>` (allowed by D-P16: internal testers only, all checks passed).
4. The user creates an internal tester group in App Store Connect (there is none yet) and adds themselves.
5. After the upload: revoke the `londondrive-upload` key and delete the .p8 from this Mac.

## Decisions waiting for the user
- A run takes about 4:30; the GDD aims for 2 to 3 minutes (T-070 F3). docs/MONETIZATION.md line 91 (200 Coin bonus, 2 to 3 minute run) follows from that choice.
- The public history holds real shop names (R-19): make the repository private or rewrite the history.
- Before external testers: public name, privacy policy, contact address, T-065, T-066.

## Operating notes
- At most 3 agents at once, each with its own simulator. Run the deciding gate alone, from a clean build.
- QA and review agents stop at 60 turns, engineers at 80: ask for the report early and split long jobs.
- Agents without a shell (game-designer) cannot wait for a worktree: create it first. The producer commits their work.
