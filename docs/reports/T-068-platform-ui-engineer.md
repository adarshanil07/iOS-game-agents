# T-068 audio session
Session activation moved off the main thread (FeelAudioSession seam, LiveFeelAudioSession on a global queue). Engine starts only once sessionActive; stopAll/interruption invalidate via generation counter; failed activation silent, no per-cue retry; warmUp does not stack. engine.start() stays on main (no warning observed). Gate: UI tests 4/4, warning gone; only failure is SliceFlowTests.swift:12 (T-067).

Fix round 1: stopAll now clears activationFailed (one retry per run/pause/leave, not per cue) and cancels only a pending activation, keeping a finished one so the first cue after pause/restart plays. Tests added for retry after stopAll, comeback after pending stopAll, finished-kept, and interruption while paused.
