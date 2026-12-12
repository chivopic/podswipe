import AVFoundation
import Foundation
import MediaPlayer
import Observation

enum InterceptionStatus: Equatable {
    case active
    case pausedVolumeUnlocked
    case routeNotMatched(currentOutput: String)
    case disabledByUser

    var badgeText: String {
        switch self {
        case .active:
            return "滑动控进度已激活"
        case .pausedVolumeUnlocked:
            return "已暂停 · 音量已解锁"
        case .routeNotMatched(let output):
            return "等待 AirPods（当前：\(output)）"
        case .disabledByUser:
            return "滑动控进度已关闭"
        }
    }

    var isActive: Bool {
        self == .active
    }
}

@MainActor
@Observable
final class PodcastPlayerManager {
    let settings: AppSettings
    let routeMonitor: AirPodsRouteMonitor
    let volumeInterceptor: VolumeInterceptor

    private(set) var currentEpisode: PodcastEpisode?
    private(set) var isPlaying: Bool = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?
    private(set) var recentSeekAction: SwipeSeekAction?
    private(set) var interceptionStatus: InterceptionStatus = .disabledByUser
    private(set) var diagnosticLogs: [DiagnosticLogEntry] = []

    @ObservationIgnored private nonisolated(unsafe) let player = AVPlayer()
    @ObservationIgnored private let feedbackSynth = SeekFeedbackSynthesizer()
    @ObservationIgnored private let linkParser = EpisodeLinkParser()

    @ObservationIgnored private nonisolated(unsafe) var timeObserver: Any?
    @ObservationIgnored private nonisolated(unsafe) var endObserver: NSObjectProtocol?
    @ObservationIgnored private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var seekBannerClearTask: Task<Void, Never>?

    private let maxLogEntries = 150

