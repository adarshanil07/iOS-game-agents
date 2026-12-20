# T-055 part 1: full audit before internal TestFlight
owner: security-compliance · 2026-12-20 · audited: `cf8055b` (task/T-031-integration), read only. `69dd559` (five replaced screenshots) landed during the audit and is not reviewed.
I flag legal risk; I am not a lawyer.

**Verdict: APPROVE for internal TestFlight, on condition that the final pass on the release commit and built app is clean.** No blockers found in this commit. Not approved for external TestFlight or the App Store.
**Push of main: no blocker found** for the commits present on 2026-12-20 (see section 5).

## A. Must fix before internal TestFlight
No code findings. Still to do: part 2, the final pass on the exact commit and `.app`. T-056, T-057 and T-058 are not merged here, and T-058a changes route data and `world.json`, so this approval does not carry over to the merged commit.

## B. Must fix before external TestFlight or the App Store
| # | Finding | What to change | Owner |
|---|---|---|---|
| B1 | **Two save owners on iPad.** The last T-056 build has `UIApplicationSupportsMultipleScenes = true`. `LondonDriveApp` uses a `WindowGroup`, and each `RootView.load()` (RootView.swift:42-43) makes its own `FileSaveStore` and `SaveOwner`. Two windows would share one file and temp file, so the last write wins and Coins can be lost or restored. Found by reading the code; not reproduced. iPhone is not affected. | Set `UIApplicationSupportsMultipleScenes` to NO, or build one shared `SaveOwner` in the App target. Worth doing now if cheap; until then testers use one window. | technical-architect (settings) or platform-ui-engineer |
| B2 | Working title "Slip Away" is the display name (App.xcconfig) and the menu title (Screens.swift:233), with "Internal build" below it (:234). Rule 20 allows it internally only (R-15, R-16). | Cleared public name, and remove "Internal build". | user, then platform-ui-engineer |
| B3 | ODbL 4.6 offer line with a contact is missing from Data licences; the short OSM line is still in `r1s1.route.json`, so OSM is credited twice (D-P15). | Add the line with the address the user chooses; regenerate provenance. | user, platform-ui-engineer, gameplay-engineer |
| B4 | No privacy policy link in the app (Apple 5.1.1(i)). | Publish a policy and link it in Settings > About. | user, platform-ui-engineer |
| B5 | `data/tuning` ships whole, including `_doc`, `_rule` and `_derivation` notes, internal report paths, and data for unreleased features. No secrets or real shop names in it, but any tester can read it. | Strip `_*` keys and unused files from the bundle copy. | technical-architect |
| B6 | Name-audit exception for entry 10 exists only because of one app type name. | Rename the controller class at RootView.swift:59 and its uses, then delete the exception. | platform-ui-engineer, release-manager |
| B7 | All shop spin-offs are still unnamed, `securityCheck: pending`, `userApproved: false`. Correct today: the app draws blank fascias. | Per-shop checklist (rule 11a) and user approval before any name or logo ships. | game-designer, art-audio, user |
| B8 | In-range hand edits to a save are accepted and re-signed. This is the agreed restore rule and is harmless with no shop or leaderboard. | Before purchases ship, recheck Coins against StoreKit. Leaderboards never read the save. | platform-ui-engineer |
| B9 | Not done here because this build does not need it: current App Review Guidelines, age-rating questionnaire, privacy labels, age-law refresh (SECURITY section 4), DPIA, name searches. | Full release audit. | security-compliance |

## C. Should
1. `FileSaveStore.read` treats any read error as a corrupt file. After a temporary read failure the game starts fresh and the next save replaces the good file; one backup remains, and the following save replaces that too. Separate "cannot read" from "cannot decode", and block writes on the first.
2. Nothing waits for the save when the app goes to the background: `SaveOwner.flush()` is never called by the app. Call it inside a background task from `appBecameInactive()` in RootView.swift.
3. `SectionBest.ghostFile` is loaded unchecked. Before ghosts ship, accept only a plain `<id>.ghost` file name, with no path parts.
4. `scripts/testflight.sh`: add `uiFreshSave|uiScenario|DebugLaunch` to the DEBUG string check. Do not add `BuildLabel` or `PreviewRunSession`; both types legitimately exist in Release. Also fail if entry 10 or 11 appears inside readable text in the binary.
5. Wrap `PreviewRunSession.fromLaunchArguments` in `#if DEBUG`. It is compiled into Release, but its only app caller is DEBUG-only.
6. `secrets/` text files are mostly mode 644. Run `chmod 600 secrets/*` and `chmod 700 secrets`.
7. CREDITS.md: correct the icon row. It says "all rights reserved" while other own work is CC0; decide whether that is intended, since the repo is public. Add the OGL v3.0 link to the sign rows.

