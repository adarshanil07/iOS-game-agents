# Architecture
owner: technical-architect · status: draft | approved (by the user, date)

## Targets
Minimum iOS version · devices · orientation · Swift 6 mode, strict concurrency complete, warnings as errors.

## Modules
| Module | Responsibility | Depends on | Owner | Paths |
|---|---|---|---|---|
| GameCore | Pure deterministic rules and state | — | gameplay-engineer | Packages/GameCore/** |
| GameWorld | RealityKit rendering, input, camera | GameCore | gameplay-engineer | Packages/GameWorld/** |
| GameServices | Saves, StoreKit, Game Center, audio, haptics, analytics, App Attest | GameCore (contracts) | platform-ui-engineer | Packages/GameServices/** |
| GameUI + App | SwiftUI screens, HUD, app entry | all | platform-ui-engineer | Packages/GameUI/**, App/** |

## Contracts
Where they live, and a list of each protocol / type with one line on its purpose.

## Frame and data flow
Input → GameCore.step(fixed dt, seeded rng) → state + events → GameWorld / HUD.

## Save format
Versioning, migration, integrity check.

## Budgets
Frame time · memory · launch time · app size · triangles · draw calls · texture sizes.

## Third-party code
Default none. Each exception: reason, privacy manifest, security-compliance approval.
