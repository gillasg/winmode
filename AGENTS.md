# WinMode – contributor guide

Native macOS menu-bar utility (Swift / SwiftUI / AppKit) that adds Windows-style window and Dock behaviour.

## Rules
- The UI must look native to macOS: `NSVisualEffectView` glass, traffic lights, SF Symbols, system fonts and spacing. Never use Windows-styled chrome.
- No third-party dependencies.
- Put pure logic in `Sources/WinModeCore` and cover it with tests. Keep AX, CGEvent and ScreenCaptureKit code in `Sources/WinMode`.
- Every feature is a `FeatureModule` with `start()`/`stop()`, toggled from `AppSettings`.
- All event interception goes through the single shared `EventTap`. A handler returns `true` to consume the event.
- Coordinates: Accessibility and CGEvent use a top-left origin. Cocoa uses bottom-left. Convert with `SnapGeometry.flip` or the `Screens` helpers.
- Never use AppleScript or System Events. Everything goes through public AppKit/Accessibility/CoreGraphics APIs, plus the documented private calls listed in the README.
- No AI or tool attribution in code, comments, docs or commit messages.

## Layout
- `WindowCensus` decides what a real window is. Auto-Quit, the preview shelf and Show Desktop all go through it, so fix classification bugs there, not in the managers.
- `DockShelfLayout` owns every preview-shelf dimension and position. The SwiftUI view only reads the resolved geometry.
- Window and Dock geometry is top-left origin on the AX side and bottom-left on the Cocoa side; `Screens` converts at the boundary.

## Commands
- Tests: `./scripts/test.sh` (wraps `swift test`, and adds the swift-testing paths when only the Command Line Tools are installed)
- App bundle: `./scripts/build-app.sh` → `build/WinMode.app` (signed ad-hoc, not launched)
- Build and test in the foreground. Don't launch the app or trigger permission prompts from scripts.
