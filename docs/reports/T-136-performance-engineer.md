# T-136 Graphics Low vs High (performance-engineer)
Root cause: `RunSession` never implemented `RunSessionDriving.setQuality`; the protocol's default no-op ran, so GameUI's setting reached the session and was dropped.
Fix: `RunSession.setQuality` -> `QualitySettings` (Look/QualitySettings.swift), applied every call (next frame, well under 1 s) and re-applied after `WorldLook.attachLook` (which rebuilds sun and haze).
Tier mapping: High = sun shadows to 60 m, haze on, prop stream radius x1. Low = shadows to 21 m, haze off (3 translucent shell passes), prop stream radius x0.6. Shadows override honours `RenderQuality.shadows`.
Render scale: no public RealityKit API found; not done. Post-processing/motion blur: not implemented in the scene yet.
Screens: docs/reports/screens/T-136-low-b.png, T-136-high-b.png (DEBUG `-renderQuality low|high -autopilot YES`; different run times, so compare haze and distant buildings: Low has none of the far haze and fewer distant buildings).
Frame time (simulator, not reliable): Low 16.7 ms avg / p95 16.7-18.5 ms (60 fps vsync cap). High capture failed (simulator was shut down by another job); simulator is vsync-capped so it would not show a gap anyway. Device numbers needed.
Tests: QualityTests (4) pass.
