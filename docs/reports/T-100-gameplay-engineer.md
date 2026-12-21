# T-100 Road mesher v2 (in progress)
owner: gameplay-engineer · status: doing

Baseline on the T-097 route (before this task): Start 186, Charlie Brown's 164, Flyovers 169 draws; 399 parts in 67 tiles; 427,915 tris.
Only RunSessionTests.charlieBrownsBudget failed at baseline (draw estimates above 150).

Done so far (see end of file for the final state): palette merge of plain-colour kinds into one `paint` slot per tile; PBR loader; edge bands, barriers, junction polygons, structures, terrain.
Bug found: M1 `addRoad` called `addKerbs` once per segment, emitting every kerb n-1 times. Fixed (once per road).

## Part 2 status
- Draw budget: worst preset now 122 (Start), Charlie Brown's 119, Flyovers 111; WorldBuildTests pass.
- Next: grass tint check, retake screenshots, gate.
