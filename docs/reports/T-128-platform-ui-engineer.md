# T-128 tilt steering (platform-ui-engineer)
- TiltSteering (pure) + MotionSource protocol + MotionSample in InputProcessor.swift; CoreMotionSource (device only) and the run-lifecycle task in ControlsView.swift; tilt tuning + availability in SteeringOptions.swift.
- Tilt feeds the processor through InputProcessor.dragPoints(forSteer:) so ControlsView/RunViewModel need no new API.
- Active only while scheme is tilt, motion available, not paused, no result, scenePhase active; recalibrates at each start (run, resume, foreground) and on orientation change.
- Privacy: CMMotionManager device motion needs no prompt and no Info.plist key. Security to confirm.
- Needs outside my paths: (1) GameplaySettingsSection footer: show SteeringOptions.tiltUnavailableNote when !SteeringOptions.tiltAvailable (picker already lists Tilt). (2) SettingsGameplayTests.swift:68 still asserts supportedSchemes == [drag, button]; update to include "tilt". (3) RootView/RunViewModel: optionally inject env steeringOptions from controls.json (fallback tilt values match the file). No App/ or project edits needed.
