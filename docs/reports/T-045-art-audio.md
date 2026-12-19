# T-045 App icon (art-audio)

Picture: our yellow car from behind on a dark road with white lane dashes running to a low skyline of plain blocks at dusk. Flat shapes, no text, no brand, badge, roundel, sign art or real landmark. The number plate area is a blank panel.

- Source: `Assets/icon/make_icon.swift` (CoreGraphics). Regenerate: `swift Assets/icon/make_icon.swift App/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
- Output: 1024x1024 sRGB, no alpha (checked with sips). Single-size iOS `Contents.json`; no dark or tinted variants yet.
- Checked at 1024 px and 60 px: car, road and skyline stay readable.
- Build: simulator build on iPhone 17e with `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon` succeeded; AppIcon60x60@2x.png and Assets.car are in the .app, Info.plist has CFBundleIconName AppIcon. The only "warning" line is the informational AppIntents metadata skip from the build tool.
- Licence: own work, listed in docs/CREDITS.md. Needs security-compliance check.
