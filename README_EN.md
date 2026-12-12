<div align="center">

# 🎧 PodSwipe

**Swipe your AirPods stem. Skip the ads. Stay in the flow.**  
*Turn your AirPods Pro volume swipe into an eyes-free podcast seek bar.*

[简体中文](./README.md) · [English](./README_EN.md)

[![Platform](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://github.com/chivopic/podswipe)
[![Swift](https://img.shields.io/badge/Swift-Pure%20Native-F05138?logo=swift&logoColor=white)](https://github.com/chivopic/podswipe)
[![Dependencies](https://img.shields.io/badge/Dependencies-Zero-2ea44f)](https://github.com/chivopic/podswipe)
[![Tests](https://img.shields.io/badge/Tests-20%20Passed-brightgreen)](./PodSwipeTests)
[![Verified](https://img.shields.io/badge/Verified-AirPods%20Pro%203-1f6feb)](https://github.com/chivopic/podswipe)

</div>

---

## Why PodSwipe?

We've all been there: you're walking, commuting, or washing dishes while listening to a podcast. A 2-minute sponsor read starts—or you miss a great quote—and you have to pull out your phone, wake the screen, and scrub the timeline (or awkwardly double/triple-press the stem).

The capacitive swipe gesture on AirPods Pro feels effortless, yet Apple locks it strictly to system volume—and commercial podcast apps can't repurpose it due to App Store Guideline 2.5.9.

**PodSwipe** is a free, open-source, zero-dependency native iOS podcast player built for personal sideloading. Keep your iPhone locked in your pocket: swipe up on your AirPods stem to skip forward, swipe down to rewind.

---

## What It Feels Like

- **🎯 Effortless Stem Seeking**: Swipe up to jump **+15s**, swipe down to jump **-15s** (optional consecutive-swipe acceleration `15s → 30s → 60s → 120s` with instant reverse-reset is available in Settings).
- **🔊 Need to Change Volume? Just Pause**: Single-press the stem to pause, and swiping immediately adjusts system volume as usual. Press play again, and PodSwipe locks onto your new volume level seamlessly.
- **🔒 Rock-Solid in the Background**: Tuned on real **AirPods Pro 3** hardware. Works with your screen locked in your pocket—dozens of swipes in a row with zero volume drift and zero runaway loops.
- **🎵 Subtle Eyes-Free Audio Cues**: A soft ascending chime on skip forward and descending chime on rewind—instant confirmation without looking at your screen.
- **🎙️ No Account Required**:
  - Built-in **Apple Podcasts search** (search any public show and subscribe in one tap);
  - Full **RSS 2.0 / iTunes XML** support, **Apple Podcasts link-to-RSS**, direct audio URLs, and **Xiaoyuzhou** episode & show imports;
  - Automatic **clipboard banner** when returning to the app with a podcast link copied.
- **📚 Daily-Driver Essentials**: Local podcast library, automatic resume position, `0.8x–2.5x` playback speed, and **clickable Shownotes timestamps** (`mm:ss` / `hh:mm:ss`).

---

## How It Works (In Plain English)

Think of iOS system volume as a **spring-loaded joystick**:

1. While a podcast is playing, you **swipe up** on your AirPods stem. iOS nudges the volume up by one step.
2. PodSwipe notices the change in the background, immediately **seeks forward 15 seconds**, and plays a gentle chime.
3. Moments later, PodSwipe **silently springs the volume right back** to where it started—so your listening loudness never drifts, and you can keep swiping indefinitely.
4. **Pause playback**, and the spring disengages so you can adjust real volume normally.

<details>
<summary>👨‍💻 Technical Architecture (Click to expand)</summary>

```mermaid
flowchart LR
    A["AirPods Stem Swipe Up<br/>System Volume +5%"] --> B["AVAudioSession.outputVolume<br/>KVO Observer"]
    B --> C{"SwipeGestureStateMachine<br/>In Suppression Window?"}
    C -- "Yes (Self-Rebound)" --> D["Ignore Silently<br/>Prevents Feedback Loop"]
    C -- "No (User Gesture)" --> E["AVPlayer Seek ±15s<br/>+ In-Memory Chime"]
    E --> F["40ms Delay -> Hidden MPVolumeView<br/>Silent Rebound to Baseline"]
    F --> G["250ms Suppression Window<br/>Await Rebound Arrival"]
```

- 100% native **SwiftUI + AVFoundation + MediaPlayer**, **zero third-party dependencies**.
- Baseline volume is clamped to `[20%, 80%]` (aligned with AirPods Pro 3's `5%` hardware step) to prevent deadlocks at `0%` or `100%`.
- A single persistent `MPVolumeView` (`alpha = 0.01`, `isHidden = false`) stays mounted on the key `UIWindow` so background rebound stays active while locked.

</details>

---

## Install on Your iPhone in 3 Minutes

> All you need is a Mac with **Xcode**, a USB cable, and a **free personal Apple ID** (no $99 developer account, no jailbreak).

### 1. Download & Open
- Click **`Code` → `Download ZIP`** and unzip (or run `git clone https://github.com/chivopic/podswipe.git`).
- Double-click **`PodSwipe.xcodeproj`** to open it in Xcode.

### 2. Sign With Your Free Apple ID
1. Click the blue **`PodSwipe`** project icon at the top of the left sidebar.
2. Select **`PodSwipe`** under `TARGETS` → open the **`Signing & Capabilities`** tab.
3. Next to **`Team`**, click `Add Account...`, sign in with any personal Apple ID, and select your `(Personal Team)`.
4. If **`Bundle Identifier`** shows a red warning, change `com.podswipe.app` to something unique (e.g. `com.yourname.podswipe`).

### 3. Build & Install to Your iPhone
1. Plug in your iPhone and unlock it (tap **Trust** if prompted).
2. **Important**: Click the device selector at the top center of Xcode (it may default to a Simulator like `iPhone ...`) and switch it to **your physical iPhone**.
3. Click the **`▶`** Run button (or press `⌘ + R`).
   - If macOS asks **`codesign wants to access your keychain`**: enter your **Mac login password** (not your Apple ID password) and click **Always Allow**.
   - First time sideloading? Enable **Settings → Privacy & Security → Developer Mode** on your iPhone (requires one quick reboot), then press **`▶`** again.
   - If iOS says the developer certificate is untrusted: go to **Settings → General → VPN & Device Management**, tap your account, and tap **Trust**.

### 4. Unplug & Enjoy!
Once installed, **unplug your cable**—PodSwipe runs completely standalone on your iPhone. Open **Discover**, search your favorite podcast, put on your AirPods, and swipe away!

> 💡 Free personal Apple ID signatures last **7 days**. When it expires, simply reconnect to Xcode and press `⌘ + R` to renew in seconds—your subscriptions and playback positions stay intact.

---

## Roadmap

See [SPEC.md](./SPEC.md) for the full design specification.

- [x] **Phase 1 — Hardware Core MVP**: Pure Swift gesture state machine, lock-screen background rebound, AirPods route filtering, synthesized chimes, offline segmented test track, live diagnostics chart.
- [x] **Phase 2 — Daily Podcast Player**: Apple Podcasts search & link-to-RSS, full RSS 2.0 XML parser, Xiaoyuzhou episode & show import, persistent library, resume position, playback speed (`0.8x–2.5x`), clickable Shownotes timestamps, clipboard auto-detect banner.
- [ ] **Phase 3 — Power Features**: Offline episode downloads, iOS Share Extension, `AppIntents` (Action Button / Shortcuts), sleep timer, OPML import/export.

---

## FAQ

**Why isn't PodSwipe on the App Store?**  
App Store Review Guideline 2.5.9 prohibits repurposing system volume controls. Keeping PodSwipe open-source and zero-dependency lets you build and install it directly on your own iPhone.

**Which headphones are supported?**  
Any AirPods with capacitive stem volume swipe (AirPods Pro 2 / AirPods Pro 3) work out of the box. You can also switch **Settings → Route Filter** to *Any Bluetooth* or *All Outputs* to use other Bluetooth headphones or iPhone's physical volume buttons.

**Running Unit Tests**
```bash
xcodebuild test \
  -project PodSwipe.xcodeproj \
  -scheme PodSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```
