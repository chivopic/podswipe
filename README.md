# PodSwipe

面向 iPhone（iOS 17+）的个人自用播客播放器：通过「后台音频会话 + `AVAudioSession.outputVolume` KVO + 持久隐藏 `MPVolumeView` 静默回弹」，让 **AirPods Pro 3 耳机柄上下滑动**直接控制播客播放进度。

详细架构与分阶段规划见 [SPEC.md](./SPEC.md)。

## Phase 1 核心能力

- **连续滑动加速 & 反向立即归零**：默认 `15s → 30s → 60s → 120s`（1.8s 加速窗），滑过头时反向滑一下立即回到 `-15s` 精细微调。
- **暂停自动解锁音量**：播放时滑动耳机柄控进度；单击耳机柄暂停后正常调节系统音量，恢复播放时自动将新音量钳位至安全区间 `[18.75%, 81.25%]`。
- **防自触发状态机**：`SwipeGestureStateMachine` 统一处理回弹抑制窗、中间步进识别与超时降级，零第三方依赖。
- **盲操提示音 & 路由过滤**：纯内存合成升/降调提示音（随连滑档位微升音高），默认仅连接 AirPods 生效（设置页可切调试模式）。
- **内置 10 分钟测试音轨 + 小宇宙/直链直播**：离线可测跳转手感，支持粘贴音频直链与小宇宙单集分享文案（自动注入 `xyzcdn.net` Referer 防 403）。
- **真机实时诊断面板**：实时音量曲线、基准线、安全区间带、音频路由状态、事件日志与模拟滑动按钮。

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
