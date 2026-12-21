# T-104 settings and save v2 repair (platform-ui-engineer)
- SaveLimits gains steeringSchemes and sensitivityOptions (defaults equal controls.json; a test pins them). SaveRepair resets unknown schemes, resets non-finite/<=0 sensitivity to 1.0, snaps others to the nearest option (clamped first). Tests: SaveRepairSettingsTests.
- GameUI Settings/: SteeringOptions (controls.json view + display names), GameplaySettingsSections (assists Full/Some/Off + Custom, steering style, sensitivity, graphics), QualityApplier (RenderQuality.resolve then session.setQuality). Tests: SettingsGameplayTests.
- One line added to Screens.swift SettingsView: `GameplaySettingsSections(settings: settings)` (outside listed paths; needed to show the rows).
## Follow-ups for others
- GameConfig.saveLimits() (not mine) should pass steeringSchemes and sensitivityOptions from controls.json.
- RunViewModel/RootView (T-114 or producer): call `QualityApplier.apply(settings.values, to: session, deviceTier:, thermalDowngrade:, systemReduceMotion:)` at run start and when graphicsQuality, thermal tier or Reduce Motion changes. Not wired: the Settings sheet has no session.
- Input code must still clamp sensitivity itself (defence in depth).
- Screenshot is the raw XCUITest capture (cropped by a simulator orientation quirk); shows the new Driving assists row.
