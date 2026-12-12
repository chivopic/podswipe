# PodSwipe

面向 iPhone（iOS 17+）的个人自用播客播放器：通过「后台音频会话 + `AVAudioSession.outputVolume` KVO + 持久隐藏 `MPVolumeView` 静默回弹」，让 **AirPods Pro 3 耳机柄上下滑动**直接控制播客播放进度。

详细架构与分阶段规划见 [SPEC.md](./SPEC.md)。

## 已完成能力（Phase 1 + Phase 2）

- **AirPods Pro 3 滑动控进度**：默认每次滑动 `±15s`（对齐 5% 硬件步进，安全区 `[20%, 80%]`，零漂移静默回弹，可选多档连续加速与反向归零）。
- **暂停自动解锁音量**：播放时滑动耳机柄控进度；单击耳机柄暂停后正常调节系统音量，恢复播放时自动接管新基准音量。
- **盲操提示音 & 路由过滤**：纯内存合成升/降调提示音，默认仅连接 AirPods 生效（支持调试模式）。
- **Apple Podcasts 站内搜索 & RSS 订阅**：直接搜索播客、或粘贴 Apple Podcasts / 通用 RSS / 小宇宙节目主页链接导入多集列表并订阅。
- **订阅库、断点续播、倍速 & Shownotes 时间戳**：本地持久化订阅与播放进度，支持 `0.8x ~ 2.5x` 倍速，点击 Shownotes 内 `mm:ss` / `hh:mm:ss` 时间戳直接跳转。
- **剪贴板自动识别横幅**：切回 App 前台时自动检测小宇宙、Apple Podcasts、RSS 或直链，顶部弹窗一键导入。
- **内置 10 分钟测试音轨 + 真机实时诊断面板**：离线校准手感，实时观察音量曲线与回弹日志。

## 真机运行方式

1. 使用 Xcode 打开 `PodSwipe.xcodeproj`。
2. 在 `PodSwipe` Target 的 **Signing & Capabilities** 中选择你的个人 Apple ID Team（如需修改 Bundle ID 可改为唯一标识）。
3. 连接 iPhone 选择真机运行，戴上 AirPods Pro 3，点击「加载内置 10 分钟分节测试音轨」即可实测滑动控进度手感。

## 运行单元测试

```bash
xcodebuild test \
  -project PodSwipe.xcodeproj \
  -scheme PodSwipe \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```
