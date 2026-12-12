<div align="center">

# 🎧 PodSwipe

**戴上 AirPods，轻滑耳机柄，盲操跳过播客广告。**  
*Swipe your AirPods stem. Skip the ads. Stay in the flow.*

[简体中文](./README.md) · [English](./README_EN.md)

[![Platform](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://github.com/chivopic/podswipe)
[![Swift](https://img.shields.io/badge/Swift-Pure%20Native-F05138?logo=swift&logoColor=white)](https://github.com/chivopic/podswipe)
[![Dependencies](https://img.shields.io/badge/Dependencies-Zero-2ea44f)](https://github.com/chivopic/podswipe)
[![Tests](https://img.shields.io/badge/Tests-20%20Passed-brightgreen)](./PodSwipeTests)
[![Verified](https://img.shields.io/badge/Verified-AirPods%20Pro%203-1f6feb)](https://github.com/chivopic/podswipe)

</div>

---

## 为什么做 PodSwipe？

听播客时最出戏的一瞬间：正走着路或洗着碗，口播广告突然来了（或者刚才那句金句没听清），却不得不掏出手机点亮屏幕拖进度条——或者笨拙地连按两三下耳机柄。

AirPods Pro 耳机柄的上下滑动顺滑得像魔法，但苹果把它锁死在了「调音量」上。

**PodSwipe** 是一个开源、免费、无需越狱的 iPhone 播客播放器：它把你的 AirPods 耳机柄变成一根**随时可用的物理进度条**——手机锁屏揣在兜里，手指在耳机柄上轻轻一滑，立刻精准快进或快退。

---

## 用起来什么体验？

- **🎯 轻滑精准控进度**：播放播客时，上滑耳机柄快进 **15 秒**，下滑快退 **15 秒**（习惯连滑加速的，也可以在设置里切换成 `15s → 30s → 60s → 120s`）。
- **🔊 想调音量？暂停一下就好**：单击耳机柄暂停，上下滑立刻恢复原装调系统音量；再单击继续播放，无缝切回控进度。
- **🔒 锁屏黑屏照样稳**：针对 AirPods Pro 3 真机实测调校，锁屏放兜里连滑几十下，音量稳稳不漂移、不乱跳。
- **🎵 轻巧的盲操提示音**：每次滑动成功，耳边都会轻轻响一声提示音（上滑升调、下滑降调），不用掏手机看屏幕。
- **🎙️ 不用登录账号，全网公开播客直接听**：
  - 内置 **Apple Podcasts 搜索**，输入节目名直接搜、直接订阅；
  - 支持 **小宇宙单集 / 节目主页链接**、**Apple Podcasts 链接**与任意 **RSS 订阅源**；
  - 从小宇宙或 Apple Podcasts 复制链接后切回 PodSwipe，顶部自动弹窗一键导入。
- **📚 日常主力功能齐全**：本地订阅库、自动记住上次听到哪一秒（断点续播）、`0.8x ~ 2.5x` 倍速播放、**Shownotes 时间戳点击直跳**。

---

## 大白话讲原理：它是怎么做到的？

你可以把 iPhone 的系统音量想象成一根**带隐形弹簧的摇杆**：

1. 你在听播客时**上滑一下耳机柄**，系统以为你想把音量调大一格。
2. PodSwipe 在后台立刻察觉到音量动了，马上让播客**快进 15 秒**，并轻轻响一声提示音。
3. 紧接着，PodSwipe 在背后**悄悄把音量弹回原来的位置**——所以你听到的音量不会变大，下次还能继续无限上下滑。
4. 当你**单击暂停**时，这根“隐形弹簧”会自动松开，让你正常调节系统音量。

<details>
<summary>👨‍💻 给开发者看的技术实现细节（点击展开）</summary>

```mermaid
flowchart LR
    A["AirPods 耳机柄上滑<br/>系统音量 +5%"] --> B["AVAudioSession.outputVolume<br/>KVO 捕获变化"]
    B --> C{"SwipeGestureStateMachine<br/>处于抑制窗内？"}
    C -- "是（自身回弹）" --> D["静默忽略<br/>防止自触发死循环"]
    C -- "否（用户手势）" --> E["AVPlayer 跳转 ±15s<br/>+ 内存合成提示音"]
    E --> F["延迟 40ms 触发隐藏 MPVolumeView<br/>静默弹回基准音量"]
    F --> G["开启 250ms 抑制窗<br/>等待回弹到位"]
```

- 纯原生 SwiftUI + AVFoundation + MediaPlayer，**零第三方依赖**。
- 安全区间默认钳位至 `[20%, 80%]`，对齐 AirPods Pro 3 的 `5%` 硬件步进，避免 `0%` / `100%` 边界死锁。
- 隐藏 `MPVolumeView` 持久挂载于主 `UIWindow`（`alpha = 0.01`，不设 `isHidden = true`），保证锁屏后台持续生效。
- 针对小宇宙 `*.xyzcdn.net` 音频自动注入 `Referer` 与移动端 Safari `User-Agent`。

</details>

---

## 3 分钟装到你的 iPhone（保姆级教程）

> 需要一台装有 **Xcode** 的 Mac 和一根数据线。**免费普通 Apple ID 就能装**，不需要花钱买开发者账号，也不需要越狱。

### 第 1 步：下载并打开项目
- 点页面右上角绿色 **`Code`** → **`Download ZIP`** 解压（或者终端执行 `git clone https://github.com/chivopic/podswipe.git`）。
- 双击打开文件夹里的 **`PodSwipe.xcodeproj`**。

### 第 2 步：选你自己的 Apple ID 签名
1. 点击 Xcode 左侧最顶部带蓝色图标的 **`PodSwipe`**。
2. 中间 `TARGETS` 选 **`PodSwipe`** → 点上方 **`Signing & Capabilities`**。
3. 在 **`Team`** 里点 `Add Account...`，登录任意地区的个人 Apple ID（不影响手机原本的 App Store 账号），然后选中带 `(Personal Team)` 的账号。
4. 如果下面 **`Bundle Identifier`** 报红提示被占用，把 `com.podswipe.app` 随便改个自己的名字（比如 `com.你的名字.podswipe`）。

### 第 3 步：连上 iPhone 点运行
1. 用数据线连上 iPhone 并解锁手机（若手机弹出「信任此电脑」点信任）。
2. **关键一步**：点 Xcode 窗口最上方正中间的设备名（默认可能是个模拟器 `iPhone ...`），把它切换成**你自己的真机 iPhone**。
3. 点左上角的 **`▶`**（播放按钮，或按 `⌘ + R`）开始安装。
   - 若电脑弹出 **`codesign 想要访问你的钥匙串`**：输入你 **Mac 电脑的开机密码**（不是 Apple ID 密码），然后点 **「始终允许」**。
   - 若提示手机未开启开发者模式：去 iPhone **设置 → 隐私与安全性 → 开发者模式** 打开并重启一次手机，再点一次 **`▶`**。
   - 若提示证书未受信任：去 iPhone **设置 → 通用 → VPN 与设备管理** → 点你的账号 → 点 **「信任」**。

### 第 4 步：拔掉数据线，戴上 AirPods 开听！
装好后**立刻可以拔掉数据线**，PodSwipe 已经独立装在你手机桌面上了。打开 App → 去 **「发现」** 搜一档你常听的播客，或者把小宇宙链接粘贴进来，戴上 AirPods 试试滑耳机柄吧！

> 💡 苹果规定免费个人账号签出来的 App 有效期为 **7 天**。到期打不开时，连一下 Mac 在 Xcode 按一次 `⌘ + R` 几秒钟就续好了，订阅记录和播放进度都在不会丢。

---

## 开发进度（Roadmap）

完整规划见 [SPEC.md](./SPEC.md)。

- [x] **Phase 1 — 真机核心验证**：防自触发手势状态机、锁屏后台静默回弹、AirPods 自动识别、盲操提示音、离线测试音轨、真机实时诊断面板。
- [x] **Phase 2 — 日常播客主力版**：Apple Podcasts 搜索、RSS 2.0 订阅、小宇宙单集 & 节目主页导入、本地订阅库、断点续播、倍速播放、Shownotes 时间戳点击直跳、剪贴板自动识别横幅。
- [ ] **Phase 3 — 进阶体验**：单集离线缓存下载、iOS 系统分享菜单（在小宇宙里点分享直接发送到 PodSwipe）、睡眠定时、OPML 批量导入、快捷指令 / 操作按钮。

---

## 常见问题

**为什么不上架 App Store？**  
苹果审核条款 2.5.9 不允许 App 改变系统音量的原本用途，所以商业播客软件都不敢做这个功能。PodSwipe 选择完全开源、零依赖，让你自己编译装进自己手机。

**除了 AirPods Pro 3，其他耳机能用吗？**  
所有带耳机柄滑动调音量的 AirPods（如 AirPods Pro 2 / 3）开箱即用；你也可以在 App 内 **「设置 → 蓝牙路由过滤」** 里切到「任意蓝牙音频」或「所有输出」，用其他蓝牙耳机或手机侧边音量键也能体验。

**开发者怎么跑单元测试？**
```bash
xcodebuild test \
  -project PodSwipe.xcodeproj \
  -scheme PodSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```
