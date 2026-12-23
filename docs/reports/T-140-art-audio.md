# T-140 audio pass (art-audio)
Clips (CAF IMA4 mono 44.1k, 588 KB total, all loops exactly periodic, -16.0 LUFS measured pre-encode, peaks in manifest):
wz_engine_{idle,low,mid,high}.caf (900/2200/3800/5600 rpm, 2 s), wz_tyre_skid.caf (4 s), wz_wind_road.caf (4 s), wz_traffic_bed.caf (8 s).
Manifest: Packages/WorldAssets/Sources/WorldAssets/Resources/Audio/audio_manifest.json. Generator: Assets/Source/audio/gen_audio.py (build-tool deps numpy and scipy, both BSD-3, not shipped); WAV to CAF via Assets/Source/audio/convert.sh (afconvert -f caff -d ima4 -c 1 -r 44100).
Source: procedural synthesis in-repo (own work, CC0). No freesound download without an account; synthesis is seamless and licence-clean. Real recordings can replace the files later under the same names.
Platform wiring needed (GameServices has no clip loading yet; Feel placeholder synth only):
- Load via WorldAssets bundle (Bundle.module, flat names wz_*), read audio_manifest.json for mode and loops.
- Engine: 4 looping players, crossfade by rpm, playback-rate pitch +-15%; positional for traffic cars (spatial audio on the entity), flat for the player.
- tyre_skid volume from rear slip; wind_road from speed; traffic_bed flat, constant low volume. Keep feel.json mix values.
- Not measured post-encode; IMA4 loops are sample-exact (no AAC priming gap).
