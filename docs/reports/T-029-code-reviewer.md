# T-029 code review
Owner: code-reviewer (saved by producer) · Verdict: changes-needed, 2 must, 6 should

Binding rules §9 hold (MAC failure with decodable payload → repaired, re-signed, silent; create() only from .notFound).

## Must
1. FileSaveStore.swift:545-565, 569-574: newer-format primary + readable backup → backup chosen, `blocked` unset, later `save` overwrites the newer primary (also when load never called). Set blocked = .unsupportedNewerFormat whenever sawNewer; write() refuses to replace a primary that reads `.newer`. Test: newer primary + good backup.
2. FeelOutputs.swift:156-177 SynthFeelAudio: `loopsStarted` never reset; after interruption/route change engine restarts but loops stay silent. Observe AVAudioEngineConfigurationChange and AVAudioSession.interruptionNotification, reset and reschedule; remove observers in deinit; fallback reset when ensureRunning calls engine.start().

## Should
3. prepare() synthesises 22 buffers on the main actor at first play (countdown hitch): add public warmUp() called at load.
4. FeelPlayer.react every frame: read reduceMotion only when cues non-empty; skip updateContinuous when quantised inputs unchanged.
5. CoreHapticsOutput: set resetHandler/stoppedHandler; cache engine state.
6. .heatChanged always maps to .heatUp; .caughtMeterTick and .uiTap unmapped: fix or document.
7. Mix literals (1200 cents, 0.3, 0.5, 0.2, 0.6) → feel.json (designer, later).
8. No tests for CoreHapticsOutput/SynthFeelAudio; FeelTests hard-code feel.json values: read from tuning.
