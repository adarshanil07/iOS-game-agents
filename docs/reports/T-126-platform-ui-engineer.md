# T-126 platform-ui-engineer (not built or tested: disk tight, queued gate compiles)

- GameConfig.steering (SteeringOptions from controls.json) feeds SaveLimits.steeringSchemes / sensitivityOptions.
- RunViewModel.refreshQuality() runs at init (run start), on graphics setting change, in-game and system Reduce Motion change (GameView onChange), thermal (polled 1 s in frame(), hysteresis: serious/critical down, nominal up), and on resume. Applies only when the RenderQuality differs. Device tier = installed memory >= 7 GB (QualityApplier.detectDeviceTier; GameWorld has no detection).
- InputProcessor.Config.sensitivity: clampedSensitivity (non-finite or <= 0 -> 1.0, else 0.5...2.0; no Int()); re-clamped in steerValue. It scales the touch-to-steer map only; the PlayerInput stays in -1...1, so ranked validity is unaffected and it is not in RunSetup. Security-compliance please confirm.
- SaveRepair with empty sensitivityOptions clamps to 0.5...2.0.
- Pickers: list plus the saved off-list value; options come from environment steeringOptions set in ShellView from config (Screens.swift call site untouched, outside paths).
- Tests added: NaN/1e308 input, midpoint snap (1.125 -> 1.0), empty-options clamp, picker choices, config limits, tier detection; renamed the applier test.
- Screenshot of Low vs High not taken (no simulator, per instruction): needs the gate phase.
