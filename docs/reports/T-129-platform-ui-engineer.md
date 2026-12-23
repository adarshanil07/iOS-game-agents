# T-129 platform-ui-engineer
- `SensitivityRange` (GameServices, SaveSupport.swift) is the one shared source: decoded from controls.json `steeringM2.sensitivityRange`, used by `InputProcessor` (Config.sensitivityRange, TiltSteering) and `SaveRepair` (SaveLimits.sensitivityRange). Invalid ranges fall back to 0.5...2.0 / 1.0.
- `DeviceTierRule` (QualityApplier.swift) loads graphics.json; model allowlist, then memory, then defaultTier. Missing file = old rule. No bundle change needed: data/tuning is a folder reference in the Xcode project.
- Tests: non-default range (GameUI + GameServices), non-default tier rule, fallback pinned to shipped file.
