# T-020 / T-021 / D-P08 security and compliance review
owner: security-compliance · 2026-12-19 · I flag legal risk; I am not a lawyer.

Inputs: `build/review/T-020.diff`, `build/review/T-021.diff`, `docs/DECISIONS.md` D-P08, worktree `.claude/worktrees/agent-a9db6f3535dd659c1` (commit 1446933). No real shop or brand names appear in this report.

## Summary

| Item | Verdict | Musts |
|---|---|---|
| T-020 map pipeline (fetch + build r1s1) | changes-requested | 3 |
| T-021 level data r1s1 | changes-requested | 1 |
| D-P08 mobile speed-camera van | approve with conditions | 1 (wording of D-P08 / rule 8) |

## 1. T-020 map pipeline

### Checks that pass

- **Names stripped, fail closed.** `TagFilter` is an allow-list; `brand*`, `operator`, `name:*`, `website`, `phone`, `addr:*` etc. are forbidden prefixes; POIs can never be classified as highways, so a shop `name` never survives. Shop slots carry only `spinOff` + generic `category`. `destination*` tags are dropped unless the banned list is loaded, then rewritten to spin-offs. `Commands.build` throws if the banned list cannot be loaded; `audit --banned <missing>` exits 2 (checked).
- **Name audit run (banned list from `secrets/`, contents not printed):** `data/`, `tools/MapPipeline/Sources`, `Tests`, `Package.swift` in the worktree: 45 files, **0 hits**, including the generated `data/routes/r1s1.route.json`. Road `ref` values in the output are road numbers and street names only.
- Test fixture brand string replaced by a made-up one (`A&Z`): good.
- **TfL key:** the fetcher is OSM-only and never calls `TflKey`; `--tfl` is rejected; `Secrets.swift` unchanged (Keychain service `tfl-app-key`, env fallback, never printed). `git log --all -p` scan for a key value: 0 hits. `build/map-cache/` is git-ignored.
- **No network in the app:** the pipeline lives in `tools/`, not linked into `App/` or `Packages/`; no `URLSession` in app code. The Overpass request sends only a bounding box and a generic User-Agent (no personal data).
- **ODbL:** route file carries `provenance.attributions = ["© OpenStreetMap contributors, ODbL"]`, extract date and pipeline version, so the Derivative Database is dated and reproducible from extract + pipeline (R-12).

### Must fix

1. **[must] Opposite-carriageway cameras are attached to the player's route (rule 8, D-P08).** `Build/Features.swift` `cameraData` snaps every slice `fixedSpeed` camera to the nearest **route** road within 60 m and sets `enforcesRoad` and `triggerLine` there. In the generated file both OSM cameras (which T-021 proved sit on the **eastbound** ways 1532189723 and 130751868) enforce westbound route roads `rt04` (way 230307626) and `rt18` (way 130751518), with trigger lines across the westbound carriageway. That puts a fixed camera on the westbound carriageway that does not exist in OSM, which rule 8 forbids. After T-021 merges, `facingVerified` would also become `true`, which makes it worse.
   Fix (gameplay-engineer; `LevelInput.swift` is in the T-020 paths): decode `osmWay`, `carriageway` and `enforcesPlayerRoute` on `LevelSection.Camera`; match the camera to the built road whose `source` contains `osmWay` (opposing roads included), falling back to nearest **opposing** road when `carriageway` is not the route direction; **throw** if a camera with `enforcesPlayerRoute == false` would land on a `role == .route` road. Add a `BuildTests` case for this. If the `CameraData` contract cannot express "flashes AI only", ask the architect; do not encode it as a route camera.
