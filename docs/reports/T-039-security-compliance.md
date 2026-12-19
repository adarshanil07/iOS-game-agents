# T-039 In-app credits: security and licence review
owner: security-compliance · 2026-12-19
Diff: build/review/T-039.diff · Screens: docs/reports/screens/T-039-splash.png, T-039-about.png (worktree agent-adec385cc927691df)

**Verdict: approve. Musts: 0.** This closes T-020b release blocker 1 (in-app credits). T-020b blocker 2 (old OSM string in r1s1.route.json) stays open under T-020d/T-032.

## Checks

| Item | Result | Evidence |
|---|---|---|
| OSM line exact | pass | Credits.swift uses `Provenance.osmAttribution` (CoreContracts RouteData.swift:78). It matches SECURITY.md rule 5 and CREDITS.md:31 character for character, and it is shown first on both screens. The UI test asserts the exact string on the splash and on Data licences. |
| Crown copyright / OGL v3.0 line | pass | `CreditsContent.ogl` matches rule 5 and the CREDITS rows for sign_*.usdz word for word. This credit is needed because sign assets are bundled. |
| Font credit | pass | CREDITS.md:30 lists Aileron Regular by Sora Sagano (Dot Colon), CC0 1.0, rasterised into the sign faces through Pillow's default font. The name and licence in the credit are correct. CC0 needs no attribution, so this credit is voluntary and fine. "Text uses the system font" is accurate: SF is used through the system and no font file ships. |
| TfL lines | n/a | data/routes has only r1s1.route.json, and no TfL layer is bundled. When the first `*.tfl.*.json` ships, the four TfL lines from rule 5 must be added in the same change. |
| CC BY credits | n/a | CREDITS.md has no CC BY rows today. Future CC BY credits must come through route `attributions` or be added to `CreditsContent`. |
| Camera note | pass | Exact rule 5 wording. It is shown in Settings > About and in Data licences > Cameras. |
| Splash duration | pass | The splash closes after `Task.sleep(5 s)` or when Continue is tapped. That meets "at least 5 s or until dismissed". It shows on every launch, before gameplay. |
| Settings > About > Data licences | pass | Screenshot matches the code. Static lines always show, even if a route file fails to load. |
| Data collected / network / third-party code | pass | None added. It only reads bundled files. |

## Old short OSM line ("© OpenStreetMap contributors, ODbL")

This is **acceptable for now** (simulator and internal builds, and TestFlight). The full rule 5 line is always shown first, so attribution is complete. The extra line is redundant but not wrong or misleading. It **must be gone before App Store submission**: T-020d/T-032 rebuild r1s1, plus the gate test from T-020b blocker 2 that checks every bundled route's attributions contain `Provenance.osmAttribution`. After that, the de-dup in `CreditsContent.init` removes the duplicate automatically.

## Where else the credits must appear (producer to track; not T-039 defects)

1. **[must before submission] ODbL 4.6 offer (R-12).** Anyone who receives a Produced Work made from our Derivative Database must be offered the database (or extract, pipeline and patches). Add one line under Data licences, for example "The processed map data is available on request: <contact>". The contact (support email or URL) needs the user's decision. Nothing is published without the user's go-ahead.
2. **[should] App Store listing.** growth-liveops should add the OSM line (and the OGL line) to the description or the support/credits page in docs/store/. The OSM attribution guidelines accept an in-app splash plus credits screen. A store-page credit is good practice, not required.
3. **[should] Release audit.** The checklist item "credits match CREDITS.md" should re-diff `CreditsContent` against CREDITS.md attribution texts each release, so a new CC BY, OGL or TfL asset cannot ship without its line.

## Shoulds on this change

- The splash ignores `loadFailed`. That is acceptable, because the static lines cover every licence that ships today. But if one route file fails to decode, every route's attributions are dropped. Once routes carry extra CC BY credits, show the "could not be loaded" note on the splash too, or decode per file and skip only the bad one.
- UITests/CreditsUITests.swift is outside T-039's listed paths (UITests/ belongs to qa-engineer). The file header says so. Code-reviewer and the producer decide whether qa adopts it. This is not a security issue.

RISKS FOR USER: none blocking. Before App Store submission you must choose a contact for ODbL data requests (an email or a support page). This is the one remaining legal item for map credits. It is a licence-compliance point, not legal advice. If you plan to sell or license the map data separately, ask a lawyer.
