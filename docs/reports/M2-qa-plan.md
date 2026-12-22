# M2 QA pass plan (qa-engineer, 2026-12-22)

Target: iPhone 17 simulator, DEBUG build, about 45 min. Start only after the running gate finishes (no builds while it runs). Record results in qa-coverage.md; bugs in bugs.md. Screenshots go to docs/reports/screens/ (UI hidden where noted). Spec: GDD 12.1-12.7, D-46..D-50, D-P21 (4.5 s merge hold), D-P24 (seed 777 scrape known issue), D-P26 (UI tests silent).
Lesson [qa-engineer]: compare the GDD list row by row with what is on screen; do not rate a missing effect as minor.

## 0. Setup (3 min)
- [ ] Confirm gate result and commit; build once, install, `xcrun simctl boot "iPhone 17"`. Fresh save for part 1, keep it for part 8.
- [ ] Launch args to know: `-uiFreshSave YES`, `-holdSplash YES`, `-autopilot YES`, `-uiScenario <name>`, `-uiHoldMessage YES`, `-worldPreview <preset>` (T-115 only if done; else skip).

## 1. End-to-end run flow (8 min)
- [ ] Splash and credits: Continue is hittable, no abort (T-131 audio start; check log for no SIGABRT / audio RPC timeout).
- [ ] Menu: all buttons respond; Settings and back.
- [ ] Start Time Trial on r1s1: countdown, car on road, no pop-in at start (T-116 road runs on behind line), traffic present.
- [ ] Drive to finish (or `-autopilot`): finish banner, results screen shows time, medal vs D-46 (gold 165 / silver 185 / bronze 215 / cap 320), points, Coins and XP.
- [ ] Results: Retry and Menu work; no soft-lock.
- [ ] Kill and relaunch (no `-uiFreshSave`): coins, XP, best time and settings kept.
- [ ] Run time about 2:45-3:35 for a clean drive (GDD 1).

## 2. Driving feel (8 min, GDD 12.1-12.3)
- [ ] Finger down to wheel moving at once; full lock about 0.14 s; release to centre about 0.11 s; no movement in dead zone.
- [ ] Throttle and brake: gears shift audibly in the HUD; handbrake button holds; boost button taps when full.
- [ ] Casual assists: hard corner and kerb do not spin the car; Off assists: car can slide (switch in settings).
- [ ] Kerb and verge: grip changes, car never pinned (T-118 rt15 left verge near (-3428.9,-1172.06)); barrier stops the car at 70 mph, no tunnelling.
- [ ] Camera: spring follow, look blends into slides, FOV widens with speed, shake and lines above 70 mph, Reduce Motion removes them (toggle iOS setting once).
- [ ] Wheels spin and front wheels steer, brake lights on braking, body pitch/roll (T-124).

## 3. Traffic at junctions and merges (7 min)
- [ ] Charlie Brown's roundabout: traffic goes through the ring, no overlaps, no stalls, no cars sitting on island or in walls.
- [ ] Platoons with gaps; a threadable line exists; indicators before lane changes; no lane change into the player at close range.
- [ ] Lane drops (about 1.0-1.3 km and 3.8 km): drive in the ending lane, traffic lets you in within 4.5 s, no contact.
- [ ] Contact: scrape vs crash classification; a glancing barrier touch is a scrape.
- [ ] Known issue not to re-file: seed 777 outer-lane scrape (D-P24).

## 4. HUD (6 min, T-103b / T-130)
- [ ] Gear digit changes with speed; rev bar fills, redline zone visible at the limiter.
- [ ] Drift pill appears under the chain counter while sliding >10 deg rear slip, shows points and seconds.
- [ ] Drift banked: hold slide over 0.8 s, straighten cleanly; pill flies into score, score rises by the pill value.
- [ ] Drift lost: slide then touch a barrier or spin; pill greys out and fades, score unchanged.
- [ ] Drift under 0.8 s banks 0. Drift end and "Finished" in one frame: both announced (T-130).
- [ ] Pause during a drift, resume: no stale flash (T-130).
- [ ] Chain pot under chain counter, boost meter, slipstream icon, lane-ends hint present (GDD 12.5).
- [ ] VoiceOver labels exist on gear, rev bar, pill (Accessibility Inspector).

