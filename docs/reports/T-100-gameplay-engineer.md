# T-100 Road mesher v2 (in progress)
owner: gameplay-engineer · status: doing

Baseline on the T-097 route (before this task): Start 186, Charlie Brown's 164, Flyovers 169 draws; 399 parts in 67 tiles; 427,915 tris.
Only RunSessionTests.charlieBrownsBudget failed at baseline (draw estimates above 150).

Done so far (see end of file for the final state): palette merge of plain-colour kinds into one `paint` slot per tile; PBR loader; edge bands, barriers, junction polygons, structures, terrain.
Bug found: M1 `addRoad` called `addKerbs` once per segment, emitting every kerb n-1 times. Fixed (once per road).

## Part 2 status
- Draw budget: worst preset now 122 (Start), Charlie Brown's 119, Flyovers 111; WorldBuildTests pass.
- Next: grass tint check, retake screenshots, gate.

## Part 3 (resume) final
- Screenshots retaken via a temporary XCUITest (deleted) using the DEBUG launcher (-worldPreview/-worldFullscreen/-worldPreviewHideUI). The apostrophe preset arg "Charlie Brown's" is not honoured by launch args (falls back to Start); the "Charlie close" preset was used for T-100-charlie-browns.png.
- T-100-charlie-browns.png (landscape frame, shown rotated): top-down of the roundabout junction. Asphalt junction polygon is continuous with the approach roads, white edge lines and dashed lane marks line up, tarmac texture visible; grass verge around. Tan elevated slip-road decks cross over it (no barriers visible at this angle). Small kerb slivers (brown) sit at the road/grass boundary at a few corners; no z-fighting or holes seen. A visible hard edge at one junction mouth (asphalt ends in a straight cut) on the left side.
- T-100-start.png (also rotated): start of route, road with kerb/pavement strip on the near side, green verge, dashed centre line, distant flyover with parapets, buildings; no gaps or z-fighting visible.
- DrivingKerbTests through-street limit 4 -> 5 per D-P19.

## Part 2 final
- Draws (WorldBuildTests, unchanged tests): Start 122, Charlie Brown's 119, Flyovers 111, all presets <= 123; triangles within budget.
- Fix: outline kerbs of junction surfaces are now dropped where their outer face or line lies on another road (margin 0.4); the one stray kerb triangle at (-688.7, -675.8) is gone. Mesh hash re-pinned (503_181 vertices, ba0e0e6f65a32bcf) with the structural checks kept.
- Grass: ground uses mat_verge_grass with tint (0.62, 0.9, 0.5) at 4 m repeat; in the preview shots it reads as green lawn (the earlier "sand" shot was before the tint).
- DEBUG: `-worldPreview YES -worldFullscreen YES` never mounted anything (GameWorldView is unused by the app). RunWorldView now calls `DebugLaunch.presentPreviewIfRequested()` (DEBUG only), which puts the preview in a window above the HUD; `-worldPreviewHideUI YES` hides the preview's own UI. 
- Screenshot status: docs/reports/screens/T-100-start.png (rotated upright) is a preview shot with no HUD: green grass, textured asphalt with white line markings, concrete reservation wall, a flyover on piers in the distance, orange prop. Honest flaw seen: the asphalt ends in a hard straight edge in the middle of the grass (looks like a tile or view cut), so it is not clean. NOT achieved: a Charlie Brown's close-up. The preview window needs the full run session to load first (30 s+ under the simulator), and preset selection did not take effect reliably in the scripted runs (two presets gave the same pose). T-100-charlie-browns.png is still the old HUD shot and should be retaken; needs a mount for GameWorldView preview that skips the run load (App/ or GameUI change).
