# WinMode

A small native macOS menu-bar utility that brings Windows window and Dock habits to
macOS. It looks and feels like macOS: frosted glass, traffic lights, SF Symbols, and
system fonts and spacing.

Swift / SwiftUI / AppKit only. No third-party dependencies. macOS 14 or later.

## Features

| Feature | What it does |
| --- | --- |
| **Auto-Quit** | Closing an app's last window quits the app. Hidden helper windows from Electron and Chromium apps are ignored, so Spotify, Slack, Discord and VS Code quit the moment their real window closes. Finder is always excluded, plus your own exclude list. |
| **Dock click to minimize** | Clicking the Dock icon of the app that is already in front hides it. Click again to bring it back. |
| **Hover previews** | Hover a running app's Dock icon for a glass shelf with a live thumbnail of every window. Close, minimize and maximize from the macOS traffic lights in the shelf header. The strip stays centred on the icon and never runs off the screen. Closing the last window there quits the app too. |
| **Maximize on the same desktop** | The green button fills the visible screen without opening a new Space, so the Dock and menu bar stay visible. Click it again to restore the window's previous frame. Option-click still gives native full screen. |
| **Snapping** | Drag a window to the left or right edge for halves, to a corner for quarters, or to the top edge to maximize. A glass overlay previews the result. |
| **Three-finger Show Desktop** | Swipe down with three fingers to hide every window. Swipe up to bring back exactly those apps. When nothing was hidden, swipe up does Mission Control as usual. |

### Keyboard

| Keys | Action |
| --- | --- |
| `⌃⌥←` / `⌃⌥→` | Left / right half |
| `⌃⌥↑` | Maximize (same desktop) |
| `⌃⌥↓` | Restore the frame from before the snap, or minimize |
| `⌃⌥U` `⌃⌥I` `⌃⌥J` `⌃⌥K` | Top-left, top-right, bottom-left, bottom-right quarter |

## Three-finger gestures

WinMode reads the trackpad through the system MultitouchSupport framework, which only
observes the gesture: it never blocks it. macOS also ships its own three-finger gestures,
so give the two of them different fingers:

1. Open **System Settings → Trackpad → More Gestures**.
2. Set **Mission Control** to four fingers.
3. Set **App Exposé** to four fingers (or off).
4. Turn on **Three-Finger Show Desktop** in WinMode.

Swipe between pages can stay on two fingers. The feature is off by default, because with
Mission Control still on three fingers both actions would run at once.

## Permissions

1. **Accessibility** (required): lets WinMode move and resize windows, watch for window
   closes, and detect clicks on the Dock and the green button.
2. **Screen Recording** (optional): used only for live thumbnails. Without it, previews
   show app icons and titles.

The Settings window shows whether each permission is granted and has a button that opens
the right pane in System Settings.

Because the app is signed ad-hoc, macOS treats each rebuild as a new app. After rebuilding,
turn WinMode off and on again in both privacy lists.

## Build

```sh
./scripts/test.sh          # unit tests (works with just the Command Line Tools or with Xcode)
./scripts/build-app.sh     # creates build/WinMode.app, signed ad-hoc
open build/WinMode.app
```

## How it works

```
Sources/WinModeCore/   Pure logic with no side effects, fully unit tested
  WindowCensus.swift              which windows are real (ignores Electron helper windows)
  AutoQuitRules.swift             exclude list + Finder invariant
  DockShelfLayout.swift           preview shelf sizing, centring and screen clamping
  ShowDesktopStateMachine.swift   gesture state machine + swipe recognizer
  SnapGeometry.swift              edge/corner zones, snap frames, coordinate flips
  MaximizeTracker.swift           per-window restore frames
  EventTapGuard.swift             event-tap timeout circuit breaker
  ClickRegions.swift              pure Dock-edge and traffic-light hit tests
Sources/WinMode/       AppKit / Accessibility / ScreenCaptureKit glue, one file per feature
Tests/WinModeTests/    swift-testing suites for WinModeCore
```

A few implementation notes:

- Auto-Quit trusts two views of the same app: Accessibility (every window, including
  minimized ones on other Spaces) and the window server (what is actually on screen). An
  app is only finished when both agree there is nothing left. A cheap window-server poll
  and a slower Accessibility sweep catch apps whose notifications stop arriving.
- A window counts as real when it is on layer 0, at least 40 points on each side, not
  transparent, and either on screen or minimized. A title alone proves nothing: hidden
  helper windows have titles too.
- The event tap subscribes only to the clicks and keys it uses, pre-filters every click
  with pure geometry (Dock edge, traffic-light corner, titlebar) and caps Accessibility
  messages at 50 ms. If macOS disables the tap for slow answers three times in ten
  seconds, a circuit breaker leaves it off for a quiet spell instead of fighting back.
- Preview placement is computed before the panel is shown, so a multi-window strip is
  centred on the Dock icon and shrinks its cards rather than clipping at a screen edge.

## Notes and limitations

- Window IDs come from `_AXUIElementGetWindow`, a private but long-stable HIServices call.
- Show Desktop hides apps, which is what restores them exactly. Apps that refuse to hide
  have their windows minimized instead, and those windows are restored by a swipe up.
- Auto-Quit waits about half a second before deciding, so closing a tab that merges back
  into another window does not quit the app.