## 5. Settings (6 min, T-104 / T-126)
- [ ] Graphics quality Low / Medium / High: change in settings, start run, effect visible (shadows, haze, draw detail); persists after relaunch. Mid-run change via pause settings applies.
- [ ] Steering: drag vs buttons; button steer shows left/right buttons, steers, centres on release.
- [ ] Sensitivity: lowest and highest option change steering response; value persists.
- [ ] Assists casual / standard / pro persist and change behaviour.
- [ ] Tilt is not offered until T-128 lands; confirm picker has no dead option.
- [ ] Tampered save (edit saved JSON with bad steeringPreset, sensitivity NaN) loads without crash.

## 6. Pause and backgrounding (4 min)
- [ ] Pause 10 times fast, resume: car state continues, countdown rules respected, no lost taps (T-114).
- [ ] Home button during run (`xcrun simctl launch` another app or Home): returns paused, no time passes, audio resumes after.
- [ ] Background on results and on menu; lock and unlock.
- [ ] Rotate / iPad: run the smoke UI tests on an iPad simulator later (not in this 45 min).

## 7. Screenshots owed (4 min)
- [ ] T-121-lit-prop.png: street prop (lamp column or bin) in sunlight, shows sky light on it, UI hidden.
- [ ] T-103b-hud-drift.png: HUD with gear, rev bar and live drift pill.
- [ ] T-103b-hud-drift-banked.png (optional): the banked fly-in frame.
- [ ] T-126-settings.png: settings with quality, steering, sensitivity, assists rows.
- [ ] T-126-button-steering.png: in-run with button steering visible.
- [ ] T-126-quality-low.png and T-126-quality-high.png: same spot, differences visible.
- [ ] M2-overview-start.png, M2-overview-charlies.png (roundabout with traffic), M2-overview-flyover.png, M2-overview-night-or-dusk if any, M2-overview-results.png, M2-overview-menu.png.
- [ ] Read each PNG before filing; describe in qa-coverage.md.

## 8. Wrap-up (3 min)
- [ ] Relaunch check once more; read log for warnings/errors: `xcrun simctl spawn booted log show --last 10m --predicate 'process == "LondonDrive"' --style compact | tail -40`.
- [ ] Update qa-coverage.md, bugs.md (BUG ids with seeds). Verdict for the `m2` tag: no open high/critical bugs.
- [ ] Separately, after the sim pass: `scripts/gate.sh` once; iPad smoke run; performAccessibilityAudit on menu, settings, HUD.

## Device-only checks (for the user, real iPhone)
- [ ] T-131 audio loops: engine loop pitches with revs and does not click at loop points; tyre/slide loop starts and stops with drift; wind/speed loop rises with speed; no silence after a call, Siri or backgrounding; app launches normally with audio server slow (D-P26 risk: the RPC timeout cannot be caught, so cold-boot the phone once and launch).
- [ ] Silent switch and headphones plug/unplug; Bluetooth connect mid-run.
- [ ] Haptics: kerb rumble, slip pulses, near-miss tiers, drift banked and lost (medium 0.12 s), haptics toggle off silences all.
- [ ] Frame rate 60 (120 on ProMotion) at Charlie Brown's with traffic; heat and battery after 15 minutes; thermal throttling lowers quality as designed.
- [ ] Touch feel: thumb reach of GAS/BRAKE/HANDBRAKE/BOOST, button steering size, drag steer on a real screen.
- [ ] Tilt steering (after T-128) with gyro; Reduce Motion on; large text.
- [ ] Interruptions: incoming call mid-run, notification banner, low-power mode.
- [ ] TestFlight install from the m2 archive (user uploads, D-P25).
