<div align="center">

# 🎧 PodSwipe

**Swipe your AirPods stem. Skip the ads. Stay in the flow.**  
**戴上 AirPods，轻滑耳机柄，盲操精准控播客进度。**

[![Platform](https://img.shields.io/badge/Platform-iOS%2017%2B-000000?logo=apple&logoColor=white)](https://github.com/chivopic/podswipe)
[![Swift](https://img.shields.io/badge/Swift-Native%20SwiftUI-F05138?logo=swift&logoColor=white)](https://github.com/chivopic/podswipe)
[![Dependencies](https://img.shields.io/badge/Dependencies-Zero-2ea44f)](https://github.com/chivopic/podswipe)
[![Tests](https://img.shields.io/badge/Unit%20Tests-20%20Passed-brightgreen)](./PodSwipeTests)
[![AirPods](https://img.shields.io/badge/Verified-AirPods%20Pro%203-1f6feb)](https://github.com/chivopic/podswipe)

</div>

---

## 为什么做 PodSwipe？

听播客时，最打断沉浸感的瞬间莫过于：**口播广告来了，或者刚错过一句金句**，却不得不掏出手机点亮屏幕拖进度条——或者在耳机柄上笨拙地按两下、三下。

AirPods Pro 的电容滑动手势顺滑得像魔法，但苹果把它死死锁在了「调节音量」上，商业播客 App 也受限于 App Store 2.5.9 审核条款不敢触碰。

**PodSwipe** 是一款纯原生、零第三方依赖、专为个人自签打造的 iOS 播客播放器：它把 AirPods 耳机柄变成你的**专属物理进度条**——不用掏手机、不用解锁屏幕，轻滑一下，精准快进 / 快退。

---

## 核心体验

| 特性 | 体验细节 |
| :--- | :--- |
| **🎯 耳机柄滑动控进度** | 默认每次上下滑精准 **±15s**（亦可在设置页切换多档连续加速 `15s → 30s → 60s → 120s` 与反向立即归零）。 |
| **🔊 暂停自动解锁音量** | 播放时滑耳机柄控进度；**单击耳机柄暂停**即刻恢复原装调系统音量，恢复播放时自动将新音量锁定为基准。 |
| **🔒 锁屏后台零漂移** | 针对 AirPods Pro 3 的 `5%` 步进深度调优，`[20%, 80%]` 安全区防边界死锁 + 40ms 滑块同步回弹 + 250ms 防自触发抑制窗，真机连滑 30+ 次 **0 超时、0 漂移**。 |
| **🎵 盲操轻提示音** | 纯代码内存合成无爆音短提示音——上滑升调、下滑降调，不看屏幕也能瞬间确认生效。 |
| **🎙️ 全音源播客体验** | 内置 **Apple Podcasts 站内搜索**、完整 **RSS 2.0 / iTunes XML** 解析、**小宇宙单集 & 节目主页多集导入**（自动注入 `xyzcdn.net` Referer 防 403）。 |
| **📚 日常主力功能齐全** | 本地订阅库、自动断点续播、`0.8x ~ 2.5x` 倍速、**Shownotes 时间戳点击直跳**、切回前台剪贴板自动识别导入横幅。 |
| **📈 真机实时诊断面板** | 内置实时音量折线图、安全区间带、蓝牙路由状态、事件日志与离线 10 分钟分节测试音轨，方便调校自己的专属手感。 |

---

## 工作原理

PodSwipe 不需要越狱，通过 **「后台音频会话 + `AVAudioSession.outputVolume` KVO + 持久挂载隐藏 `MPVolumeView` 静默回弹」** 将系统音量变成一根“带隐形弹簧的摇杆”：

```mermaid
flowchart LR
    A["AirPods 耳机柄上滑<br/>系统音量 +5%"] --> B["AVAudioSession.outputVolume<br/>KVO 捕获变化"]
    B --> C{"SwipeGestureStateMachine<br/>处于抑制窗内？"}
    C -- "是（自身回弹）" --> D["静默忽略<br/>防止自触发死循环"]
    C -- "否（用户手势）" --> E["AVPlayer 跳转 ±15s<br/>+ 播放升/降调提示音"]
    E --> F["延迟 40ms 触发隐藏 MPVolumeView<br/>静默弹回基准音量"]
    F --> G["开启 250ms 抑制窗<br/>等待回弹到位"]
```

---

## 3 分钟装到你的 iPhone（免费 Apple ID 即可）

> 无需付费开发者账号，无需越狱，只需一台装有 Xcode 的 Mac。

1. **克隆并打开工程**
   ```bash
   git clone https://github.com/chivopic/podswipe.git
   open podswipe/PodSwipe.xcodeproj
   ```
2. **配置个人签名**
   - 在 Xcode 左侧点击最顶部蓝色 **PodSwipe** 工程图标 → `TARGETS` 选 **PodSwipe** → **Signing & Capabilities**。
   - **Team** 处登录并选择你的个人 Apple ID（`Personal Team`）。
   - 若提示 `com.podswipe.app` 已被占用，将 **Bundle Identifier** 改为任意唯一标识（如 `com.yourname.podswipe`）。
3. **连接 iPhone 编译装机**
   - 用数据线连接 iPhone 并解锁，在 Xcode 顶部设备栏选择你的真机，按 `⌘ + R` 运行。
   - 首次装自签 App 需在 iPhone 上开启 **设置 → 隐私与安全性 → 开发者模式**，并在 **设置 → 通用 → VPN 与设备管理** 中信任你的开发者证书。
4. **戴上 AirPods 开听**
   - 打开 **PodSwipe**，前往 **「发现」** 搜索你喜欢的播客，或直接从小宇宙 / Apple Podcasts 复制链接切回 App 一键导入！

> 💡 免费个人 Apple ID 签名有效期为 7 天，到期前连接 Mac 按一次 `⌘ + R` 即可无损续签，订阅库与播放进度全部保留。

---

## 项目结构

```text
PodSwipe/
├── App/          # 应用入口、前台剪贴板检测、UserDefaults 配置持久化
├── Models/       # PodcastShow / PodcastEpisode / GestureConfig / 诊断采样模型
├── Core/
│   ├── Gesture/  # SwipeGestureStateMachine（纯 Swift 状态机）+ VolumeInterceptor
│   ├── Audio/    # PodcastPlayerManager / AirPodsRouteMonitor / 提示音合成 / 测试音轨
│   ├── Parser/   # ApplePodcastsService / RSSFeedParser / EpisodeLinkParser / 时间戳解析
│   └── Storage/  # PodcastLibraryStore（本地订阅库 & 断点续播持久化）
└── Views/        # 播放 / 订阅库 / 发现 / 节目详情 / Shownotes / 真机诊断 / 手势设置
PodSwipeTests/    # 20 项 XCTest 单元测试（状态机、RSS、小宇宙、时间戳、持久化）
```

### 运行单元测试

```bash
xcodebuild test \
  -project PodSwipe.xcodeproj \
  -scheme PodSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

---

## Roadmap

详细技术设计与防坑记录见 [SPEC.md](./SPEC.md)。

- [x] **Phase 1 — 真机核心验证 MVP**：防自触发状态机、隐藏 `MPVolumeView` 静默回弹、AirPods 路由过滤、盲操提示音、离线测试音轨、真机实时诊断面板。
- [x] **Phase 2 — 日常播客可用版**：Apple Podcasts 站内搜索与链接转 RSS、完整 RSS 2.0 XML 解析、小宇宙节目主页多集导入、本地订阅库、断点续播、倍速播放、Shownotes 时间戳点击跳转、剪贴板自动识别横幅。
- [ ] **Phase 3 — 体验增强**：单集离线下载缓存、iOS 系统分享菜单（Share Extension）、`AppIntents`（操作按钮 / 快捷指令）、睡眠定时、OPML 批量导入导出。

---

## FAQ

**Q：为什么不上架 App Store？**  
A：App Store 审核指南 2.5.9 明确禁止 App 改变系统音量控件的默认用途。PodSwipe 定位为开源、透明、零依赖的个人自签工具，把控制权交还给用户自己。

**Q：支持哪些 AirPods 型号？**  
A：支持所有具备耳机柄滑动调音量功能的型号（AirPods Pro 2 / AirPods Pro 3 等）；在「设置 → 蓝牙路由过滤」中也可开启「任意蓝牙音频」或「所有输出（调试）」模式，用普通蓝牙耳机或手机侧边音量键也能体验。
