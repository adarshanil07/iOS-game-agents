# T-045 App icon: licence and trade mark check
owner: security-compliance · commit b5a8ce5 · 2026-12-19

**Verdict: approve** for internal TestFlight. No must-fix items.

| Check | Result |
|---|---|
| Original work, own code | Pass. `Assets/icon/make_icon.swift` draws everything from rectangles, polygons and gradients. It loads no image, font or other file, and the only input is the output path. The PNG matches the script by eye; I did not re-run the script. |
| Brand, badge, text, transport mark | Pass. None present. The number plate panel is blank. |
| Road-sign artwork | Pass. No signs. Plain lane dashes and kerb lines only. |
| Protected landmark | Pass. The skyline is plain rectangles with no recognisable building. |
| Real car design | Pass. Generic blocky rear view; I recognise no real model. |
| Misleading | Pass. A car on a road towards a city fits the game. Suits a 4+ audience. |
| File | Pass. 1024 x 1024, sRGB, no alpha. |
| `docs/CREDITS.md` | Partial. Source, author, licence and commercial use are present. The AI tool, model version and terms are missing (`docs/SECURITY.md` line 32, rule 1); see item 1. |

The trade mark view comes from looking at the icon and script. I did not run an image search or a trade mark register search.

## Before the App Store (not blocking)
1. [must before App Store] art-audio, `docs/CREDITS.md`: the icon was made by an AI agent writing code. Our rule 1 needs the tool, model version and terms recorded. The other agent-generated rows have the same gap, so one shared note can cover them all. Must be done before App Store submission.
2. [should] Owner to decide: the "CC0 dedication" on our own icon lets anyone reuse it. For a brand asset, "Own original work, all rights reserved" is safer. Best changed before the repo or icon is made public.
3. [should] Once the final name is set, compare the icon with App Store driving games for lookalikes. Car-on-a-road icons are common. If the icon will be registered as a trade mark, ask a lawyer.
4. [check] The store icon and in-app icon must match, and the player car should still look like the icon at release.