## Checklist
### 1. Saves: pass for internal (B1, B8, C1-C3)
| Item | Result |
|---|---|
| HMAC-SHA256 over the exact payload bytes, CryptoKit's own verify call | pass |
| Keychain: 32 random bytes, this device only, after first unlock, not synced; a failed read never creates a key or writes | pass |
| Repair: per field, neutral notice; a newer-format file is never overwritten; unreadable files never replace the backup | pass |
| SaveLimits all from tuning; a section with no known minimum time fails closed | pass |
| Single owner (`SaveOwner`), ordered writes | pass on iPhone; fail with two iPad windows (B1) |
| `Economy.apply` once per run: only caller is `RunViewModel.runEnded`, guarded by `endApplied` | pass |
| Implausible finish pays and saves nothing, checked in both the result and `Economy.apply`; the player sees "not counted" | pass |
| Purchases, leaderboards, App Attest | n/a (leaderboards disabled, no StoreKit) |

### 2. Privacy: pass
- The empty `NSPrivacyAccessedAPITypes` matches the code. `UserDefaults` is used only inside `#if DEBUG`. No file timestamp, boot time, disk space or keyboard API found in source, nor in the undefined symbols of T-056's earlier Release build `636aa27`. Apple's symbol list would not load in my tools, so I checked against the list as I know it.
- No networking, analytics, ads, tracking or location code. No third-party packages; only Apple libraries are linked. No usage-description keys, and none needed.
- `ITSAppUsesNonExemptEncryption = NO` is reasonable: the only cryptography is Apple's CryptoKit HMAC, used to authenticate a local file, not to encrypt. Apple says NO is right when an app uses no encryption or only exempt forms, and that encryption built into the OS is typically exempt. Apple does not name HMAC, so this is my reading. Re-check if any encryption or networking is added. Source: https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations

### 3. DEBUG-only code: pass on source; confirm on the release build
- `-autopilot`, `-uiFreshSave`, `-uiScenario`, world preview, debug stats and the visible `BuildLabel` are all inside `#if DEBUG`. `DEBUG` is set only for the Debug configuration, and the scheme archives Release.
- The existing T-056 build is from older code than this commit (its build label was not yet DEBUG-only), so it is not evidence for this commit and must not be uploaded.

### 4. Names and marks: pass for internal
- **Audit tool** on `data`, `App`, `Config` and WorldAssets sources: 60 files, 3 hits, all entry 11 in PNG files.
- **T-051's "609 false positives":** I did not reproduce the number, which included caches. On the 365 tracked files the conclusion holds. Text hits are entry 10 only, in 8 files, all the ordinary word or the app type name; none is player-visible text. Entries 6, 11, 13 and 20 (two or three letters) match only inside PNG bytes. I looked at all the screenshots and textures at `cf8055b` in contact sheets and saw no real shop name or logo.
- **Entry 10 in the built binary: accepted for internal.** 3 hits, none in a readable run of 8 or more characters; source confirms the type name. Remove before external (B6).
- **Entry 11 in PNGs, `Assets.car` and the binary: accepted.** 15 binary hits, none in a readable run of 8 or more characters, and no tracked text contains it. The binary check alone is weak, because Swift can store short strings outside readable text, so the source-text scan must be repeated for each release. Both binary counts are from `636aa27`.
- Route data holds road names, OSM ids, shop categories and spin-off ids only. Fascias are blank. No real car, police or TfL marks found in app text or tuning. OSM and OGL credits and the camera note are in the app.

