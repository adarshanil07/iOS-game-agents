# T-034 Remove real shop/brand names from older docs
owner: security-compliance · 2026-12-19

## What changed
Names are given as entry numbers in the git-ignored list `secrets/banned-names.txt` only.

| File:line | Entry | Replaced with | Meaning kept |
|---|---|---|---|
| docs/ARCHITECTURE.md:175 | #6 | "A&Z" (made-up example) | example of a name with "&" for whole-word matching |
| docs/ARCHITECTURE.md:227 | #10 | "zsh" | built-in macOS tools |
| docs/reports/T-003-technical-architect.md:56 | #10 | "app frame" | T-028 scope (GameUI app frame, controls, HUD) |
| docs/reports/T-003-technical-architect.md:117 | #10 | "app frame" | same |
| docs/reports/T-003-technical-architect.md:135 | #6 | "A&Z" | the test case name (tests already use A&Z since T-020) |
| docs/reports/T-005-security-compliance.md:213 | #10 | "similar" | generic emblem example (the brand-specific list stays in secrets/) |
| docs/reports/T-012-game-designer.md:18 | #10 | "terminal" | no command-line tool was available |

docs/SECURITY.md §6 Leaderboards gains: leaderboards never submit values read from the save; only the result of a run just finished in this session, after the plausibility check.

Entry #10 is also an ordinary English word, so the whole-word audit flags every ordinary use. It stays in the list (a real fuel brand that can appear in map data). Team rule: do not use that word in docs, code or data; say "terminal", "command line" or "app frame".

## Audit (map-pipeline audit, docs/ minus *.png, against secrets/banned-names.txt)
Result: 38 files, 5 hits (7 lines), all in files outside T-034's paths. 0 hits in the five T-034 files.

| File:line | Entry | Owner / fix |
|---|---|---|
| docs/TASKS.md:14 | #6 | producer: say "the old real-chain example" or drop it |
| docs/TASKS.md:24 | #10 | producer: rename T-028 to "GameUI app frame, controls and HUD" |
| docs/TASKS.md:61 | #6 | producer: same as line 14 |
| docs/reports/T-020-code-reviewer.md:4 | #6 | code-reviewer or producer: "no real-chain example left" |
| docs/reports/T-033-game-designer.md:38 | #10 | game-designer or producer: "terminal" |
| docs/reports/T-033-game-designer.md:55 | #10 | same |
| docs/reports/T-035-game-designer.md:24 | #10 | same |

None are accepted as false positives: a public repo should not carry them, and the fixes are one-word edits. Once the producer authorises those files (or does it), re-run the audit for 0 hits.
The PNG screenshots are excluded (binary noise, R-19 already noted). Git history still holds the old text; rewriting public history needs `git push --force`, which is blocked and is the user's decision. Risk is low (the words are ordinary or appear only as an example).
