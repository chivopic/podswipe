<p align="left">
  <img src="./PodSwipe/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="88" alt="PodSwipe App Icon" />
</p>

# PodSwipe

**Built for podcast enthusiasts — seek playback effortlessly by swiping your AirPods stem.**

[Website](https://podswipe.vercel.app) · [简体中文](./README.md) · [English](./README_EN.md)

[![Website](https://img.shields.io/badge/Website-podswipe.vercel.app-0071e3?logo=vercel&logoColor=white)](https://podswipe.vercel.app)
[![iOS 17+](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://github.com/chivopic/podswipe)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Zero%20Dependencies-F05138?logo=swift&logoColor=white)](https://github.com/chivopic/podswipe)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)

---

<p align="center">
  <img src="./docs/screenshots/01-player.png" width="22%" alt="Player" />
  <img src="./docs/screenshots/02-library.png" width="22%" alt="Library" />
  <img src="./docs/screenshots/03-discover.png" width="22%" alt="Discover" />
  <img src="./docs/screenshots/04-diagnostics.png" width="22%" alt="Diagnostics" />
</p>

## Overview

AirPods Pro support capacitive stem swipes for volume control, but iOS does not expose an API to remap that gesture. Skipping sponsor reads or rewinding a few seconds while listening to podcasts still requires pulling out your phone or multi-pressing the stem.

PodSwipe is built with pure SwiftUI, AVFoundation, and MediaPlayer with zero third-party dependencies. It maps AirPods stem swipes to forward/backward seeking during playback and automatically restores normal volume control whenever playback is paused. No jailbreak required—sign and install with a free personal Apple ID via Xcode.

## Features

- **Stem Swipe Seeking**: Defaults to `±15s` per swipe; optionally supports consecutive-swipe acceleration (`15s → 30s → 60s → 120s`) with instant reset on reverse direction.
- **Pause to Unlock Volume**: Swiping seeks while playing; single-pressing the stem to pause immediately restores normal system volume control, and resuming locks onto the new volume baseline.
- **Lock-Screen Background Support**: Works while locked in your pocket, tuned specifically for AirPods Pro 3's `5%` volume step to avoid drift or runaway feedback loops.
- **Audio Feedback**: Plays subtle synthesized chimes (ascending for forward, descending for rewind), toggleable in Settings.
- **Flexible Sources**:
  - Built-in Apple Podcasts search and link-to-RSS lookup;
  - Full RSS 2.0 / iTunes XML feed parsing;
  - Xiaoyuzhou single episode & multi-episode show import;
  - Automatic clipboard detection banner when returning to the app.
- **Daily Player Essentials**: Local subscription library, automatic resume position, `0.8x–2.5x` playback speed, clickable Shownotes timestamps, live diagnostics chart, and an offline 10-minute test track.

## How It Works

1. Observes changes to `AVAudioSession.outputVolume` via KVO during active playback.
2. When volume steps up or down, seeks `AVPlayer` forward or backward and plays a short chime.
3. After a `40ms` delay, silently restores system volume back to the baseline using a persistent, nearly transparent `MPVolumeView` (`alpha = 0.01`) mounted on the key `UIWindow`, while a `250ms` suppression window ignores the rebound's own KVO events.
4. Clamps the baseline volume to `[20%, 80%]` upon activation so swipes are never blocked at `0%` or `100%`.

## Installation

Requires a Mac with **Xcode**, a USB cable, and any free personal Apple ID (no paid developer account needed).

1. **Clone or Download**
   - Click `Code` → `Download ZIP` and unzip (or run `git clone https://github.com/chivopic/podswipe.git`).
   - Open `PodSwipe.xcodeproj` in Xcode.

2. **Configure Signing**
   - Select the top `PodSwipe` project in the sidebar → choose the `PodSwipe` target → open `Signing & Capabilities`.
   - Click `Add Account...` next to `Team`, sign in with your Apple ID, and select your `Personal Team`.
   - If `Bundle Identifier` reports a conflict, change `com.podswipe.app` to a unique identifier (e.g. `com.yourname.podswipe`).

3. **Build & Run on iPhone**
   - Connect and unlock your iPhone (tap **Trust** if prompted).
   - Switch the device selector at the top center of Xcode from the Simulator to your **physical iPhone**.
   - Press `▶` (`⌘ + R`) to build and install:
     - If macOS prompts for `codesign` keychain access, enter your **Mac login password** and click **Always Allow**.
     - If prompted about Developer Mode, enable **Settings → Privacy & Security → Developer Mode** on your iPhone, reboot, and run again.
     - If iOS reports an untrusted developer certificate, trust it under **Settings → General → VPN & Device Management**.

Once installed, you can unplug the cable and use PodSwipe standalone. Free personal Apple ID profiles expire every 7 days—simply reconnect and press `⌘ + R` to renew without losing subscriptions or playback progress.

## Project Structure

```text
PodSwipe/
├── App/          # App entry, foreground clipboard detection, settings persistence
├── Models/       # Show, episode, gesture config, and diagnostics models
├── Core/
│   ├── Gesture/  # SwipeGestureStateMachine, VolumeInterceptor
│   ├── Audio/    # Player manager, route monitor, chime synth, offline test track
│   ├── Parser/   # Apple Podcasts API, RSS parser, Xiaoyuzhou parser, timestamps
│   └── Storage/  # Local library & resume position store
└── Views/        # Player, Library, Discover, Show Detail, Shownotes, Diagnostics, Settings
PodSwipeTests/    # 20 XCTest unit tests
```

Run unit tests:

```bash
xcodebuild test \
  -project PodSwipe.xcodeproj \
  -scheme PodSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## Roadmap

See [SPEC.md](./SPEC.md) for the full technical specification.

- [x] **Phase 1**: Pure Swift gesture state machine, background rebound, AirPods route filter, audio chimes, offline test track, real-time diagnostics
- [x] **Phase 2**: Apple Podcasts search & RSS lookup, RSS 2.0 XML parser, Xiaoyuzhou multi-episode import, local library, resume position, playback speed, clickable Shownotes timestamps, clipboard banner
- [ ] **Phase 3**: Offline episode downloads, iOS Share Extension, AppIntents (Shortcuts / Action Button), sleep timer, OPML import/export

## FAQ

- **Do the iPhone's physical volume buttons also trigger seeking while playing? How do I adjust real volume?**  
  Yes. iOS reports AirPods stem swipes and hardware volume button presses through the same system volume change event, so both trigger seeking while AirPods are connected and playing. To adjust actual volume, you can: (1) single-press the stem to pause and adjust system volume normally (*Pause to Unlock Volume* is enabled by default), (2) use the in-app volume slider on the Player screen, or (3) temporarily toggle off swipe-to-seek in the top-right corner.
- **Why isn't it on the App Store?**  
  App Store Review Guideline 2.5.9 disallows repurposing system volume controls. PodSwipe is distributed as an open-source, zero-dependency project for personal sideloading.
- **Which headphones are supported?**  
  Requires iOS 17+ and works out of the box with AirPods that support stem volume swipe (e.g. AirPods Pro 2 / 3). You can also switch **Settings → Route Filter** to *Any Bluetooth* or *All Outputs* for other Bluetooth headphones or hardware volume buttons.

## License

Released under the [MIT License](./LICENSE).