### 5. Secrets and the public repo: pass, with one known exposure
- Compared by script, values not printed: Team ID, key ID and issuer ID appear in no tracked file, commit message, file path, or any of the 934 objects on local branches not yet on origin. They are not in the history already public either.
- No `.p8`, `.p12`, profile, `.env` or local xcconfig file was ever committed on local or origin branches. The two token-pattern hits are a made-up `app_key` in a test and a report.
- The `.p8` is git-ignored with mode 600; I did not open it.
- Emails: only commit authorship and the Claude co-author line. The author's personal gmail address is on every commit and already public; a GitHub no-reply address would hide it in future commits.
- Unpushed commits add no real shop names in text beyond the ordinary word for entry 10.
- **Already public (R-19, user decision):** older pushed versions of the T-005 and T-007 reports contain about 40 of the 51 banned-list names, with the shop mapping. Pushing main does not make this worse, but it is not undone either. Options: make the repo private, or rewrite history; copies may already exist. **Ask a lawyer** if the spin-off shops stay central to the game.
- My own tool output in this session showed the Team ID (from a signing check) and the key ID (from a file name). Neither was written to a file by me.

### 6. Assets and licences: pass
- Every shipped model, texture and the icon has a CREDITS.md row allowing commercial use: own generated work, OGL sign designs, CC0 Aileron lettering, ODbL map data.
- Sounds are generated in code and haptics are our own; no audio or font files ship.
- The icon is an original drawing with no text, logo or plate, opaque 1024 px.

## RISKS FOR USER
- Keep this build to your own team: no public link and no external group while it is called "Slip Away".
- The real shop list in the public history is your decision (section 5).

## Final pass (part 2) will check
Exact commit and diff from `cf8055b`; name audit on tracked text and on the `.app`; DEBUG strings; Info.plist, privacy manifest and entitlements; new assets, route data and screenshots; secrets scan of everything unpushed.

---

# Part 2: final pass on the release commit
2026-12-20 · audited: `7450c91c96e72f0d18c0493913940a99ad5d771b` (diff from `cf8055b`) and a Release simulator build made from it (Xcode 27.3, unsigned).

**Verdict: APPROVE `7450c91` for internal TestFlight.** It also covers later commits that add only files under `docs/` or the README change `1f7275e`. Any change to code, data, Config, assets or scripts needs a new look. No musts. Not approved for external TestFlight or the App Store.
**Push: safe as to content.** It will be rejected as it stands: GitHub `main` has `1f7275e` (a one-line README edit made on the website), which is not in this branch. Fetch and merge it first; never force. I checked that commit and it merges without conflict.

## 1. Changes since `cf8055b`
| Item | Result |
|---|---|
| Finish bonus 200 to 400, medal times, time caps | pass: tuning only. `saveLimits` is unchanged (r1s1 minimum 38 s) and an implausible finish still pays nothing |
| Paid twice through the finish banner | pass: the result is applied once in `RunViewModel.runEnded`, before the banner shows, guarded by `endApplied`; two tests send the end event twice and nothing is paid again. The banner, tapping it away and its timer only change a display flag. Leaving the app during the banner does not lose the applied result, apart from the flush gap in C2 |
| Saves, keychain, limits code | unchanged |
| Logging | pass: no new log calls; the existing ones log error type names only |
| Privacy, networking, third-party code | pass: nothing added. The audio change only moves session start off the main thread |
| Assets, CREDITS, Config, Xcode project | unchanged |
| Route data | pass: only roads and junctions changed; the only new text is generated joint ids |
| New and replaced screenshots (28) | pass: looked at all; no real names, logos or personal data |

The conditions from part 1 for internal testers are met by this pass.

