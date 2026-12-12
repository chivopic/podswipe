# PodSwipe — AirPods Pro 3 滑动控进度播客 App 规划

## 1. 项目定位与技术约束
- **平台**：iPhone (iOS 17+)，纯原生 SwiftUI + AVFoundation + MediaPlayer，**零第三方依赖**，Xcode 真机自签个人使用（因拦截系统音量不符合 App Store 2.5.9 审核条款，定位为个人自用）。
- **核心原理**：Apple 未开放 AirPods Pro 3 耳机柄滑动原始 API，采用「后台音频会话 + `AVAudioSession.outputVolume` KVO 监听 + 持久挂载隐藏 `MPVolumeView` 静默回弹」实现滑动控进度。
- **目标音源**：小宇宙（单集/节目分享链接）+ Apple Podcasts（站内搜索 + 链接转 RSS）+ 通用 RSS + 本地音频。

## 2. 核心交互规范
- **步进 + 连续滑动加速**：
  - 上滑快进 / 下滑快退，默认加速档位：`15s → 30s → 60s → 120s`（加速时间窗默认 `1.8s`，支持自定义及预设切换）。
  - **反向立即归零**：连滑快进过头时，下滑一下立刻重置回 1 档（`-15s`）精细回退。
- **正常调音量机制**：
  - **暂停自动解锁音量**（默认开启）：播放时上下滑控进度；单击耳机柄暂停后，上下滑正常调系统音量；恢复播放时自动将新音量钳位到 `[0.1875, 0.8125]` 作为新基准值。
  - 同时保留 App 内模式开关及软件音量微调滑块（`AVPlayer.volume`）。
- **盲操反馈**：纯代码内存合成轻提示音（上滑升调、下滑降调，连滑档位越高音调略升），可开关。
- **蓝牙路由过滤**：监听 `AVAudioSession.routeChangeNotification`，默认仅连接 AirPods 时接管（提供调试开关方便任意蓝牙设备或模拟器/外放测试）。

## 3. 关键工程防坑点
1. **防自触发死循环**：`MPVolumeView` 回弹音量也会触发 KVO，由纯 Swift 状态机（`SwipeGestureStateMachine`）统一处理回弹抑制窗（~250ms）、中间步进识别与超时降级，并配套完整单元测试。
2. **防后台回弹失效**：单一 `MPVolumeView` 持久挂载于主 `UIWindow`（`alpha = 0.01`、禁用交互，禁止设 `isHidden = true`）。
3. **0% / 100% 边界防死锁**：激活控进度模式时将基准音量钳位至安全区间 `[0.1875, 0.8125]`，保证上下滑始终能产生 `outputVolume` 变化。
4. **小宇宙防 403**：解析 `__NEXT_DATA__`（兜底 `og:audio`）拿到 `*.xyzcdn.net` 音频直链后，播放时在 `AVURLAsset` 中附带 `Referer: https://www.xiaoyuzhoufm.com/` 与移动端 Safari `User-Agent`。
5. **扩展性预留**：`PodcastEpisode` 预留 `sourceType`、`localAudioPath`、`lastPosition`、`shownotes`；业务与模型分层独立，后续可平滑扩展离线下载、Apple Podcasts 搜索和原生 Share Extension。

## 4. 分阶段开发计划

### Phase 1（当前阶段：真机核心验证 MVP）
- [x] `SwipeGestureStateMachine` 纯 Swift 状态机（边界钳位、回弹抑制、超时降级、连续加速、反向归零）
- [x] `VolumeInterceptor` + `AirPodsRouteMonitor` + `SeekFeedbackSynthesizer`（真机 KVO + 持久 `MPVolumeView` 回弹 + 盲操音效）
- [x] `PodcastPlayerManager`（后台 `AVPlayer` + 锁屏/灵动岛同步 + `xyzcdn.net` Referer 注入 + 暂停自动解锁音量）
- [x] 内置 10 分钟分节测试音轨（每 15s 变化和声提示，无网也能直观听出跳转效果）+ 粘贴音频直链 / 小宇宙单集分享文案直播
- [x] SwiftUI 播放页 + 手势参数设置页 + **真机实时诊断面板**（音量曲线、基准线、路由、日志、模拟器滑动按钮）
- [x] `PodSwipeTests` 单元测试覆盖状态机与链接解析

### Phase 2（日常播客可用版）
- [x] Apple Podcasts 站内搜索（`itunes.apple.com/search`）与链接转 RSS（`lookup`）
- [x] 完整 RSS 2.0 / iTunes XML 解析与小宇宙节目主页多集列表导入
- [x] 播客订阅库持久化、断点续播、倍速、Shownotes 时间戳点击跳转
- [x] 切回 App 时剪贴板自动识别小宇宙 / Apple Podcasts 分享链接横幅

### Phase 3（体验增强）
- [ ] 单集离线缓存下载与磁盘管理
- [ ] 原生 iOS Share Extension（系统分享菜单一键发送到 PodSwipe）
- [ ] iOS `AppIntents`（快捷指令 / iPhone 操作按钮一键切换控进度模式）
- [ ] OPML 批量导入导出、睡眠定时、Apple Watch 快捷同步
