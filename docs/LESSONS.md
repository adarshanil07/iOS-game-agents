# Lessons
owner: producer. One line each: `- [role] lesson`. Grep for your role before starting a task. Keep under 60 lines.

- [all] Budget is £0: only free-licence assets, free tools and free SDK tiers. Anything paid goes to the producer first.
- [game-designer] No random rewards (no wheels, no mystery boxes): daily rewards are a fixed 7-day calendar.
- [security-compliance] US age-assurance laws: Texas in force 2026-06-04; California and Alabama 2027-01-01; Utah (May 2027) and Louisiana (Jul 2027) delayed. Re-check dates before each release.
- [art-audio] Shop spin-offs: copy the building, layout and colour feel, never the name or logo; no near-spellings or sound-alikes of the real name.
- [technical-architect] OSM data carries real shop and brand names: the map import must strip them; QA greps the built app for them.
- [growth-liveops] Avoid famous names in titles (e.g. Charlie Brown, Houdini) even when a real place shares it; App Store Connect IDs are permanent, so never put the working title or old mode names in them.
- [all] Min iOS is 26.0: run the gate with SIM="iPhone 17 Pro" (parallel tasks: "iPhone 17", "iPhone Air"). The iPhone 16 simulators run iOS 18 and cannot run the app.
- [all] Checks must fail closed: a missing input file or failed encode is an error, never an empty list or a 0 digest.
- [all] Every test needs at least one #expect on real behaviour; a test that only runs code proves nothing.
- [platform-ui-engineer] Gestures need accessibility actions (VoiceOver, Switch Control); HUD must never cover the player car; HUD sizes use @ScaledMetric.
- [all] Parallel gates on one Mac load the CPU: timing tests and UI smoke tests can fail spuriously. Re-run once before debugging; never loosen a timing bound to pass.
- [producer] Agent worktrees can start from an old commit (T-035 started at the last pushed commit). Check `git merge-base` right after launch and merge main into the worktree before the agent edits shared files.
- [all] Never write the banned-list words in docs (one is the common word for a command-line terminal; say "terminal"). The docs audit flags every use.
- [producer] After merging main into a task branch, re-run the gate before merging back: two separately green branches can fail together (T-022 test-support change broke 8 T-025 tests).
- [gameplay-engineer] Open your own screenshot and compare it with the previous one before reporting done: the T-027 car was drawn flat on a ramp and lost its wheels with every test green. Prove the cause before fixing (the producer's first guess was wrong).
- [gameplay-engineer] Reward rules must cover every path: save, results screen and multi-section runs (T-026 paid Coins for an implausible finish).
- [producer] Code review reads code only: look at every new screenshot yourself before merging a visual change.
- [producer] Run the deciding gate alone and from a clean build: incremental builds hide warnings and several simulators at once get test apps killed.
- [producer] Create a worktree before launching its agent, and cut QA into parts of at most 45 turns with the report written from the start (T-032 lost two runs).
- [qa-engineer] Compare the slice list in GDD 9.1 row by row with what is on screen: T-032 rated a missing finish effect as minor, and most of the feel table was not shown.
- [game-designer] Derive times from the road's speed limits and check them with the bots: the first medal times needed an average of 54 mph on a 50 mph road.
- [gameplay-engineer] Rules that involve the player need human reaction time (about 1 s): a bot that brakes at once hides unfair traffic. Perception must cross road joints.
- [all] A test must be able to fail: never compare a value with itself, and name the test after what it checks.
- [producer] On the 8 GB M2, three gates at once push load to ~65 and the UI tests (Credits, SliceFlow, Pause) time out: run at most 2 gates together and the deciding pre-merge gate alone. (2026-12-20)
- [producer] On the 8 GB/228 GB M2, every gate's build/ folder is 2-3 GB. Three gates at once filled the disk (ENOSPC), which blocks every shell. Keep at least 8 GB free before starting a gate, delete build/ and .build/ right after each gate, and only let agents gate one at a time. (2026-12-21)
- [producer] The scheduled unattended resume fired at 01:24 instead of 05:05, because the date-based sleep misfired, and it ran alongside the live producer, both editing one worktree. A scheduled resume must first check for a live producer (a lock file such as build/resume/producer.lock with a fresh timestamp) and exit if one exists. (2026-12-21)
- [producer] The simulator's audio server can wedge for hours (2026-12-22 00:20 onward), and then AVAudioEngine aborts every app launch. When all UI tests crash at launch with AURemoteIO/_ReportRPCTimeout in the reports, it is the environment, not the diff. Run UI tests with silent audio (D-P26). (2026-12-22)
