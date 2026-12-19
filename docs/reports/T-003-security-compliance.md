# T-003 security review (architecture, starter project, map pipeline) + T-012 light check
owner: security-compliance · date: 2026-12-19 · diff: build/review/T-003.diff · I flag legal risk; I am not a lawyer.

## Verdicts

| # | Item | Verdict |
|---|---|---|
| 1 | ARCHITECTURE §8 + `tools/MapPipeline` (sanitiser, audit, TfL key) | approve-with-conditions (M1, M2, M3) |
| 2 | §9 saves and tamper resistance | approve-with-conditions (M4) |
| 3 | §10 competitive / 9+ switch | approve |
| 4 | §11 ads behind `AdProvider`, R-01 hard stop | approve |
| 5 | §11 Declared Age Range / PermissionKit / revocation without a server (R-05) | approve-with-conditions (M5) |
| 6 | `App/PrivacyInfo.xcprivacy` | approve (checked in the built `.app`: present, tracking false, no domains, no collected data; no required-reason API used yet) |
| 7 | Secrets | pass: `git log --all -p` scanned; only the test literal `app_key=abc123` in SanitiserTests. `.env*`, `secrets/`, `build/` are git-ignored (`.env.tfl` and `build/map-cache/` confirmed with `git check-ignore`). |
| 8 | T-012 names and event cards | approve-with-conditions (M6) |

## Must fix (owner in brackets)

- **M1 [map-data task / technical-architect] `tools/MapPipeline/Sources/map-pipeline/main.swift:19-24` audit fails open.**
  (a) If the `--banned` file is missing or empty, `banned` is `[]` and the audit exits 0. Exit non-zero when the list cannot be read or has no entries.
  (b) `guard let text = try? String(contentsOfFile:...) else { continue }` silently skips binary files, non-UTF-8 files and directories, so the planned audit of the built `.app` would pass without scanning anything. Recurse into directories, read every file as `Data` and scan `String(decoding: data, as: UTF8.self)` (lossy), and exit non-zero if any path cannot be read. Print the number of files scanned. Add tests for: missing list, empty list, a directory, a non-UTF-8 file.
- **M2 [technical-architect, before the banned list is created] The repo is public.** ARCHITECTURE §8 puts the banned real-name list in `docs/reports/`. A public file mapping real shops to our spin-offs is evidence of intent to evoke those brands (R-07) and publishes the internal list rule 11a says stays internal. Keep the real-name list and the real-to-spin-off mapping in the git-ignored `secrets/` folder (for example `secrets/banned-names.txt`) or make the repo private. Update the §8 sentence to match.
- **M3 [map-data task] Road `destination` tags and real signs.** `destination`, `destination:ref`, `destination:lanes` are kept on highways and can carry brand names (UK signs on the A406 point to big-box stores). Real road-sign brand text is still a real shop name in the app (rule 10 wins over rule 6): replace it with the spin-off name or drop that destination entry. The audit will catch it, so handle it in the builder, not by hand. Also add a sanitiser test that a POI node with `shop`/`amenity` + `name` + `brand`, filtered as `.node`, keeps nothing but allowed node keys, and make the builder classify any element with `shop`, `amenity`, `craft`, `office` or `tourism` as `.building` or `.area`, never `.highway`.
- **M4 [platform-ui-engineer, save task] Restored saves must not look tampered.** The HMAC key is `ThisDeviceOnly`, so every iCloud-backup or device-transfer restore fails the MAC. That is fine only if the fallback keeps all in-range values, re-signs with the new key, and shows no tamper message. Add a test: valid save + different key loads with zero `repairedFields`. If the Keychain read fails (for example before first unlock), treat it as temporary and do not create a new key or overwrite the save.
- **M5 [platform-ui-engineer, age task] Fail closed.** `UnknownAgeAssurance.requestSignificantChangeConsent` returns `.notRequired`. That is fine for the slice, which has no significant change, but the shipping implementation must return a value that keeps the feature off whenever the PermissionKit API is unavailable (iOS 26.0/26.1) or signals are unknown in a regulated region. Never write the age band to the save, logs, Game Center or any file; keep it in memory and re-query at launch and foreground.
- **M6 [game-designer, T-012] `ev_a12_showdown` cardText "Race the A12 from Redbridge to Mile End."** In-App Event cards are App Store metadata. "Race" + a real road reads as real street racing (Apple 1.4.4, rule 21, R-11). Use "Time trial on the A12, Redbridge to Mile End."

## Should

- TfL fetch (when written): never print a raw `Error`. `URLError` descriptions carry the failing URL with `app_key`, so pass every error string through `Redact.url`. Scripts must not use `set -x` or dump the environment (the key may come from `TFL_APP_KEY`). The TfL hub layers (Bus Lanes, Traffic Signals, Yellow boxes) download without a key; use the key only for `api.tfl.gov.uk`.
- `Config/App.xcconfig` `APP_DISPLAY_NAME = Slip Away` is fine for simulator and internal builds. Change it before any external TestFlight (rule 20, R-16).
- `PrivacyInfo.xcprivacy`: the save task adds `NSPrivacyAccessedAPICategoryFileTimestamp` C617.1 if it reads file dates, `UserDefaults` CA92.1 for any `@AppStorage`/`UserDefaults`, and `DiskSpace` E174.1 if it checks free space before writing.
- A 9+ build should not carry the Game Center entitlement if nothing uses it. That is tidier for review, not a blocker.

## Item notes

