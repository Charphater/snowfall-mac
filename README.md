# ❄️ Snowfall

A little winter for your Mac. A native, dependency-free menu bar app that floats gentle snow over your desktop while you keep working.

## Features

- Transparent, click-through snowfall on every connected display.
- Snowflake menu bar button opens a compact dark control panel.
- Flurries, Snowfall, and Blizzard presets.
- Live density, falling speed, and left/right wind controls.
- **No wind** checkbox (on by default) keeps falling snow vertical, even when changing presets.
- Six-armed, branching snowflakes gently rotate as they fall.
- Snow compacts into solid, smooth snowbanks on window tops and the Dock edge, instead of separate balls.
- Sweep your cursor through snow to brush it away, or press **Clear snow**.
- Shake a window left/right with two quick reversals to drop its snow toward the Dock.
- Moving a window normally carries its snow with it; closing it drops its snow.
- Pause/resume; saved weather settings; stops rendering while displays sleep.
- No network calls, analytics, accounts, or accessibility permissions.

## Download

Download [Snowfall-macOS.zip](Snowfall-macOS.zip?raw=true), unzip, and open Snowfall.app. This prebuilt app is for Apple Silicon Macs. For Intel Macs, build from source.

## Build and run

Requires macOS 13 or later and Apple Command Line Tools (`xcode-select --install`).

```sh
bash build.sh
open build/Snowfall.app
```

Drag `build/Snowfall.app` to Applications if desired. Click the snowflake in the menu bar for controls. Closing the controls leaves the snow running; use **Quit** to stop the app.

The build script targets your current Mac architecture and ad-hoc signs the app. It is not Apple notarized. A downloaded binary may require approval in macOS Privacy & Security. Build from source for your own Mac; public distribution with seamless Gatekeeper approval requires Developer ID signing and notarization.

## Validation

```sh
bash test.sh
bash build.sh
./build/Snowfall.app/Contents/MacOS/Snowfall --smoke-test
```

The GUI smoke test verifies one overlay per display, click-through/non-key windows, and pause/resume. Run it in a logged-in macOS desktop session. Deterministic physics tests cover settling, no wind, shaking, Dock landing, brushing, closing windows, occlusion, and slow dragging. CI runs those tests and builds the app; it does not run the GUI test.

The overlay joins desktop Spaces and opts into full-screen auxiliary display. macOS may hide it over protected content or some exclusive full-screen apps. Display hot-plug handling is implemented; physical multi-monitor and full-screen behavior should be checked on your setup.

Window outlines come from Core Graphics window metadata; no window images or titles are captured. If the Dock does not expose a usable window rectangle, snow settles along the reserved Dock screen edge. Auto-hidden or side Docks fall back to the bottom screen edge; individual Dock icon shapes are not traced.

Built with Swift, AppKit, and Core Graphics. An independent snowfall utility inspired by desktop snow apps; not affiliated with Snowy.