2. **[must] Rebuild `data/routes/r1s1.route.json` from the T-021 level data** after T-021 merges (current file is from the old data: old start point, old shop09 category, cameras as above), then re-run `map-pipeline audit --banned secrets/banned-names.txt data` and record "0 hits" in the T-020 report.
3. **[must] `docs/CREDITS.md` has no OpenStreetMap row.** Rule 2 requires the row before OSM-derived data is committed, and this is the first committed derived database. Owner art-audio: source `openstreetmap.org`, licence ODbL 1.0, commercial use yes, attribution text exactly as rule 5, extract date, note "Derivative Database: data/routes/*.route.json, produced by tools/MapPipeline; Produced Work: the game".

### Should

- `Commands.build` should run `NameAudit` on its own output and fail the build on any hit (defence in depth; today it is a separate step).
- Highway `name` is kept for named classes (street names on signs). Fine now (audit clean); keep the audit in the gate so a road named after a business is caught.
- Non-blocking, pre-existing: an audit of the whole `docs/` tree finds hits in `docs/ARCHITECTURE.md`, `docs/reports/T-003-technical-architect.md`, `docs/reports/T-005-security-compliance.md`, `docs/reports/T-012-game-designer.md` and binary noise in `docs/reports/screens/T-003.png`. None are in T-020's diff and none ship in the bundle, but the repo is public (R-19, D-P09). Producer: open a clean-up task (replace with spin-off ids or generic words).

## 2. T-021 level data

### Checks that pass

- Cameras: `r1s1_cam1`/`cam2` stay `source: osm`, `carriageway: eastbound`, `enforcesPlayerRoute: false`, with evidence. No camera invented for the westbound route. Rule 8 met.
- Shops: no real names; OSM ids and generic categories only; `shopsNote` and the report keep names out. Chain/independent flags and OSM ids in a public file are acceptable (no names).
- Sources: OSM via Overpass mirror and OSM API (ODbL), no Google/Apple/Street View sources, no FOI or camera databases.
- `hud.json` colour change: no compliance impact.

### Must fix

1. **[must] Rule 23: "Charlie Brown's Roundabout" is shortened in names that reach the app.** In `data/levels/r1_a406_westbound.json`:
   - route `name`: `A406 North Circular: Charlie Brown's to Great Cambridge Road` → `A406 North Circular: Charlie Brown's Roundabout to Great Cambridge Road`
   - `sections[r1s1].name`: `Charlie Brown's to Crooked Billet` → `Charlie Brown's Roundabout to Crooked Billet` (this string is copied into `data/routes/r1s1.route.json` `name` and so into the bundle)
   - `keyPoints[1].name`: `Charlie Brown's (M11 link diverge)` → `Charlie Brown's Roundabout (M11 link diverge)`
   Same fix in the GDD in T-033: §3b first-run text ("Charlie Brown's to Crooked Billet", "Charlie Brown's flyovers"), §6.1 table and §9.2 table.

### Should

- `shopsNote` still says the real-name list is `docs/reports/T-007-game-designer.md`; point it to `secrets/shop-names.md (local only)`.
- `r1s1_shop02` is `backgroundOnly` with "sign not readable": art must still give it its spin-off sign art (no real sign texture at low detail either).

## 3. D-P08 mobile speed-camera van (westbound r1s1)

Verdict: **does not breach rule 8's purpose** (no fixed camera is made up, real cameras stay where OSM puts them and flash AI only), **but** rule 8 also says "Mobile vans are random per run", and GDD §4.6 places vans "from the run seed" in Clean Licence only. A van at one fixed design spot in every run conflicts with that sentence. Use one of:

- **Option 1 (no rule change, preferred):** the van's position is drawn from the run seed among at least 3 design candidate spots on r1s1 westbound (laybys, verges, side-road mouths). The first-run tutorial may use a fixed seed.
- **Option 2:** I amend rule 8 to add: "Exception (D-P08): the r1s1 slice may place one mobile speed-camera van at a fixed design position on the westbound carriageway. It is `type: mobileSpeed`, `source: design`, `illustrative: true`, and is not taken from any real enforcement-site list."

