<p align="left">
  <img src="./PodSwipe/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="88" alt="PodSwipe App Icon" />
</p>

# PodSwipe

**为播客发烧友打造的原生 iOS 播放器——轻滑 AirPods 耳机柄，直接控制播放进度。**

[官网](https://podswipe.vercel.app) · [简体中文](./README.md) · [English](./README_EN.md)

[![Website](https://img.shields.io/badge/Website-podswipe.vercel.app-0071e3?logo=vercel&logoColor=white)](https://podswipe.vercel.app)
[![iOS 17+](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://github.com/chivopic/podswipe)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Zero%20Dependencies-F05138?logo=swift&logoColor=white)](https://github.com/chivopic/podswipe)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)

---

<p align="center">
  <img src="./docs/screenshots/01-player.png" width="22%" alt="播放页" />
  <img src="./docs/screenshots/02-library.png" width="22%" alt="订阅库" />
  <img src="./docs/screenshots/03-discover.png" width="22%" alt="发现页" />
  <img src="./docs/screenshots/04-diagnostics.png" width="22%" alt="真机诊断" />
</p>

## 简介

AirPods Pro 支持在耳机柄上滑动调节音量，但 iOS 未开放该手势的自定义能力。在听播客时，跳过广告或回听片段通常仍需掏出手机操作。

PodSwipe 使用原生 SwiftUI、AVFoundation 与 MediaPlayer 实现（零第三方依赖），在播放播客时将耳机柄滑动映射为快进 / 快退，暂停时自动恢复系统音量调节。无需越狱，通过 Xcode 免费个人账号签名即可安装到 iPhone 使用。

## 功能特性

- **耳机柄滑动控进度**：默认每次上滑快进 `15s`、下滑快退 `15s`；设置页支持切换多档连续加速（如 `15s → 30s → 60s → 120s`）与反向立即归零。
- **暂停自动解锁音量**：播放时滑动控进度；单击耳机柄暂停后恢复正常调节系统音量，恢复播放时自动以新音量作为基准。
- **锁屏后台可用**：支持后台音频与锁屏控制，已针对 AirPods Pro 3 的 `5%` 音量步进做回弹时序与防漂移调校。
- **轻提示音反馈**：滑动触发时播放升调（快进）或降调（快退）短提示音，可在设置中开关。
- **多音源支持**：
  - 内置 Apple Podcasts 搜索与链接转 RSS；
  - 支持通用 RSS 2.0 / iTunes XML 订阅；
  - 支持小宇宙单集分享文案与节目主页多集列表导入；
  - 切回 App 时自动识别剪贴板中的播客链接并提示导入。
- **日常播放功能**：本地订阅库、断点续播、`0.8x ~ 2.5x` 倍速播放、Shownotes 时间戳点击跳转、实时诊断面板与离线测试音轨。

## 实现原理

1. 播放中监听系统输出音量（`AVAudioSession.outputVolume`）的变化方向与幅度。
2. 检测到音量增加或减少时，驱动 `AVPlayer` 执行快进 / 快退，并播放短提示音。
3. 延迟 `40ms` 后通过主窗口中持久挂载的透明 `MPVolumeView`（`alpha = 0.01`）将系统音量静默恢复到基准值，同时开启 `250ms` 抑制窗忽略回弹自身产生的事件，避免循环触发。
4. 激活时将基准音量限制在 `[20%, 80%]` 区间内，避免在 `0%` 或 `100%` 边界处无法产生音量变化。

## 安装与运行

需要一台安装有 **Xcode** 的 Mac、一根数据线以及任意免费个人 Apple ID（无需付费开发者账号）。

1. **获取代码并打开工程**
   - 点击仓库右上角 `Code` → `Download ZIP` 解压（或执行 `git clone https://github.com/chivopic/podswipe.git`）。
   - 双击打开 `PodSwipe.xcodeproj`。

2. **配置签名**
   - 在 Xcode 左侧选中顶部蓝色 `PodSwipe` 工程 → `TARGETS` 选择 `PodSwipe` → 切换到 `Signing & Capabilities`。
   - 在 `Team` 中点击 `Add Account...` 登录个人 Apple ID，并选择对应的 `Personal Team`。
   - 若提示 `Bundle Identifier` 冲突，将 `com.podswipe.app` 修改为任意唯一标识（例如 `com.yourname.podswipe`）。

3. **安装到 iPhone**
   - 连接 iPhone 并解锁（首次连接需在手机上点击「信任此电脑」）。
   - 点击 Xcode 顶部工具栏中间的设备名称，将其从模拟器切换为你的 **真机 iPhone**。
   - 点击左上角 `▶`（或按 `⌘ + R`）编译安装：
     - 若弹出 `codesign` 钥匙串权限窗口，输入 **Mac 开机密码** 并点击「始终允许」。
     - 若提示未开启开发者模式，在 iPhone 打开 **设置 → 隐私与安全性 → 开发者模式** 并重启手机，随后重新运行。
     - 若启动时提示证书未受信任，在 iPhone 打开 **设置 → 通用 → VPN 与设备管理**，信任对应开发者证书即可。

安装完成后即可断开数据线独立使用。免费个人 Apple ID 签名有效期为 7 天，到期后重新连接 Xcode 按 `⌘ + R` 续签即可，本地订阅与播放进度不会丢失。

## 项目结构

```text
PodSwipe/
├── App/          # 应用入口、前台剪贴板检测、设置持久化
├── Models/       # 节目、单集、手势配置与诊断模型
├── Core/
│   ├── Gesture/  # SwipeGestureStateMachine 状态机、VolumeInterceptor 音量拦截
│   ├── Audio/    # 播放管理、蓝牙路由监听、提示音合成、离线测试音轨
│   ├── Parser/   # Apple Podcasts 搜索、RSS 解析、小宇宙解析、时间戳提取
│   └── Storage/  # 本地订阅库与断点续播存储
└── Views/        # 播放、订阅库、发现、节目详情、Shownotes、诊断、设置
PodSwipeTests/    # 20 项单元测试
```

运行单元测试：

```bash
xcodebuild test \
  -project PodSwipe.xcodeproj \
  -scheme PodSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## 开发进度

详细设计见 [SPEC.md](./SPEC.md)。

- [x] **Phase 1**：手势状态机、后台静默回弹、AirPods 路由过滤、盲操提示音、离线测试音轨、实时诊断面板
- [x] **Phase 2**：Apple Podcasts 搜索与转 RSS、RSS 2.0 解析、小宇宙多集导入、订阅库、断点续播、倍速、Shownotes 时间戳跳转、剪贴板自动识别
- [ ] **Phase 3**：单集离线缓存、系统 Share Extension、AppIntents（快捷指令 / 操作按钮）、睡眠定时、OPML 导入导出

## 常见问题

- **播放时按手机侧边音量键也会触发快进/快退吗？怎么调实际音量？**  
  会。iOS 未区分 AirPods 耳机柄滑动与手机音量键的系统音量变化事件，因此连着 AirPods 播放时两者均会触发控进度。需要调节实际音量时，可以：① 单击耳机柄暂停后直接调系统音量（默认开启「暂停自动解锁音量」）；② 使用播放页底部的「App 音量微调」滑块；③ 点击播放页右上角开关临时关闭控进度。
- **为什么不上架 App Store？**  
  App Store 审核指南 2.5.9 禁止修改系统音量控件的默认行为，因此本项目定位为开源自签个人工具。
- **支持哪些设备？**  
  支持 iOS 17+，开箱适配带滑动调音量功能的 AirPods（如 AirPods Pro 2 / 3）。在「设置 → 蓝牙路由过滤」中切换为「任意蓝牙音频」或「所有输出」后，也可用于其他蓝牙耳机或手机音量键。

## 开源协议

本项目基于 [MIT License](./LICENSE) 开源。
