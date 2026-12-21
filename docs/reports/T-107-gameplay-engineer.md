# T-107 Lighting, sky, haze
Entry: `WorldLook.attach(to: session.root)` (one Task in RunWorldView). Code: Packages/GameWorld/Sources/GameWorld/Look/.
- Sun: replaces the session placeholder DirectionalLight; 40 deg, #FFF1DC, shadow maximumDistance 60 m (all tile meshes cast within that range; per-material opt-out is not possible because a tile is one entity).
- IBL: `sky_overcast` from WorldAssets when present (T-117 not merged here, so the generated equirect gradient was used). Receiver component is on the session root.
- Sky: dome repainted with a zenith #8FB4DC to horizon #D5DCE2 gradient texture.
- Haze: NOT a surface shader. This Mac has no Metal Toolchain (`xcrun metal`: "missing Metal Toolchain"; fix is `xcodebuild -downloadComponent MetalToolchain`), so any .metal file breaks the build. A working-by-design shader draft is not shipped. Instead 3 translucent open cylinders (haze colour, opacity fades with height, same colour so order is irrelevant) follow the camera via a tiny System (one position write per shell per frame). Coverage 25% at ~300 m, 95% at ~690 m. Cost: +3 draws (Start about 125 of 150; DrawEstimate.effectDraws is not updated, outside my paths), extra overdraw on the lower screen.
- Frame time: not measured numerically (DEBUG stats overlay hidden for the shots); the shots ran smoothly on iPhone Air simulator. Needs a device or QA measurement.
- NOT done, needs Geometry change: grass is still bright (tint 0.62,0.9,0.5 on mat_verge_grass in RouteWorldBuilder.swift; ART_STYLE verge #6F8A55 would be about tint 0.45,0.6,0.35). Road reads mid-grey already. Preview window (WorldPreviewView) has its own sun and is unlooked.
- Screenshots: DEBUG `-lookDrive YES` (Look/LookDebug.swift) hosts an autopilot run without HUD; T-107-start.png, T-107-midroute.png (preset path not used). Black pill at left is the simulator's island.

## Fix round (review)
- attach is idempotent (sun, haze, sky light, placeholder DirectionalLight replaced); tests added. Look is now two steps: `attachLook` (sync: sun, sky paint, haze) and `attachEnvironment` (async sky light swap, honours cancellation). RunWorldView keeps the Task and cancels it on disappear.
- ImageBasedLightReceiverComponent: could not consult the xcode MCP DocumentationSearch from this agent, so descendant behaviour is UNVERIFIED. It is set on the session root. Route-world tiles are built in Geometry/RouteWorldBuilder.swift:74 (before attach, under world.root); props are streamed later in Run/PropStreamer.swift:47 (`root.addChild(model)`), which is after attach. If the receiver does not reach descendants, set an ImageBasedLightReceiverComponent on those (outside T-107 paths).
- Haze shells now use faceCulling .front (camera is inside each shell, only the far wall is drawn).
- Frame time with and without shells: NOT measured. Simulator GPU timing does not predict device cost; needs a device run (QA/performance-engineer).
