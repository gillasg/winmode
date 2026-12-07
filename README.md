# WinMode

A small native macOS menu-bar utility that brings Windows window and Dock habits to
macOS. It looks and feels like macOS: frosted glass, SF Symbols, and system fonts and spacing.

Swift / SwiftUI / AppKit only. No third-party dependencies. macOS 14+ on Apple Silicon.

## Features

| Feature | What it does |
| --- | --- |
| **Auto-Quit** | Closing an app's last window quits the app. You can edit the exclude list. Finder is always excluded. |
| **Dock click to minimize** | Clicking the Dock icon of the app that's already in front hides it. Click again to bring it back. |
| **Dock previews** | Hover over a running app's Dock icon to see a glass popover with a thumbnail of each window. Each card has Minimize, Maximize and Close buttons, and the header has a Quit button. |
| **Maximize on the same desktop** | The green button fills the visible screen without opening a new Space, so the Dock and menu bar stay visible. Click it again to restore the window's previous frame. Option-click still gives native full screen. |
| **Snapping** | Drag a window to the left or right edge for halves, to a corner for quarters, or to the top edge to maximize. A glass overlay previews the result. |
| **Option-Tab switcher** | A glass HUD that lists each window separately, with thumbnails. |
| **Three-finger Show Desktop** | Swipe down with three fingers to hide all windows. Swipe up to bring back exactly those windows. When nothing was hidden, swipe up does Mission Control as usual. |

### Keyboard

| Keys | Action |
| --- | --- |
| `⌃⌥←` / `⌃⌥→` | Left / right half |
| `⌃⌥↑` | Maximize (same desktop) |
| `⌃⌥↓` | Restore the frame from before the snap, or minimize |
| `⌃⌥U` `⌃⌥I` `⌃⌥J` `⌃⌥K` | Top-left, top-right, bottom-left, bottom-right quarter |
| `⌥⇥` / `⌥⇧⇥` | Window switcher, next / previous. Release `⌥` to switch. `W` closes, `M` minimizes, `esc` cancels |

## Permissions

1. **Accessibility** (required): lets WinMode move and resize windows, watch for window closes, and see clicks on the Dock and the green button.
2. **Screen Recording** (optional): used only for live thumbnails. Without it, previews show app icons and titles.

The Settings window shows whether each permission is granted and has a button that opens the right pane in System Settings.

Because the app is signed ad-hoc, macOS treats each rebuild as a new app. After rebuilding, turn WinMode off and on again in both privacy lists.

## Build

```sh
./scripts/test.sh          # unit tests (works with just the Command Line Tools or with Xcode)
./scripts/build-app.sh     # creates build/WinMode.app, signed ad-hoc
open build/WinMode.app
```

## Layout

```
Sources/WinModeCore/   Pure logic with no side effects, fully unit tested
  ShowDesktopStateMachine.swift   gesture state machine + swipe recognizer
  SnapGeometry.swift              edge/corner zones, snap frames, coordinate flips
  MaximizeTracker.swift           per-window restore frames
  AutoQuitRules.swift             exclude list + Finder invariant
  WindowSwitcherOrdering.swift    filtering and ordering for Option-Tab
Sources/WinMode/       AppKit / Accessibility / ScreenCaptureKit glue, one file per feature
Tests/WinModeTests/    swift-testing suites for WinModeCore
```

## Notes and limitations

- Three-finger gestures are read from the system's MultitouchSupport framework, which is
  loaded at runtime only. WinMode watches the gesture but never blocks it. If three-finger
  swipes are also assigned to Mission Control / App Exposé in System Settings → Trackpad,
  macOS runs its own action too. Set those to four fingers for the cleanest result. This
  feature is off by default.
- Window IDs come from `_AXUIElementGetWindow`, a private but long-stable HIServices call.
