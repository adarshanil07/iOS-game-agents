# T-020b technical-architect notes
owner: technical-architect · 2026-12-19

## Done
- **Route files bundled:** folder reference `data/routes` -> `LondonDrive.app/routes/` (checked: `routes/r1s1.route.json` in the built app). Everything in `data/routes/` ships.
- **CREDITS OSM date:** `<YYYY-MM-DD> per section` -> `2026-12-19 (r1s1)`, from `r1s1.route.json` `provenance.osmExtractDate`.
- **Attribution:** ARCHITECTURE §8 (old line 178) now quotes the rule 5 string word for word. New contract constant `Provenance.osmAttribution` = "Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright".
- **HUDSnapshot:** `nearestTrafficAheadMetres: Int?` (whole metres, plan view, centre to centre) and `nearestTrafficAhead: VehicleID?` (for the tutorial ring). "Ahead" = in front of the heading and within max(4 m, 0.5 x forward distance) to either side. Pure helper `HUDSnapshot.nearestTrafficAhead(of:in:)` for tests.
- **Signing:** `Shared.xcconfig` keeps `DEVELOPMENT_TEAM =` and `#include? "Signing.local.xcconfig"`; `.gitignore` already has `*.local.xcconfig` (no change needed). Verified: with the file, `DEVELOPMENT_TEAM` resolves to the secrets value; the gate passed without it. The one-line command that creates it is in `Shared.xcconfig`. The worktree agent cannot write into the main checkout, so **the file still has to be created there** (producer or user runs the command from the repo root).
- **Gate:** GameServices tests were never skipped. xcodebuild ran all 36. The summary printed only the last two Swift Testing runs, so it looked like they were skipped. `gate.sh` now writes `build/gate.xcresult`, prints passed/total per bundle, and **fails if any `.testTarget` in `Packages/*/Package.swift` (or `LondonDriveUITests`) ran no tests**. The negative case is checked.
- **GameServices -> WorldAssets** dependency added (no cycle: WorldAssets depends on nothing).
- **Contracts (all additive, existing callers compile unchanged):**
  - `CameraData.placement: VanPlacement?` (`verge` | `sideRoadMouth`), init param defaults to nil, omitted from JSON when nil (route file bytes are unchanged until the pipeline sets it).
  - `CameraType(levelType:)` maps `mobileSpeed` -> `.mobileVan`. Decoding accepts the alias; encoding always writes `mobileVan`.
  - `FeelPlaying` gains `setReduceMotion(_:)` and `setEffectsVolume(_:)` (`FeelPlayer` already had both, so no impl change).
  - `RunSetup.vanSeed: UInt64`, init param `vanSeed: UInt64? = nil` (defaults to `seed`). It is encoded only when it differs from `seed` and decodes to `seed` when missing, so old saves and the pinned `DigestTests` digest stay valid. `RunResult.vanSeed` and `GhostTrack.vanSeed` read it from `setup`.
- MapPipeline tests still pass against the new contracts (40/40).

## Follow-ups (outside my paths)
1. **Pipeline attribution (blocks the rule-5 acceptance for the data):** `tools/MapPipeline/Sources/MapPipelineCore/Build/LevelInput.swift:158` still writes "© OpenStreetMap contributors, ODbL". It should use `Provenance.osmAttribution`; then rebuild `r1s1.route.json` (map-data owner, gameplay-engineer). `CoreTestSupport/Fixtures.swift:17` (qa) has the same old string.
2. **Pipeline van placement:** set `CameraData.placement` from `mobileVanCandidates[].placement`, and use `CameraType(levelType:)` (map-data owner).
3. **vanSeed callers:** whoever builds a Time Trial `RunSetup` (GameUI `RunSession` start, platform-ui-engineer) must pass a fresh random `vanSeed`. The default (= seed) is right only for Clean Licence. Enforcement (T-025) seeds the van generator with `setup.vanSeed ^ placementSeedSalt`. Test: two Time Trial runs with different van seeds have identical traffic.
4. **Settings -> FeelPlaying:** GameUI can now call `setReduceMotion` and `setEffectsVolume` through the protocol.
5. **Tutorial step 3** (T-028) reads `hud.nearestTrafficAheadMetres <= 60` and rings `hud.nearestTrafficAhead`.
6. **DECISIONS.md** (not in my paths). Proposed entries: D-A: vanSeed is omitted from the encoding when it equals seed (keeps digests stable); D-A: the gate requires every declared test target to run.

## Affected parallel tasks
T-022 RoadNetwork: no impact. T-025 Enforcement: new `placement` and `vanSeed` are available; the old API is unchanged. T-028 tutorial: new HUD fields.
