import SwiftUI
import UIKit

struct PlayerView: View {
    @Bindable var playerManager: PodcastPlayerManager

    @State private var pasteInput: String = ""
    @State private var isScrubbing: Bool = false
    @State private var scrubValue: TimeInterval = 0
    @State private var showingShownotes: Bool = false
    @State private var showingQuickImport: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private let playbackRates: [Float] = [0.8, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5]

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackdrop()

                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, 20)
                        .padding(.top, 6)

                    Spacer(minLength: 12)

                    artworkHero
                        .overlay(alignment: .bottom) {
                            if let action = playerManager.recentSeekAction {
                                seekToast(action)
                                    .padding(.bottom, 14)
                                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                            }
                        }
                        .animation(.snappy(duration: 0.22), value: playerManager.recentSeekAction)

                    Spacer(minLength: 20)

                    VStack(spacing: 22) {
                        titleBlock
                        progressSection
                        transportDeck
                        volumeSliderRow
                        utilityBar
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingShownotes) {
                if let episode = playerManager.currentEpisode {
                    ShownotesSheetView(episode: episode) { targetSeconds in
                        playerManager.seek(to: targetSeconds)
                        if !playerManager.isPlaying {
                            playerManager.play()
                        }
                    }
                }
            }
            .sheet(isPresented: $showingQuickImport) {
                quickImportSheet
            }
        }
    }

    // MARK: - Minimal Top Bar

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                showingQuickImport = true
            } label: {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .liquidGlass(in: Circle(), interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("导入链接或测试音轨")

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(compactStatusLabel)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .liquidGlassCapsule()

            Spacer()

            Button {
                playerManager.settings.isSwipeSeekEnabled.toggle()
                playerManager.refreshInterceptionState()
            } label: {
                Image(systemName: playerManager.settings.isSwipeSeekEnabled ? "airpodspro" : "speaker.slash")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(playerManager.settings.isSwipeSeekEnabled ? Color.primary : Color.secondary)
                    .frame(width: 34, height: 34)
                    .liquidGlass(
                        in: Circle(),
                        interactive: true,
                        tint: playerManager.settings.isSwipeSeekEnabled ? statusColor.opacity(0.22) : nil
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playerManager.settings.isSwipeSeekEnabled ? "关闭滑动控进度" : "开启滑动控进度")
        }
    }

    // MARK: - Artwork Hero

    private var artworkHero: some View {
        let size: CGFloat = 286
        let corner: CGFloat = 22

        return Group {
            if let artworkURL = playerManager.currentEpisode?.artworkURL {
                AsyncImage(url: artworkURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        defaultArtworkView
                    }
                }
            } else {
                defaultArtworkView
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.primary.opacity(colorScheme == .dark ? 0.12 : 0.07), lineWidth: 0.5)
        )
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.45 : 0.14),
            radius: playerManager.isPlaying ? 30 : 14,
            y: playerManager.isPlaying ? 16 : 8
        )
        .scaleEffect(playerManager.isPlaying ? 1.0 : 0.90)
        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: playerManager.isPlaying)
    }

    private var defaultArtworkView: some View {
        Image("BrandArtwork")
            .resizable()
            .scaledToFill()
    }

    private func seekToast(_ action: SwipeSeekAction) -> some View {
        HStack(spacing: 6) {
            Image(systemName: action.direction == .forward ? "goforward" : "gobackward")
                .font(.caption.weight(.bold))
            Text(action.formattedDelta)
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .liquidGlassCapsule()
    }

    // MARK: - Title & Progress

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(playerManager.currentEpisode?.title ?? "未在播放")
                .font(.title3.weight(.semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(playerManager.currentEpisode?.podcastName ?? "前往「发现」搜索播客，或点击左上角 +")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let error = playerManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.top, 2)
            }
        }
    }

    private var progressSection: some View {
        let displayedTime = isScrubbing ? scrubValue : playerManager.currentTime
        let total = max(playerManager.duration, 1)

        return VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { min(displayedTime, total) },
                    set: { scrubValue = $0 }
                ),
                in: 0...total,
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing {
                        playerManager.seek(to: scrubValue)
                    }
                }
            )
            .tint(.primary)
            .disabled(playerManager.currentEpisode == nil)

            HStack {
                Text(formatTime(displayedTime))
                Spacer()
                Text("-\(formatTime(max(playerManager.duration - displayedTime, 0)))")
            }
            .font(.caption2.weight(.medium).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Transport Controls

    private var transportDeck: some View {
        HStack(spacing: 42) {
            Button {
                playerManager.seek(by: -15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .disabled(playerManager.currentEpisode == nil)
            .opacity(playerManager.currentEpisode == nil ? 0.35 : 1)

            Button {
                if playerManager.currentEpisode == nil {
                    Task { await playerManager.loadBuiltInTestTrack(autoPlay: true) }
                } else {
                    playerManager.togglePlayPause()
                }
            } label: {
                Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 72, height: 72)
                    .liquidGlass(in: Circle(), interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                playerManager.seek(by: 15)
            } label: {
                Image(systemName: "goforward.15")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .disabled(playerManager.currentEpisode == nil)
            .opacity(playerManager.currentEpisode == nil ? 0.35 : 1)
        }
    }

    // MARK: - Slim Apple Music-Style Volume Row

    private var volumeSliderRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Slider(
                value: Binding(
                    get: { Double(playerManager.settings.softwareVolume) },
                    set: { playerManager.applySoftwareVolume(Float($0)) }
                ),
                in: 0...1
            )
            .tint(.secondary)

            Image(systemName: "speaker.wave.3.fill")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Compact Liquid Glass Utility Bar

    private var utilityBar: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(playbackRates, id: \.self) { rate in
                    Button {
                        playerManager.setPlaybackRate(rate)
                    } label: {
                        HStack {
                            Text(String(format: "%.2gx", rate))
                            if abs(playerManager.settings.playbackRate - rate) < 0.01 {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text(String(format: "%.2gx", playerManager.settings.playbackRate))
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                showingShownotes = true
            } label: {
                Label("Shownotes", systemImage: "text.alignleft")
                    .font(.footnote.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
            .disabled(playerManager.currentEpisode == nil)
            .opacity(playerManager.currentEpisode == nil ? 0.4 : 1)
        }
    }

    // MARK: - Quick Import Sheet

    private var quickImportSheet: some View {
        NavigationStack {
            List {
                Section("粘贴链接直接播放或订阅") {
                    TextField("粘贴音频直链、RSS、Apple Podcasts 或小宇宙链接…", text: $pasteInput, axis: .vertical)
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack(spacing: 12) {
                        Button {
                            if let clip = UIPasteboard.general.string {
                                pasteInput = clip
                            }
                        } label: {
                            Label("读取剪贴板", systemImage: "doc.on.clipboard")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            let text = pasteInput
                            showingQuickImport = false
                            Task { _ = await playerManager.loadFromPastedInput(text, autoPlay: true) }
                        } label: {
                            Label("解析并播放", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(pasteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || playerManager.isLoading)
                    }
                }

                Section("离线校准") {
                    Button {
                        showingQuickImport = false
                        Task { await playerManager.loadBuiltInTestTrack(autoPlay: true) }
                    } label: {
                        Label("加载内置 10 分钟分节测试音轨", systemImage: "waveform")
                    }
                    .disabled(playerManager.isLoading)
                }
            }
            .navigationTitle("导入音源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { showingQuickImport = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Helpers

    private var compactStatusLabel: String {
        switch playerManager.interceptionStatus {
        case .active:
            return "\(playerManager.routeMonitor.outputName) · 控进度"
        case .pausedVolumeUnlocked:
            return "已暂停 · 音量已解锁"
        case .routeNotMatched:
            return playerManager.routeMonitor.outputName
        case .disabledByUser:
            return "控进度已关闭"
        }
    }

    private var statusColor: Color {
        switch playerManager.interceptionStatus {
        case .active: return .green
        case .pausedVolumeUnlocked: return .orange
        case .routeNotMatched: return .blue
        case .disabledByUser: return .gray
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }
}
