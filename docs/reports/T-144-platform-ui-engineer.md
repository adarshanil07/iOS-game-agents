# T-144 audio start must never abort
Finding: on this stalled simulator ANY AVAudioEngine output-node access (outputNode, outputFormat, mainMixerNode) aborts after ~12 s (AURemoteIO::Cleanup RPC timeout). Reproduced with a standalone probe binary run via simctl spawn. Session activation succeeds, so it is no probe. Raw AudioUnit init/uninit aborts too.
Graceful alternatives on the stalled server: AudioQueueStart returns error -66681 after ~30 s; AVAudioPlayer.play returns false after ~15 s. Neither aborts.
Fix (Feel/FeelOutputs.swift): LiveFeelAudioSession.activate = setCategory + setActive + FeelOutputProbe (silent AudioQueue create/start/dispose), all on a background queue under FeelTimedWork (4 s timeout). Failure or timeout means the existing silent path (no engine is ever created). One probe at a time (lock). Also: mediaServicesWereReset observer resets host and re-activates (FeelEngineHost.reset).
Tests: FeelTimedWorkTests (timeout, result, media reset). GameServices: 76/76.
Verified: Release build on iPhone 17 (stalled server) alive 150 s, no new LondonDrive .ips. Healthy-server path (probe succeeds quickly then engine) NOT verifiable on this Mac: needs a device check.
Residual: if the server stalls after the probe passes, the engine can still abort (uncatchable).