- **Sanitiser (`TagFilter.swift`)**: allow-list per kind plus a forbidden-prefix backstop (`brand`, `operator`, `name:`, `website`, `contact:`, `phone`, `addr:`, `wikidata`, and so on). Shops and amenities keep only their category, and service-road names are dropped. Tests cover shop, amenity, road and service road. Good.
- **TfL key (`Secrets.swift`)**: `TFL_APP_KEY` env var, then Keychain service `tfl-app-key`. Not logged, not in errors, nothing bundled (MapPipeline is a separate Mac-only package that the app does not link). `Redact.url` covers query items and is tested. I did not read the key or any `.env` file.
- **Ads**: protocol + `NoAdsProvider` default. An approved network goes in `Packages/AdsAdapter`, and removing it means deleting that package and one line. AdMob stays blocked until R-01 is checked at a pinned version, with a DECISIONS entry. ATT is absent from the generated Info.plist (checked).
- **Revocation (R-05)**: Apple says a parent's withdrawal blocks the app from launching on the child's device, and the only other signal is an App Store Server Notification. We have no account, server or off-device data, so there is nothing to delete or stop server-side. Re-querying at launch and foreground and turning features off is a reasonable reading. Add the notification URL the moment a server or account is added (significant change 6). **Ask a lawyer** to confirm this meets the developer duties under SB 2420 before a US launch. Apple's developer forums show the consent-status API is still unclear, so re-check at the release audit.
- **Switch (§10)**: compile-time only. 9+ wires `DisabledLeaderboards` (no GameKit call), and T-012 limits contest-type events to the 13+ build. QA covers both states.
- **T-012 names**: "Clean Getaway", "Vanishing Act" and "North Circular Gold" are common English phrases or a road name, used as Game Center achievement names rather than the app name. They are low risk and cleared. Event titles cleared: North Circular Challenge (13+ only), North Circular Fortnight, Clean Licence Fortnight, Fresh Paint, Heavy Traffic Week, A12 Showdown (13+ only), A12 Fortnight, Bank Holiday Drive, Escape Week, Three Months on the Road. Under rule 24, the UI task must still show the reward threshold and end date ("Ends Tuesday") on every card.

Sources: [Apple, Next steps for apps distributed in Texas](https://developer.apple.com/news/?id=2ezb6jhj), [Apple, New requirements for apps available in Texas](https://developer.apple.com/news/?id=btkirlj8), [Developer Forums, SB 2420 consent status](https://developer.apple.com/forums/thread/809773), [MacRumors, SB 2420 takes effect June 4](https://macrumors.com/2026/06/03/apple-app-store-texas-sb-2420/).

## Fix round 1 re-check (2026-12-19, diff build/review/T-003-r1.diff)

**Verdict: approve.** M1-M6 are fixed.

| # | Check | Result |
|---|---|---|
| M1 | `BannedNames.load` throws on missing, unreadable, non-UTF-8 or empty list. `NameAudit.run` throws on no paths, missing or unreadable paths, enumeration errors and empty folders. It recurses with hidden files included, reads bytes, matches lossy UTF-8 and UTF-16 LE/BE, and prints the files-scanned count. `main.swift` exits 2 on any error. Tests cover a missing list, an empty list, folders and bundles, non-UTF-8 files, UTF-16 files and clean files. | pass |
| M2 | Default list is `secrets/banned-names.txt` (git-ignored, confirmed). Hits print `entry #n`, not the name. ARCHITECTURE §8 makes this binding. Tests use made-up names, apart from one real-chain literal (S1). | pass |
| M3 | `destination`, `destination:ref` and `destination:lanes` are dropped unless the list is given, then rewritten to the spin-off or removed (lane positions kept). `classify` never returns `.highway` for `shop`/`amenity`/`craft`/`office`/`tourism`, and `filter(.highway)` on a POI falls back to `.area`. A POI-node test keeps only node keys. | pass |
| M4 | ARCHITECTURE §9 states as binding rules: restore is not tampering, the different-key test is required, and a Keychain read failure is temporary (no new key, no overwrite). | pass |
| M5 | ARCHITECTURE §11 states as binding rules: fail closed when PermissionKit is unavailable or signals are unknown, and the age band stays in memory and is re-queried at launch and foreground. | pass |
| M6 | `events.json` cardText is now "Time trial on the A12, Redbridge to Mile End." | pass |

### Should (not blocking)
- **S1 [technical-architect / qa-engineer]** `SanitiserTests.swift:85,97,149,153`, the `Audit.swift:30` comment and ARCHITECTURE §8 line 175 use a real chain's initials as the punctuation example. That chain is on one of our routes. Swap it for a made-up name such as "A&Z" so the public repo has no real shop names on our routes (R-19).
- **S2 [qa-engineer]** UTF-16 is decoded only at even byte offsets. A UTF-16 string at an odd offset inside a binary is missed. Either also decode from offset 1, or add it to the documented limits.
- **S3 [technical-architect]** Symlinks inside a scanned folder are skipped silently: they are not regular files and are not followed. iOS `.app` bundles rarely contain them, but either follow them (with loop protection) or count and print them.

### R-19 cleanup done in this pass
Route-specific real-store notes and the per-brand trade-dress examples moved from `docs/SECURITY.md` rule 11, T-005 §3/§7b and T-006 §1 to the git-ignored `secrets/security-shop-notes.md`. Kept in public docs: Cadbury (a colour-mark case, not a shop on our routes) and the vehicle-livery "do not copy" list in SECURITY.md rule 14 / T-005 §3 (operators, couriers and utilities, not shops on our routes). **Git history still contains the old text.** Rewriting history needs the user's approval (force-push is denied), so it was not done here. The other option is to make the repo private (R-19).