## 2. The built Release app: pass
- **Debug:** the `DebugLaunch` type, autopilot, world preview and the scripted preview events are absent from the symbols. Short flag texts cannot be ruled out by a text search (Swift stores them inside the code), so this rests on the missing symbols plus the `#if DEBUG` guards in source. `PreviewRunSession.fromLaunchArguments` is compiled in, with no Release caller (C5). The menu still says "Internal build" (B2).
- **Info.plist:** encryption key false, landscape only, no usage texts and none needed, version 0.1.0. `UIApplicationSupportsMultipleScenes` is still true (B1).
- **Privacy manifest:** present, no tracking, nothing collected. No required-reason symbol found by my search. `getenv` is imported, but by none of our object files.
- **Entitlements:** not checkable on an unsigned simulator build. The archive step checks them on the signed app and stops if they are not the defaults.
- **Files:** 53. One processed route file, tuning, our own models and textures. No raw map extract, key, Team ID, issuer ID or local path. OSM attribution and the credits text are present. Tuning still carries internal notes (B5).
- **Name audit:** 53 files, 51 names, 6 hits: entry 10 in the binary, entry 11 in the binary, `Assets.car` and three PNG files. All are accepted ones.
- **Correction to part 1:** I wrote that entry 10 is not in readable text in the binary. In this build it is, 16 times, all of them symbol and type names for our own app class. No player sees it. Still accepted for internal; B6 removes it.
- `testflight.sh verify-app` on this build passed every check except entitlements, as expected without signing.

## 3. Secrets: pass
- 702 commits and files not yet pushed, plus all tracked files, compared by script with the Team ID, key ID, issuer ID, common key and token patterns and the 51 names. No match except the made-up `app_key` in a test and entry 10 (the app class name and the ordinary word).
- E-mail: only commit authorship and the Claude co-author line.
- R-19 is unchanged: older public commits still contain real shop names. This push neither worsens nor fixes that.
- `secrets/` is now private to the user (folder 700, files 600), so C6 is done. I did not open the `.p8`.

## 4. `scripts/testflight.sh` (read; `archive` and `upload` not run)
| Item | Result |
|---|---|
| Clean commit | pass: `archive` refuses a dirty tree, builds HEAD, and checks again that HEAD and the tree did not change |
| Named commit | pass: `upload` needs the full 40-character hash, equal to HEAD and to the archived commit. `archive` takes no hash; it uses HEAD |
| **Never contacts Apple in check and archive** | **not true as stated.** Both modes send read-only GET requests to App Store Connect (app record, builds, beta groups), signed with the API key. Nothing is created, changed or uploaded, and `archive` stops if it cannot read the builds. This is documented in `docs/release/testflight.md`. If the rule is "no contact at all", the producer must decide and release-manager must change it |
| API key for App Store signing (D-P17) | pass: `-allowProvisioningUpdates` is never passed to `xcodebuild`, nor are the key, key id or issuer |
| Secrets in output | pass: masked; the token goes through stdin. The key id and issuer id are on the `altool` command line during upload, visible only to programs on this Mac. The Team ID is in the git-ignored `build/` files |

The export still needs a distribution certificate and profile, which is the user's decision (D-P17). My approval does not settle that.

## 5. Before external testers
| # | Status |
|---|---|
| B1 | Open, confirmed in the built Info.plist (T-066). Until then, iPad testers use one window |
| B2 | Open: public name not cleared, "Internal build" still shown |
| B3 | Open: no ODbL offer line or contact; OSM still credited twice |
| B4 | Open: no privacy policy link |
| B5 | Open: notes and unused tuning files still ship (T-066) |
| B6 | Open: class not renamed, exception still in the script (T-065) |
| B7 | Open: no shop names approved; fascias stay blank |
| B8 | Open: applies when purchases ship; no shop or leaderboard in this build |
| B9 | Open: full release audit, including guidelines, age rating, privacy labels, age laws, DPIA and name searches |

Part 1 "should" list: C6 done. C4 mostly done (debug names added; no readable-text check for entries 10 and 11). C1, C2, C3 and C5 open (T-065). C7 open, CREDITS.md unchanged.

---

# Part 3: delta on the final release commit
2026-12-20 · audited: `ca566c30c97206e88e4927df1ac4d51b508a80fb` (diff from `7450c91`; code identical to `03ff52a`) and Release simulator builds made from it (Xcode 27.3, unsigned).

**Verdict: APPROVE `ca566c3` for internal TestFlight.** It also covers later commits that only touch `docs/`. Any change to code, data, Config, assets or scripts needs a new look. Not approved for external TestFlight or the App Store.
**Push: safe as to content.** Local `main` at this commit contains everything on GitHub `main` (`1f7275e`), so no force is needed.

