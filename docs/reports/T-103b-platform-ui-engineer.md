# T-103b HUD gear, rev bar, drift score (platform-ui-engineer)

Not built or tested (disk tight); the queued gate compiles it. Screenshot pending the gate phase.

- HUDFormatting: gear, rev, drift text and `driftOutcome` helpers, with tests in HUDFormattingTests.
- HUDViews: GearReadout, RevBar (red zone from 85%, tick mark), DriftPill, placed bottom left above/beside the speedometer.
- Reduce Motion: no pulse, numeric transition or scale; fades only. VoiceOver labels on all three.
- Hook for T-126 owner: HUDSnapshot has no drift end. The pill infers banked or lost from `points` rising by the last drift score.
  A model hook forwarding `GameEvent.DriftEnd` (outcome and score) would be exact: add a parameter to DriftPill.
