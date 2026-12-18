---
name: swift6-concurrency-games
description: Swift 6 strict-concurrency rules for this game. Use when writing or reviewing code that crosses actors, uses async/await, Tasks, StoreKit listeners, or touches RealityKit and SwiftUI from background work.
---

# Swift 6 concurrency in the game

- **UI and RealityKit are main-actor.** SwiftUI views, `RealityView` content, entities and systems run on the main actor. Don't touch them from background tasks.
- **GameCore is value types.** State, inputs, events and tuning are `struct`/`enum` and `Sendable`. The simulation step is a synchronous pure function; no actors needed inside GameCore.
- **Services are actors or main-actor classes** behind protocols. Long work (loading, saving, network) is `async` and off the main actor; results come back as `Sendable` values.
- **Tasks have owners.** Keep a reference to every long-lived `Task` (for example the StoreKit `Transaction.updates` listener) and cancel it when its owner goes away. Check `Task.isCancelled` in loops. Prefer `.task {}` in SwiftUI, which cancels automatically.
- **No escape hatches without a reason.** `@unchecked Sendable`, `nonisolated(unsafe)` and `@preconcurrency` need a comment saying why it is safe; reviewers reject them otherwise.
- **Closures and cycles.** Use `[weak self]` in stored closures and subscriptions held by the object they capture.
- **Time and randomness.** Pass a clock and a seeded random generator in; never call `Date()` or the system random generator in GameCore.
