---
name: realitykit-game-patterns
description: How this studio structures a 3D iOS game with RealityKit, SwiftUI and a pure-Swift GameCore. Use when designing or writing GameWorld code, reviewing RealityKit code, or fixing 3D performance.
---

# RealityKit game patterns

Check current Apple documentation (Xcode MCP doc search, or developer.apple.com) before using an API you're not sure of. Never guess an API name.

## Shape of the game

```
SwiftUI GameScreen
 ├─ RealityView { content in ... }    // GameWorld: draws GameCore state
 └─ HUD overlay (SwiftUI)             // GameUI: reads the same state
GameCore.Simulation                   // pure Swift: state + step(input, dt, rng) -> state + events
```
- `GameCore` owns the truth. RealityKit entities are a view of it. Never decide game outcomes from RealityKit collisions alone: report the contact to `GameCore` as an input and let the rules decide.
- Advance `GameCore` on a fixed time step (for example 1/60 s) with an accumulator, so results don't depend on frame rate and simulations replay exactly.

## Entities, components, systems

- Put per-entity data in small `Component` structs; register custom components and systems once at app start.
- Put per-frame behaviour in a `System` with an `EntityQuery`; keep `update(context:)` cheap and allocation-free.
- Keep a dictionary from GameCore ids to entities in one place, created and removed in response to GameCore events.

## Assets

- Load USDZ and Reality Composer Pro content asynchronously (`try await Entity(named:in:)`) during a loading screen, then clone entities for copies.
- Share meshes and materials between copies; for many identical objects use `MeshInstancesComponent` (iOS 26+).
- Use primitive meshes (`MeshResource.generateBox` and friends) as placeholders until final art exists.

## Physics

- Use RealityKit physics (`PhysicsBodyComponent`, `CollisionComponent`) for feel and contacts only when the GDD needs real physics. For arcade movement, move entities kinematically from GameCore state; it is deterministic and testable.
- Known limits reported by developers: fewer joint types than dedicated engines, aggressive sleeping of bodies. Prototype physics-heavy mechanics early.

## Input and camera

- Use SwiftUI gestures (on the `RealityView` or entity gesture components) and translate them to GameCore inputs. Keep touch targets large.
- One camera controller in GameWorld; smooth with simple damping; respect Reduce Motion (less shake, no rapid cuts).

## Effects

- Post-processing (for example bloom) is available on `RealityView` in iOS 26+; use it sparingly and measure frame time.