| Item | Result |
|---|---|
| Code since `7450c91` | pass: only road and ground geometry, debug camera positions, and tests. Saves, coins, privacy, data, assets, CREDITS, Config, scripts and the Xcode project are unchanged |
| Screenshots (28 new) | pass: looked at all; no real names, logos or personal data; no location or path in the files |
| Name audit on the app | pass: 53 files, 51 names, the same 6 accepted hits (entries 10 and 11) |
| Debug code | pass: no debug strings; no `DebugLaunch`, autopilot or world preview symbols |
| `testflight.sh verify-app` | passes except entitlements, which an unsigned build cannot show. Give it an absolute path: a relative one makes the name audit fail falsely |
| Secrets | pass: 235 unpushed commits, 559 new file versions and 458 tracked files. No Team ID, key ID, issuer ID, key or token; only the made-up `app_key`. Name hits are entry 10 only (the ordinary word or the app class name) |
| R-19 | unchanged: real shop names are already in the public history; this push neither worsens nor fixes that |

**Correction to part 2:** it says the app holds no local path. An ordinary Release `build` does: test-coverage data and debug symbols put this Mac's user name and folder paths in the binary, and a plain `strings` search misses them. Xcode's settings for `archive` turn the coverage mapping off and strip symbols. A build with those settings had no such path and passed the same checks. I did not make an archive, so confirm on the real one: `grep -ac /Users/ <archived app>/LondonDrive` should print 0. Never upload a plain `build` product.

## QA findings
- **T-080, memory grows about 15 MB per run: does not block internal testers.** No data leaves the app and nothing is paid wrongly. The worst case is that iOS closes the app after many runs and the current run is lost. Tell testers to restart the app after long sessions. Measured in Debug on a simulator only. Fix before external.
- **T-066, portrait on iPad: no security reason to block.** B1 still applies: iPad testers use one window.
- **T-066 may stop the upload itself.** The built Info.plist lists landscape only for iPad and has no `UIRequiresFullScreen`. Apple's upload check has rejected such apps (error ITMS-90474), not just warned. The sources I found are old, so I cannot say whether it still applies with the iOS 27 SDK. If it is rejected, technical-architect sets `UIRequiresFullScreen` to YES or allows all four iPad orientations. Either is a Config change and needs a new commit, gate and delta check. Source: https://developer.apple.com/forums/thread/19215

Open items B1 to B9 and the open "should" items are unchanged. App Store signing (D-P17) is still the user's decision.

# Part 4: iPad settings (T-081)
2026-12-20 · audited: `61a46c4aab7279ab8c9c462cae97c775cb6aefe6` (code identical to `a41eded`) and an unsigned Release simulator build made from it.

**Verdict: APPROVE `61a46c4` for internal TestFlight only.** It also covers later commits that only touch `docs/`. **Push: safe**, fast-forward from GitHub `main` (`7d5c642`).

- **Delta since `ca566c3`:** outside `docs/`, only `Config/App-Info.plist` (new) and `Config/App.xcconfig` changed.
- **B1 closed, from the setting:** the built Info.plist has `UIApplicationSupportsMultipleScenes` false, and no code asks for a second window. Nobody tried to open one by hand. The one-window advice to iPad testers can go.
- **Built Info.plist: pass.** iPhone and iPad icons, encryption key false, iPhone landscape only, iPad all four orientations, no `UIRequiresFullScreen`, launch screen present. The partial plist adds only the scene manifest: no comment, path or personal data.
- **`verify-app`:** all pass except entitlements, which an unsigned build cannot show. Name audit: 53 files, 51 names, the same 6 accepted hits (entries 10 and 11). A looser search of mine also found 3-letter entry 20 twice in the binary, each in a 4-character run: most likely noise, and the code has not changed since part 3.
- **Secrets, `origin/main..HEAD` (5 commits):** no key, token, Team ID, key ID, issuer ID or local path. The 4 new screenshots show only the game.
- **Still to confirm:** on the real archive, `grep -ac /Users/ <archived app>/LondonDrive` prints 0 (this plain build prints 1, as Part 3 explains). Only the upload shows whether Apple accepts the iPad settings (ITMS-90474). B2 to B9 are unchanged.
