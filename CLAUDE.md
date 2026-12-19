# Game studio rules

This repo is one native iOS game, built by a team of agents in `.claude/agents/`.
The main session runs as the **producer** (set in `.claude/settings.json`). Everyone reads this file, so keep it short.

## Stack (do not change without the producer and the user agreeing)

- Swift 6 language mode, strict concurrency complete, warnings treated as errors.
- 3D: RealityKit (`RealityView`, entities, components, systems). Never SceneKit (deprecated 2025).
- UI: SwiftUI. Logic helpers: GameplayKit. Metal only for custom shaders or post-processing.
- Platform: StoreKit 2, Game Center, Core Haptics, AVFoundation, SwiftData or Codable files for saves.
- Tests: Swift Testing for logic, XCUITest for smoke tests. Minimum iOS target is set in `docs/ARCHITECTURE.md`.

## Code layout and ownership

The Architect fixes the exact module list in `docs/ARCHITECTURE.md`. The default is:

| Path | What lives there | Owner |
|---|---|---|
| `Packages/GameCore` | Pure Swift game rules and state. No RealityKit, no UIKit, no SwiftUI. Deterministic: every random number comes from a seeded generator passed in. | gameplay-engineer |
| `Packages/GameWorld` | RealityKit scenes, entities, components, systems, input, camera. Reads `GameCore` state and sends it player actions. | gameplay-engineer (second copy if parallel) |
| `Packages/GameServices` | Saves, StoreKit, Game Center, audio, haptics, analytics, App Attest. | platform-ui-engineer |
| `App/` and `Packages/GameUI` | App entry, SwiftUI menus, HUD, settings, onboarding. | platform-ui-engineer |
| `Packages/*/Contracts` or `GameCore/Contracts` | Protocols and shared types every module talks through. | technical-architect only |
| `*.xcodeproj`, `*.xcworkspace`, `Config/*.xcconfig`, `Package.swift` files | Project and build settings. Source files go in packages or folder-synced groups, so adding a file never edits these. | technical-architect only |
| `Tests/`, `UITests/`, `Packages/*/Tests` | Tests. | qa-engineer (engineers may add unit tests for their own code) |
| `data/tuning/*.json` | Every gameplay number: speeds, costs, health, timers, prices. | game-designer (balancer proposes changes) |
| `Assets/`, asset catalogs, `docs/CREDITS.md` | Models, textures, audio, fonts and their licences. | art-audio |
| `docs/GROWTH.md`, `docs/store/` | Game Center plan, store listing drafts, live-ops calendar. | growth-liveops |
| `docs/` | Specs, plans, reports. Each doc names its owner at the top. | as named |

**Edit only the paths your task lists.** If you need a change somewhere else, stop and report it to the producer. Never edit `Contracts`: ask the architect.

## How work moves

1. All work is a task in `docs/TASKS.md` (format below). The producer creates and assigns tasks.
2. Agents talk through files, not long messages. Put long output in `docs/reports/<task-id>-<agent>.md` and return its path.
3. Every agent's final reply is the **handoff**, at most 12 lines:
   ```
   TASK: T-012 · STATUS: done | blocked | needs-review
   CHANGED: path, path
   GATE: build ok · tests 42/42 · screenshot docs/reports/screens/T-012.png
   NOTES: one or two lines, or the report path
   ```
4. A task is done only when it passes the gate.

## The gate (every change)

1. `scripts/gate.sh` passes: build with zero warnings, all tests green. It prints only errors, so run it instead of raw `xcodebuild`.
2. **code-reviewer** approves (read-only review of the diff).
3. **security-compliance** approves if the change touches purchases, saves, networking, leaderboards, analytics, ads, third-party code, or any asset, name or font.
4. Visual or UI changes: launch on the simulator and save a screenshot to `docs/reports/screens/`.

An engineer gets **3 fix attempts** on a failing gate, then reports `blocked` with the error. No skipping, disabling or weakening tests to get green.

## Spending tokens wisely

- Read the spec section and the files your task names, not the whole repo. Use Grep before Read.
- Never paste build logs into a reply. Delegate builds to **build-runner** or run `scripts/gate.sh`.
- Scale the team to the task: a small fix is one engineer plus the gate, not the whole team.
- Gameplay numbers live in `data/tuning/`. Balance by editing JSON, not code.
- Load a skill only when your task needs it.
- Do not re-run a gate that passed if nothing changed since.

## Learn once

`docs/LESSONS.md` holds one-line lessons from past mistakes, tagged by role. Before starting a task, read the lines tagged with your role (Grep for `[your-role]`). The producer maintains it.

## Task format (`docs/TASKS.md`)

```
## T-012 Player dash ability
owner: gameplay-engineer · status: todo | doing | review | done | blocked
paths: Packages/GameCore/Sources/Movement/**, Packages/GameCore/Tests/MovementTests/**
depends: T-010
spec: docs/GDD.md#movement
acceptance:
- Dash moves the player 4 m over 0.2 s (values from data/tuning/player.json)
- Dash has a 1.5 s cooldown; a test proves it
```

## Human checkpoints

The user approves `docs/GDD.md`, `docs/ARCHITECTURE.md`, `docs/MONETIZATION.md` and `docs/GROWTH.md` before building starts, and every App Store submission (after app-review-preflight reports `ready`).
Nothing is published, uploaded, purchased or sent outside this repo without the user's go-ahead.
