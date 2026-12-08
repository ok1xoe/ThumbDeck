# Mac App Store materials

ThumbDeck is distributed on [GitHub Releases](https://github.com/ok1xoe/ThumbDeck/releases); it is **not** submitted
to the Mac App Store at the moment. Everything needed for a submission is kept here:

| File | Contents |
|---|---|
| `manifest.json` | App Store texts (name, subtitle, promotional text, description, keywords), review notes, privacy answers, category, URLs, web page content |
| `../docs/screenshots/*.png` | screenshots, 2560 × 1600, RGB |
| `project.yml` | XcodeGen project (sandboxed build of the same sources): `xcodegen generate`, then open `ThumbDeck.xcodeproj` |
| `ThumbDeck.entitlements` | App Sandbox + user-selected files (read-only) |
| `PrivacyInfo.xcprivacy` | privacy manifest |
| `Assets.xcassets` | app icon (from `../Resources/AppIcon-1024.png`) |
| `build-appstore.sh` | sandboxed archive and signed `.pkg`; `--upload` sends it to App Store Connect |
| `ExportOptions.plist` | manual signing: Apple Distribution, 3rd Party Mac Developer Installer, profile *ThumbDeck Mac App Store* |

Before a submission, check in a sandboxed build that *Shortcut* buttons (CGEvent) and the focus return
(Accessibility API) still work – App Review may question the Accessibility use (guideline 2.4.5).
