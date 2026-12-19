# T-020b security-compliance review

Owner: security-compliance · Date: 2026-12-19 · Scope: build/review/T-020b.diff (pbxproj checked separately), merged on main at 7249c12

**Verdict: approve.** No musts on the T-020b change. Two release blockers outside this task's paths, for the producer to schedule (below).

## Checks

| Item | Result | Evidence |
|---|---|---|
| CREDITS OSM row has the real extract date | pass | docs/CREDITS.md:31 "Overpass API extract, 2026-12-19 (r1s1)" matches `provenance.osmExtractDate` "2026-12-19" in data/routes/r1s1.route.json. Placeholder gone. |
| CREDITS attribution text = SECURITY rule 5 | pass | docs/CREDITS.md:31 last column is `Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright`, word for word. |
| `Provenance.osmAttribution` = rule 5 | pass | Packages/GameCore/Sources/CoreContracts/RouteData.swift:78, exact match. Doc comment says the pipeline must write this constant and not its own copy. ARCHITECTURE.md:180 quotes the same string. |
| data/routes bundled | pass | pbxproj folder reference `data/routes` -> `LondonDrive.app/routes/`. data/routes holds only r1s1.route.json (tracked). No `app_key` in it. The Overpass raw cache goes to `build/map-cache/` (git-ignored, not bundled). |
| Signing optional include | pass | Config/Shared.xcconfig: `DEVELOPMENT_TEAM =` (empty) then `#include? "Signing.local.xcconfig"`. `.gitignore` has `*.local.xcconfig` and `secrets/`. `git check-ignore` confirms Config/Signing.local.xcconfig is ignored. `git ls-files` shows no local xcconfig and nothing under secrets/. |
| No Team ID committed | pass | `git grep DEVELOPMENT_TEAM` over xcconfig/pbxproj/plist: only the empty value and comments. `git log -p --all -S "DEVELOPMENT_TEAM ="`: no 10-character value ever added (only the `XXXXXXXXXX` placeholder comment). secrets/ not read. |
| GameServices -> WorldAssets dependency | pass | Local package only, no third-party code, no new data collected. |

## Release blockers (not T-020b defects; producer to track)

1. **[must before any TestFlight build with external testers, and before submission] In-app credits are not built or tasked.** Rule 5 requires the credits on the splash (at least 5 s or until dismissed) and in Settings > About > Data licences. GDD.md:137 covers only the camera note. No task in docs/TASKS.md builds the splash credits or the Data licences screen. Now that route data ships in the bundle, ODbL attribution has to be visible in the app. Proposed task (platform-ui-engineer, paths App/** and Packages/GameUI/**): show every route's `Provenance.attributions` (de-duplicated) plus the static rule 5 lines (OGL sign credit once sign images ship, TfL lines only if a TfL layer is bundled, and the camera note). Add a UI test that finds the exact `Provenance.osmAttribution` text on the About screen. A screenshot goes to docs/reports/screens/.
2. **[must before release, already tasked] The bundled r1s1.route.json still carries the old string** `"© OpenStreetMap contributors, ODbL"` (from LevelInput.swift:158). T-020d/T-032 must rebuild r1s1 so its `attributions` equal `Provenance.osmAttribution`. Add a gate test that loads every bundled `routes/*.route.json` and checks that its attributions contain `Provenance.osmAttribution`.

## Shoulds

- Everything in data/routes/ ships (folder reference). Only generated `*.route.json` and approved `*.tfl.<layer>.json` should ever go there. Keep any debug dump, raw extract or URL containing `app_key` out of that folder. The pipeline already writes caches to build/map-cache/. Keep it that way.
- The signing comment's `printf` reads secrets/apple-team-id.txt without echoing it. That is acceptable. A Team ID is not a secret, but the repo is public, so keep it out of committed files per D-P12.

RISKS FOR USER: shipping any build to outside testers before the credits screen exists would break the ODbL attribution terms. This is low effort to fix but must not be skipped.
