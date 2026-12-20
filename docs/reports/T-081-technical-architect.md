# T-081 iPad settings for the upload
owner: technical-architect

## Change
- `Config/App.xcconfig`: iPad lists all four orientations, iPhone stays landscape only, no `UIRequiresFullScreen`.
- `Config/App-Info.plist` (new, partial): `UIApplicationSupportsMultipleScenes` = false. The generated scene manifest always wrote true, so its `_Generation` setting is now NO. The project file is unchanged.

## Apple's documentation
TN3192 (revision 2026-10-09) supports the decision: support all interface orientations, and leave out `UIRequiresFullScreen`. It also says a launch screen is required for submission from iOS 27; our plist has `UILaunchScreen`. I found no Apple text about ITMS-90474 itself.

## Evidence
- Built Info.plist before and after, Debug and Release (simulator): only `UIApplicationSupportsMultipleScenes` and `UISupportedInterfaceOrientations~ipad` differ. No compiler warnings; the one log notice ("Metadata extraction skipped, no AppIntents.framework") is also in the build before the change.
- `testflight.sh verify-app` on the Release simulator app: every plist check passes. One other check fails, "could not read the entitlements". The app built from the unchanged commit fails the same way, so this change is not the cause; a simulator app carries no entitlements to read. The script needs no change for this task.
- iPad (A16), iOS 27.3, Debug, throwaway UI test (not committed): splash, run, pause, quit dialog and menu in portrait; run and menu in landscape; both upside-down positions. The window filled the screen each time, and gas, brake and pause were hittable and inside it.
- Turned during a run, portrait to landscape and back: after each turn gas raised the speed (11 to 22 mph in landscape, 17 to 28 back in portrait), brake lowered it, and drag steering turned the car both ways. Nothing clipped or stretched.
- iPhone 17e: held in portrait, at launch and during a run, the window stays 844 x 390 landscape.

## Not verified
- App Store Connect accepting the upload; only the upload shows that.
- A device or archive build, a real iPad, and the Release app running (Release was built and its plist checked).
- Turning while a finger is down on a pedal or steering; Split View and small resized windows, which iPadOS allows.
- Opening a second window by hand; only the plist value was checked.
- Results, settings and the tutorial past its first steps in portrait in this task.

## For the producer
- Portrait shows less road to each side: the camera's vertical field of view is fixed. Playable, a designer's call.
- My first test held a hard right steer: the car stopped against the kerb at 0 mph and 5 s of gas did not free it. "Reset car" appeared. The hard steer also stopped the car on the iPhone, so it is not caused by turning the iPad.
- `docs/GDD.md` 3.1 and `docs/BRIEF.md` still say landscape only for both devices (not my paths).
- Seen at the start line on the iPhone: the ground ends just behind the car, so sky shows below the road. Not touched here.
