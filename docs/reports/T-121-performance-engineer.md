# T-121 Run wiring
- RunSession.swift:91 and WorldPreviewModel.swift:37 now call RouteWorldBuilder.geometryOrThrow (incomplete geometry throws CancellationError; preview treats it as cancelled).
- IBL: Apple docs not consulted (no lookup done); unclear whether a receiver on an ancestor reaches descendants, so PropStreamer sets ImageBasedLightReceiverComponent explicitly on each spawned prop and on route tiles (extraReceivers = world.root children), pointing at the child "lookIBL" of the session root. It relinks when WorldLook swaps the light entity. Per-update cost: one scan of the root's direct children.
- Test: PropStreamerTests.propsReceiveSkyLight. NOT built or run (disk); the queued gate must compile it.
- No screenshot taken.
