# T-140b clip wiring
FeelClipMix (pure): rpm from speed, equal-power band weights, +-15% band rates, skid from slip, wind from speed, flat traffic bed 0.12.
FeelClipLibrary loads wz_* from WorldAssets.bundle on the audio queue (manifest gives band rpm); any missing engine band, or a missing wind clip, falls back to the synth.
Host: 4 player+varispeed nodes, skid and traffic nodes (both or neither). T-131 rules kept (lazy off-main start, isRunning guards, fakeStart seam, SilentFeelAudio).
Open: nothing feeds rear slip yet. FeelPlayer.setRearSlip(_:) is the hook for GameWorld/GameUI; skid stays silent until called.
Tests: swift test on the Mac (67/67); gate.sh not run. No simulator listening check done.