Conditions either way:
1. Level data: `type: mobileSpeed`, `source: design`, `illustrative: true`, no `osmNode`; never on a pole, gantry or fixed-camera housing.
2. Spots chosen from road geometry only. Never from police, TfL, council or safety-camera-partnership site lists, FOI files or commercial databases (rule 4). Record the method in the level file.
3. Enforces the posted OSM limit at that point (50 mph on r1s1 after 759 m), rule 6.
4. Livery: our fictional force or a generic "speed enforcement" van. No real partnership name or logo, no Met or TfL marks, no copy of a real van layout (rules 7, 15).
5. Copy: no "real camera here" text; the About note "Camera positions are illustrative and may not match real enforcement cameras." covers vans; no store or marketing claim about A406 camera positions (R-14, Apple 1.4.4).
6. **[must] D-P08 wording:** replace "a parked, clearly marked van that game design places in r1s1" with "a parked, clearly marked mobile speed-camera van at a seeded design position on the r1s1 westbound carriageway (`source: design`, `illustrative: true`); the two real OSM cameras stay on the eastbound carriageway and never enforce the player." (If Option 2 is chosen, say "fixed design position" and note the rule 8 exception.)

## Sign-off: T-020 + T-020c (map pipeline), 2026-12-19

Inputs: `build/review/T-020.diff`; worktree `.claude/worktrees/agent-a9db6f3535dd659c1` at 2258652 (T-020c fix round 2 + main merged). Verdict: **approve**, 0 musts open.

| §1 must | Status | Evidence |
|---|---|---|
| 1 Camera on its own carriageway | pass | Rebuilt `data/routes/r1s1.route.json`: `r1s1_cam1` enforces `op1532189723`, `r1s1_cam2` enforces `op130751868`, both `role: opposing`, source way = the camera's own OSM way; no `route` road has either way as a source. `Features.cameraData` filters to the camera's `osmWay` among opposing roads and throws if the way is a route way, is not opposing, or (no way given) a route road is nearer. Tests: HardeningTests "opposite carriageway enforces its own way", "throws if a non-enforcing camera would land on a route road"; BuildTests r1s1 eastbound check. |
| 2 Rebuild + audit | pass | Rebuilt from T-021 level data. Vans `r1s1_van1..4`: `type mobileVan`, `origin design`, `illustrative true`, `facingVerified false`, source `levelData`, on route roads rt05/rt12/rt14/rt20. `map-pipeline audit --banned secrets/banned-names.txt data` (worktree): 25 files, 51 names, **0 hits** (list not printed). Missing list: exit 2. |
| 3 OSM CREDITS row | pass (on main) | Extract-date placeholder to be filled by T-020b when the route is bundled; not a merge blocker. |

Other checks:
- **Self-audit fails closed:** `Commands.build` writes to a temp file, runs `NameAudit` on it, throws on any hit (entry numbers only) before the move; write, audit and read errors all propagate; temp file removed in `defer`. `NameAudit.run` throws on no paths, nothing scanned or any unreadable file. Test proves an existing route file is untouched after a failing build.
- **Fetch hardening:** rejects Overpass answers with a remark, no elements or no `timestamp_osm_base`; tested.
- **TfL key:** no `TflKey` use in `Fetch/` or `map-pipeline`; `--tfl` exits 64; the only network call is the Overpass `URLSession` in the tool (not in the app). Re-fetch went to overpass-api.de only.
- `swift test` in `tools/MapPipeline`: 40/40.
- `provenance`: ODbL attribution, extract date 2026-12-19, pipeline version, present.

Should (non-blocking, gameplay-engineer, next pipeline task):
- `Features.swift`: `enforcesPlayerRoute ?? true` defaults a fixed camera with no flag to the player route. Fail closed instead: throw when a `fixedSpeed` slice camera lacks `enforcesPlayerRoute`, and cross-check `carriageway` against the route direction (decoded today but unused for fixed cameras).
- Level-data length drift (5273 vs 5289.8 m, 0.3%) is cosmetic; designer to rescale per the T-020c report.
