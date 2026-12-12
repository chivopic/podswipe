import AVFoundation
import Foundation
import MediaPlayer
import Observation
import UIKit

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
    let libraryStore: PodcastLibraryStore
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
    private(set) var pendingClipboardLink: DetectedClipboardLink?
    private(set) var lastImportedShow: PodcastShow?

    @ObservationIgnored private nonisolated let player = AVPlayer()
    @ObservationIgnored private let feedbackSynth = SeekFeedbackSynthesizer()
    @ObservationIgnored private let linkParser = EpisodeLinkParser()
    @ObservationIgnored private let rssParser = RSSFeedParser()
    @ObservationIgnored private let applePodcastsService = ApplePodcastsService()

    @ObservationIgnored private nonisolated(unsafe) var timeObserver: Any?
    @ObservationIgnored private nonisolated(unsafe) var itemStatusObservation: NSKeyValueObservation?
    @ObservationIgnored private nonisolated(unsafe) var endObserver: NSObjectProtocol?
    @ObservationIgnored private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var seekBannerClearTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var currentArtworkImage: UIImage?
    @ObservationIgnored private var pendingInitialSeek: TimeInterval?
    @ObservationIgnored private var lastPersistedSecond: Int = -1
    @ObservationIgnored private var lastCheckedClipboardText: String?

    private let maxLogEntries = 150

    init(
        settings: AppSettings? = nil,
        libraryStore: PodcastLibraryStore? = nil,
        routeMonitor: AirPodsRouteMonitor? = nil,
        volumeInterceptor: VolumeInterceptor? = nil
    ) {
        let resolvedSettings = settings ?? AppSettings()
        self.settings = resolvedSettings
        self.libraryStore = libraryStore ?? PodcastLibraryStore()
        self.routeMonitor = routeMonitor ?? AirPodsRouteMonitor()
        self.volumeInterceptor = volumeInterceptor ?? VolumeInterceptor(config: resolvedSettings.gestureConfig)

        configureAudioSession()
        configureRemoteCommands()
        wireCallbacks()
        attachPeriodicTimeObserver()
        player.volume = resolvedSettings.softwareVolume
        if let lastEpisode = self.libraryStore.recentEpisodes.first {
            load(episode: lastEpisode, autoPlay: false)
        }
        refreshInterceptionState()
    }

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        itemStatusObservation?.invalidate()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
    }

    // MARK: - Playback & Import Sources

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

    @discardableResult
    func loadFromPastedInput(_ input: String, autoPlay: Bool = true) async -> ResolvedLinkContent? {
        isLoading = true
        errorMessage = nil
        appendLog(.parser, "开始解析粘贴内容…")
        defer { isLoading = false }

        do {
            let content = try await linkParser.resolveContent(input: input)
            switch content {
            case .episode(let episode):
                appendLog(.parser, "解析单集成功：\(episode.title)")
                load(episode: episode, autoPlay: autoPlay)
            case .show(let show):
                libraryStore.subscribe(show)
                lastImportedShow = show
                appendLog(.parser, "已导入播客节目：\(show.title)（共 \(show.episodes.count) 集）")
                if let latest = show.episodes.first, autoPlay {
                    load(episode: latest, autoPlay: true)
                }
            }
            return content
        } catch {
            errorMessage = error.localizedDescription
            appendLog(.parser, "解析失败：\(error.localizedDescription)")
            return nil
        }
    }

    func fetchShowFromAppleResult(_ result: ApplePodcastSearchResult) async throws -> PodcastShow {
        if let feedURL = result.resolvedFeedURL {
            do {
                var show = try await rssParser.fetchAndParse(feedURL: feedURL)
                show.sourceType = .applePodcasts
                show.applePodcastID = result.collectionId
                if show.artworkURL == nil {
                    show.artworkURL = result.resolvedArtworkURL
                }
                if show.author.isEmpty {
                    show.author = result.artistName
                }
                return show
            } catch {
                appendLog(.parser, "RSS 拉取受限（\(error.localizedDescription)），自动切换 Apple Podcasts 官方单集源")
            }
        }
        return try await applePodcastsService.fetchShowEpisodes(
            podcastID: result.collectionId,
            fallbackResult: result
        )
    }

    func refreshShow(_ show: PodcastShow) async throws -> PodcastShow {
        let refreshed: PodcastShow
        if let feedURL = show.feedURL {
            do {
                var parsed = try await rssParser.fetchAndParse(feedURL: feedURL, forceRefresh: true)
                parsed.sourceType = show.sourceType
                parsed.sourcePageURL = show.sourcePageURL
                parsed.applePodcastID = show.applePodcastID
                refreshed = parsed
            } catch {
                if let appleID = show.applePodcastID {
                    refreshed = try await applePodcastsService.fetchShowEpisodes(podcastID: appleID)
                } else {
                    throw error
                }
            }
        } else if let appleID = show.applePodcastID {
            refreshed = try await applePodcastsService.fetchShowEpisodes(podcastID: appleID)
        } else if let pageURL = show.sourcePageURL,
                  EpisodeLinkParser.isXiaoyuzhouPodcastURL(pageURL) {
            let content = try await linkParser.resolveContent(input: pageURL.absoluteString)
            guard case .show(let parsed) = content else {
                throw EpisodeParseError.audioNotFound
            }
            refreshed = parsed
        } else {
            return show
        }

        var merged = show
        merged.title = refreshed.title
        merged.author = refreshed.author.isEmpty ? show.author : refreshed.author
        merged.summary = refreshed.summary.isEmpty ? show.summary : refreshed.summary
        merged.artworkURL = refreshed.artworkURL ?? show.artworkURL
        merged.applePodcastID = refreshed.applePodcastID ?? show.applePodcastID
        merged.episodes = refreshed.episodes
        merged.lastRefreshedAt = Date()
        libraryStore.updateShow(merged)
        appendLog(.parser, "已刷新订阅：\(merged.title)（\(merged.episodes.count) 集）")
        return merged
    }

    func load(episode: PodcastEpisode, autoPlay: Bool = true) {
        persistCurrentPositionIfNeeded()

        let savedPos = libraryStore.savedPosition(for: episode.audioURL)
        let startPosition = savedPos > 0 ? savedPos : episode.lastPosition

        var enriched = episode
        enriched.lastPosition = startPosition
        currentEpisode = enriched
        errorMessage = nil
        currentTime = startPosition
        duration = episode.duration
        lastPersistedSecond = Int(startPosition)

        libraryStore.recordPlayedEpisode(enriched)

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
        itemStatusObservation?.invalidate()
        pendingInitialSeek = startPosition > 0 ? startPosition : nil

        if startPosition > 0 {
            appendLog(.player, "断点续播：准备从 \(Int(startPosition))s 继续")
            itemStatusObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] observedItem, _ in
                guard observedItem.status == .readyToPlay else { return }
                Task { @MainActor [weak self] in
                    guard let self, let target = self.pendingInitialSeek else { return }
                    self.pendingInitialSeek = nil
                    self.itemStatusObservation?.invalidate()
                    self.itemStatusObservation = nil
                    let cmTime = CMTime(seconds: target, preferredTimescale: 600)
                    await self.player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
                    self.currentTime = target
                    if self.isPlaying {
                        self.player.rate = self.settings.playbackRate
                    }
                    self.updateNowPlayingInfo()
                    self.appendLog(.player, "断点续播已就位：\(Int(target))s")
                }
            }
        }

        player.replaceCurrentItem(with: item)
        player.volume = settings.softwareVolume

        // Immediately show fallback BrandArtwork on Lock Screen, then fetch remote cover if available.
        currentArtworkImage = UIImage(named: "BrandArtwork")
        artworkTask?.cancel()
        if let artworkURL = episode.artworkURL {
            artworkTask = Task { [weak self] in
                if let (data, _) = try? await URLSession.shared.data(from: artworkURL),
                   let image = UIImage(data: data) {
                    await MainActor.run { [weak self] in
                        guard let self, self.currentEpisode?.audioURL == episode.audioURL else { return }
                        self.currentArtworkImage = image
                        self.updateNowPlayingInfo()
                    }
                }
            }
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

    // MARK: - Clipboard Auto-Detection

    func checkClipboardForSupportedLink() {
        guard UIPasteboard.general.hasStrings,
              let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              text != lastCheckedClipboardText else {
            return
        }
        lastCheckedClipboardText = text
        if let detected = EpisodeLinkParser.detectRecognizableLink(in: text) {
            pendingClipboardLink = detected
            appendLog(.parser, "\(detected.label)：\(detected.url.absoluteString)")
        }
    }

    func dismissClipboardBanner() {
        pendingClipboardLink = nil
    }

    func importPendingClipboardLink() async {
        guard let detected = pendingClipboardLink else { return }
        pendingClipboardLink = nil
        _ = await loadFromPastedInput(detected.rawText, autoPlay: true)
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
        player.rate = settings.playbackRate
        isPlaying = true
        updateNowPlayingInfo()
        appendLog(.player, String(format: "开始播放（%.2gx）", settings.playbackRate))
        refreshInterceptionState()
    }

    func pause() {
        player.pause()
        isPlaying = false
        persistCurrentPositionIfNeeded(immediate: true)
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
        pendingInitialSeek = nil
        currentTime = clamped
        let targetTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: targetTime, toleranceBefore: .zero, toleranceAfter: .zero)
        persistCurrentPositionIfNeeded()
        updateNowPlayingInfo()
    }

    func setPlaybackRate(_ rate: Float) {
        let clamped = min(max(rate, 0.5), 3.0)
        settings.playbackRate = clamped
        if isPlaying {
            player.rate = clamped
        }
        updateNowPlayingInfo()
        appendLog(.player, String(format: "切换倍速：%.2gx", clamped))
    }

    func applySoftwareVolume(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        settings.softwareVolume = clamped
        player.volume = clamped
    }

    func syncSettings() {
        volumeInterceptor.updateConfig(settings.gestureConfig)
        player.volume = settings.softwareVolume
        if isPlaying {
            player.rate = settings.playbackRate
        }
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

    func persistCurrentPositionIfNeeded(immediate: Bool = false) {
        guard let episode = currentEpisode, pendingInitialSeek == nil else { return }
        libraryStore.savePosition(currentTime, duration: duration, for: episode.audioURL, immediate: immediate)
    }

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
                guard let self else { return }
                self.isPlaying = false
                if let ep = self.currentEpisode {
                    self.libraryStore.savePosition(self.duration, duration: self.duration, for: ep.audioURL)
                }
                self.refreshInterceptionState()
                self.appendLog(.player, "播放结束")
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
                    self.persistCurrentPositionIfNeeded()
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
        Task.detached(priority: .userInitiated) { [weak self] in
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(.playback, mode: .spokenAudio)
                try session.setActive(true)
            } catch {
                let message = error.localizedDescription
                await MainActor.run { [weak self] in
                    self?.appendLog(.player, "AVAudioSession 配置失败：\(message)")
                }
            }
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
                if self.pendingInitialSeek == nil, seconds.isFinite, seconds >= 0 {
                    self.currentTime = seconds
                    let wholeSec = Int(seconds)
                    if self.isPlaying && abs(wholeSec - self.lastPersistedSecond) >= 5 {
                        self.lastPersistedSecond = wholeSec
                        self.persistCurrentPositionIfNeeded()
                    }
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
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? settings.playbackRate : 0.0
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if let image = currentArtworkImage {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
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