    init(
        settings: AppSettings? = nil,
        routeMonitor: AirPodsRouteMonitor? = nil,
        volumeInterceptor: VolumeInterceptor? = nil
    ) {
        let resolvedSettings = settings ?? AppSettings()
        self.settings = resolvedSettings
        self.routeMonitor = routeMonitor ?? AirPodsRouteMonitor()
        self.volumeInterceptor = volumeInterceptor ?? VolumeInterceptor(config: resolvedSettings.gestureConfig)

        configureAudioSession()
        configureRemoteCommands()
        wireCallbacks()
        attachPeriodicTimeObserver()
        player.volume = resolvedSettings.softwareVolume
        refreshInterceptionState()
    }

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
    }

    // MARK: - Playback Sources

    func loadBuiltInTestTrack(autoPlay: Bool = true) async {
        isLoading = true
        errorMessage = nil
        appendLog(.player, "正在准备内置 10 分钟分节测试音轨…")
        do {
            let episode = try await TestAudioGenerator.ensureTestTrackEpisode()
            load(episode: episode, autoPlay: autoPlay)
        } catch {
            errorMessage = "生成测试音轨失败：\(error.localizedDescription)"
            appendLog(.player, errorMessage ?? "生成测试音轨失败")
        }
        isLoading = false
    }

    func loadFromPastedInput(_ input: String, autoPlay: Bool = true) async {
        isLoading = true
        errorMessage = nil
        appendLog(.parser, "开始解析粘贴内容…")
        do {
            let episode = try await linkParser.resolve(input: input)
            appendLog(.parser, "解析成功：\(episode.title)（来源：\(episode.sourceType.rawValue)）")
            load(episode: episode, autoPlay: autoPlay)
        } catch {
            errorMessage = error.localizedDescription
            appendLog(.parser, "解析失败：\(error.localizedDescription)")
        }
        isLoading = false
    }

    func load(episode: PodcastEpisode, autoPlay: Bool = true) {
        currentEpisode = episode
        errorMessage = nil
        currentTime = episode.lastPosition
        duration = episode.duration

        let asset: AVURLAsset
        if episode.requiresXiaoyuzhouHeaders {
            let headers = [
                "Referer": EpisodeLinkParser.xiaoyuzhouReferer,
                "User-Agent": EpisodeLinkParser.mobileSafariUserAgent
            ]
            asset = AVURLAsset(url: episode.audioURL, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
            appendLog(.player, "已为小宇宙 CDN 注入 Referer 与移动端 UA")
        } else {
            asset = AVURLAsset(url: episode.audioURL)
        }

        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        player.volume = settings.softwareVolume

        if episode.lastPosition > 0 {
            let cmTime = CMTime(seconds: episode.lastPosition, preferredTimescale: 600)
            player.seek(to: cmTime)
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            if let loadedDuration = try? await asset.load(.duration) {
                let seconds = CMTimeGetSeconds(loadedDuration)
                if seconds.isFinite && seconds > 0 {
                    self.duration = seconds
                    self.updateNowPlayingInfo()
                }
            }
        }

        updateNowPlayingInfo()
        appendLog(.player, "已加载：\(episode.title)")

        if autoPlay {
            play()
        } else {
            refreshInterceptionState()
        }
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard currentEpisode != nil else { return }
        if duration > 0 && currentTime >= duration - 0.5 {
            seek(to: 0)
        }
        activateAudioSession()
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
        appendLog(.player, "开始播放")
        refreshInterceptionState()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
        appendLog(.player, "已暂停")
        refreshInterceptionState()
    }

    func seek(by deltaSeconds: TimeInterval) {
        let target = clampedSeekTarget(currentTime + deltaSeconds)
        seek(to: target)
    }

    func seek(to seconds: TimeInterval) {
        let clamped = clampedSeekTarget(seconds)
        currentTime = clamped
        let targetTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: targetTime, toleranceBefore: .zero, toleranceAfter: .zero)
        updateNowPlayingInfo()
    }

    func applySoftwareVolume(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        settings.softwareVolume = clamped
        player.volume = clamped
    }

    func syncSettings() {
        volumeInterceptor.updateConfig(settings.gestureConfig)
        player.volume = settings.softwareVolume
        refreshInterceptionState()
    }

    func previewFeedbackSound(direction: SwipeDirection, tierIndex: Int = 0) {
        feedbackSynth.playFeedback(direction: direction, tierIndex: tierIndex)
    }

    func clearDiagnosticLogs() {
        diagnosticLogs.removeAll()
    }

    func attachVolumeViewIfNeeded() {
        volumeInterceptor.attachVolumeViewIfNeeded()
    }

    // MARK: - Interception Lifecycle

    func refreshInterceptionState() {
        volumeInterceptor.updateConfig(settings.gestureConfig)

        guard settings.isSwipeSeekEnabled else {
            interceptionStatus = .disabledByUser
            volumeInterceptor.deactivate(reason: "用户关闭开关")
            return
        }

        guard routeMonitor.isMatching(mode: settings.routeFilterMode) else {
            interceptionStatus = .routeNotMatched(currentOutput: routeMonitor.outputName)
            volumeInterceptor.deactivate(reason: "路由不匹配：\(routeMonitor.outputName)")
            return
        }

        if !isPlaying && settings.unlockVolumeWhenPaused {
            interceptionStatus = .pausedVolumeUnlocked
            volumeInterceptor.deactivate(reason: "暂停自动解锁音量")
            return
        }

        interceptionStatus = .active
        if !volumeInterceptor.isActive {
            volumeInterceptor.activate()
        }
    }

    // MARK: - Private Setup

    private func wireCallbacks() {
        volumeInterceptor.onSeekAction = { [weak self] action in
            self?.handleSwipeSeek(action)
        }
        volumeInterceptor.onDiagnosticLog = { [weak self] category, message in
            self?.appendLog(category, message)
        }
        routeMonitor.onRouteChanged = { [weak self] in
            self?.refreshInterceptionState()
        }
        routeMonitor.onDiagnosticLog = { [weak self] category, message in
            self?.appendLog(category, message)
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isPlaying = false
                self?.refreshInterceptionState()
                self?.appendLog(.player, "播放结束")
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else {
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    self.isPlaying = false
                    self.refreshInterceptionState()
                    self.appendLog(.player, "音频会话被系统中断")
                case .ended:
                    if let rawOptions = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt {
                        let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                        if options.contains(.shouldResume) {
                            self.play()
                        }
                    }
                @unknown default:
                    break
                }
            }
        }
    }

    private func handleSwipeSeek(_ action: SwipeSeekAction) {
        seek(by: action.deltaSeconds)
        if settings.soundFeedbackEnabled {
            feedbackSynth.playFeedback(direction: action.direction, tierIndex: action.tierIndex)
        }

        recentSeekAction = action
        seekBannerClearTask?.cancel()
        seekBannerClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            self?.recentSeekAction = nil
        }
    }

    private func configureAudioSession() {
        activateAudioSession()
    }

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        } catch {
            appendLog(.player, "AVAudioSession 配置失败：\(error.localizedDescription)")
        }
    }

    private func configureRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.play() }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }

        commandCenter.skipForwardCommand.isEnabled = true
        commandCenter.skipForwardCommand.preferredIntervals = [15]
        commandCenter.skipForwardCommand.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor [weak self] in self?.seek(by: interval) }
            return .success
        }

        commandCenter.skipBackwardCommand.isEnabled = true
        commandCenter.skipBackwardCommand.preferredIntervals = [15]
        commandCenter.skipBackwardCommand.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor [weak self] in self?.seek(by: -interval) }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor [weak self] in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }

    private func attachPeriodicTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
            let seconds = CMTimeGetSeconds(cmTime)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if seconds.isFinite && seconds >= 0 {
                    self.currentTime = seconds
                }
                if let itemDuration = self.player.currentItem?.duration {
                    let dur = CMTimeGetSeconds(itemDuration)
                    if dur.isFinite && dur > 0 {
                        self.duration = dur
                    }
                }
            }
        }
    }

    private func updateNowPlayingInfo() {
        guard let episode = currentEpisode else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: episode.title,
            MPMediaItemPropertyArtist: episode.podcastName,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func clampedSeekTarget(_ target: TimeInterval) -> TimeInterval {
        if duration > 0 {
            return min(max(target, 0), duration)
        }
        return max(target, 0)
    }

    private func appendLog(_ category: DiagnosticLogEntry.Category, _ message: String) {
        let entry = DiagnosticLogEntry(timestamp: Date(), category: category, message: message)
        diagnosticLogs.insert(entry, at: 0)
        if diagnosticLogs.count > maxLogEntries {
            diagnosticLogs.removeLast(diagnosticLogs.count - maxLogEntries)
        }
    }
}
