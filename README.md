# AmbientBuddy

## Why it exists

Ever sat in a gloomy room on a dark winter afternoon, squinting at a bright screen, patiently waiting for macOS to finally switch to Dark Mode at sunset?

AmbientBuddy to the rescue — it doesn't wait for sunset. It reads your Mac's ambient light sensor and adapts to the room you're actually in, not the time of day:

- **Appearance** — Light/Dark Mode switches when the room gets dark or bright, at a threshold you set.
- **Brightness** — the display dims and brightens smoothly along a configurable curve as the light around you changes.

Colour temperature is deliberately left to f.lux or Night Shift — AmbientBuddy complements them.

<p align="center">
  <img src="Assets/AmbientBuddy_settings_light_upper_demo-coords_rounded.png" alt="AmbientBuddy settings, upper half in Light Mode: appearance threshold, delay, and sunset lock" width="340">
  <img src="Assets/AmbientBuddy_settings_dark_lower_rounded-top.png" alt="AmbientBuddy settings, lower half in Dark Mode: brightness limits, response shape, transition range, and response graph" width="340">
</p>

## Features

- **Automatic appearance:** Set the ambient-light threshold and delay for switching between Dark and Light Mode. Smoothed readings and the delay prevent flickering from brief shadows or light hovering near the threshold.
- **Sunset lock:** Optionally block switching back to Light Mode between local sunset and sunrise, even in a brightly lit room. It never forces Dark Mode at sunset. Location is set or refreshed in Settings.
- **Automatic brightness:** Set maximum and minimum brightness, then tune the response:
  - **Brightness Response Shape** — from *Slower at ends*, through *Linear*, to *Faster at ends*.
  - **Brightness Transition Range** — spreads the transition across darker and brighter ambient conditions.
  - The graph shows the response curve, its transition endpoints, and the current sensor reading and target brightness. The settings window also shows the current ambient reading next to the appearance threshold; the graph's ambient scale is logarithmic, from 0.01 to 30,000 lux.
- **Manual control:** Pause and resume automatic brightness from the menu bar. AmbientBuddy also pauses when it detects a manual brightness adjustment, so it doesn't fight your change.
- **Menu bar controls:** Open Settings, toggle automatic theme or brightness control, pause/resume brightness control, launch at login, and quit.
- **Dock visibility:** Optionally hide AmbientBuddy from the Dock and App Switcher; menu bar controls stay available.

## Download

Download the latest macOS build from [GitHub Releases](https://github.com/ebunubunu/AmbientBuddy/releases/latest). Unzip the archive and move `AmbientBuddy.app` to Applications.

Initial builds are not signed with an Apple Developer ID or notarized. On first launch, macOS may block the app; in Finder, Control-click `AmbientBuddy.app`, choose **Open**, then confirm **Open**. AmbientBuddy uses undocumented macOS interfaces, so only run it if you trust the source.

## Requirements and limitations

- macOS 12 or later.
- A Mac with a built-in ambient light sensor. Macs without one and external displays are not supported; brightness control applies to the built-in display only.
- Tested on a MacBook Air with M1.

AmbientBuddy relies on undocumented macOS interfaces to read the ambient light sensor and control brightness and appearance, because Apple provides no public API for this. A future macOS update may change or break these interfaces, and the app cannot be distributed via the Mac App Store.

## Build

Open `DarkModeBuddy.xcodeproj` in Xcode, select the **DarkModeBuddy** scheme, then build and run. The project includes its dependencies.

## Credit and license

AmbientBuddy is an unofficial fork of [DarkModeBuddy](https://github.com/insidegui/DarkModeBuddy) by [Guilherme Rambo](https://github.com/insidegui) — thanks for the original project. Not affiliated with or endorsed by him; if you only need appearance switching, use the original.

Licensed under the BSD 2-Clause License. See [LICENSE](LICENSE).

Vibe-coded by a noob. Use at your own risk.
