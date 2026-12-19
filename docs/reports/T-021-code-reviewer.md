# T-021 code review
Owner: code-reviewer (saved by producer; reviewer has no Write tool) · Verdict: approve, 0 must, 4 should

Checked: r1s1 stretches contiguous 0→5273 m; lane counts follow merges/exits; limit changes match; cam2 abeam 5073 + 200 = finish; medals 155.1/181.8/219.7, cap 307.6 (rounded to 5 s) from the modes.json formula; limitTime 241.8 s; Clean Licence silver ≤302 s, gold ≤266 s; hud.json statusColoursByColourBlindMode keys = colourBlindModes; tritanopia pair teal #00858C / vermilion #FF5A36; cam1/cam2 enforcesPlayerRoute:false fits D-P08; no brand names.

## Should (moved to T-033)
1. cam1/cam2 notes "Design decision pending" stale after D-P08; reword to "AI-only flash cameras; player enforcement comes from the T-033 van". Update report D1 heading/status too.
2. r1s1_shop01 distanceToRouteM 205 but "keep" (rule says ≤200 m): state the landmark exception or set backgroundOnly.
3. exits[2].lanes is a string; use `lanes: 1` + `lanesNote`.
4. hud.json palette.good/palette.warning duplicate the new block; say which is canonical.

## Follow-ups
- HUDFormatting.swift:120-124 hard-codes the old tritanopia pair; read the data pair and test keys = colourBlindModes (platform-ui-engineer, T-031).
- data/levels/routes.json:39 so_i_r1_02 "pizza takeaway" → Turkish-style takeaway; T-007 catalogue too (game-designer, T-033).
- Section name shortens "Charlie Brown's Roundabout" (T-033).
- Bronze 220 s beats limitTime 242 s; gold ≈76 mph average on a 50 mph road: check in balancing (playtester-balancer after slice).
