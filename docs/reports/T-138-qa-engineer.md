# T-138 black capsule at the left edge (qa-engineer)

Verdict: NOT an app bug. It is the iPhone 17 simulator's Dynamic Island, composited into some `simctl io screenshot` captures. No code change needed.

Evidence
- Landscape iPhone 17 puts the Dynamic Island on the left edge, centred vertically: a 126x37 pt pill = about 110x370 px at 3x. The black shape in T-136-high-b / T-135-after-mid is that size and place (x 42-152, y 415-790 of 2622x1206), identical in both branches and with the HUD hidden (T-135).
- Reproduced on main (detached worktree, iPhone 17, `-uiFreshSave YES`, with and without `-autopilot YES`): capsule present in about 40% of captures taken 1.5 s apart, absent in the rest, with the same scene, HUD and drag hint (T-138-capsule-on.png vs T-138-capsule-off.png, T-138-run22.png vs T-138-run14.png).
- Same flicker outside the app: Settings in portrait, black pill at the island position (603,100) in 1 of 14 captures (T-138-settings-island.png).
- No view draws it: GameUI and GameWorld have no vertical or opaque capsule. The steer hint (`SteerHint`, ControlsView.swift:84) is a horizontal 35% black pill, and the translucent zone in T-136-low-b is that hint, not a steer zone.
- Not tied to the drag hint, autopilot, quality or HUD visibility.

Action: take screenshots again if a capture shows it; ignore it in reviews. Optionally crop or retake. Layout note: HUD content near the left edge in landscape (Pause button at x about 220 px) sits clear of the island, which is what the safe area already does.
