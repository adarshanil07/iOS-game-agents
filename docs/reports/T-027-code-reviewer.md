# T-027 phase 2 code review (round 1)
Owner: code-reviewer (recorded by the producer, who checked items marked * against source or route data) · Verdict: changes requested

## Must
1. * `RunSession.restart()` uses `try?` and silently keeps the old run when it fails. It must fail visibly.
2. * `RunSession.activeVans()` uses `try?` and returns no vans, so the simulation could enforce a van the player cannot see. Propagate the error from init.
3. Vehicle draw calls: each vehicle is a clone with about 5 materials (`SceneModels.swift`, `VehicleSync.swift`), about 125 draws for 25 vehicles. Merge to 1-2 materials per model and instance or pool.
4. `RunSession.placeProps` places every sign, camera and van of the whole route at start. Enable them by distance from the player.
5. * `Task.detached` in `RunSession.load` and `WorldPreviewModel.load` ignores cancellation. Add a cancellation handler and check before building on the main actor.

## Should
6. * `RouteGeometry.addProp` ignores `kind`; all 37 props are closures (14 `block.bollards`, 12 `block.roadClosedBarrier`, 11 `block.roadworks`) drawn as identical orange boxes. Give each kind its own simple look.
7. * Sky is a full-screen sphere with culling off. Use a clear colour or environment if that is cheaper.
8. The `charlieBrownsBudget` test counts tile parts only. Add vehicles and props to the draw estimate.
9. `RunSessionTests` has shared mutable static state.
10. `collisionPushInMinDistanceMetres` is decoded but unused; check against the GDD camera section.

## Later (performance task, measured on a device)
SpeedLines uses 28 separate transparent entities; `VehicleSync.apply` writes every entity every frame; check HUDSnapshot allocations; lane-line z-fighting.

## Separate task: T-043
* Roundabout looks fragmented because `RouteGeometry.addRoad` builds each road as an independent ribbon with its own kerbs and no junction pass.
