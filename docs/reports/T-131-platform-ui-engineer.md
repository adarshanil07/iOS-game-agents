# T-131 audio start-up abort
Crash: RootView.load -> FeelPlayer.warmUp -> SynthFeelAudio.prepare -> AVAudioEngine.mainMixerNode -> RPC timeout -> abort (main thread).
Fix (Feel/FeelOutputs.swift, SynthFeelAudio): warmUp only starts the off-main session activation; engine graph is built lazily
after the session is active, on first cue or run; start errors are caught; isUnavailable exposed; one retry on the next run (stopAll arms it).
Test: Tests/GameServicesTests/AudioStartFailureTests.swift. Gate not run (queued).
Note: code lives in Feel/, not Audio/ (no such dir), so the edit is slightly outside the listed paths. No App/ change needed.
Round 2: AVAudioEngine, graph, mixer and start now live in FeelEngineHost (serial queue); main actor keeps a Sendable ready/failed state and sends cue/param/volume commands. Cues before ready are dropped. Tests added for off-main start, warm-up, dropped cues. Not compiled or run (gate queued).
