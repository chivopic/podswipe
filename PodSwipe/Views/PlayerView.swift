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

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        statusHeader
                        artworkHero
                        titleBlock
                        progressSection
                        transportDeck
                        utilityPills
                        volumeCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("PodSwipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingQuickImport = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("导入链接或加载测试音轨")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Toggle(
                        "控进度",
                        isOn: Binding(
                            get: { playerManager.settings.isSwipeSeekEnabled },
                            set: { newValue in
                                playerManager.settings.isSwipeSeekEnabled = newValue
                                playerManager.refreshInterceptionState()
                            }
                        )
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel("启用滑动控进度")
                }
            }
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

    // MARK: - Status Pill & Seek Toast

    private var statusHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: statusColor.opacity(0.6), radius: 4)

                Text(playerManager.interceptionStatus.badgeText)
                    .font(.footnote.weight(.medium))

                Spacer(minLength: 8)

                Label(playerManager.routeMonitor.outputName, systemImage: routeSymbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .liquidGlassCapsule(tint: statusColor.opacity(0.22))

            if let action = playerManager.recentSeekAction {
                HStack(spacing: 8) {
                    Image(systemName: action.direction == .forward ? "goforward" : "gobackward")
                        .font(.footnote.weight(.bold))
                    Text("\(action.direction.displayName) \(action.formattedDelta)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    if playerManager.settings.customSteps.count > 1 {
                        Text("· \(action.tierNumber)档")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .liquidGlassCapsule(tint: .accentColor.opacity(0.25))
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: playerManager.recentSeekAction)
    }

    // MARK: - Artwork Hero

    private var artworkHero: some View {
        ZStack {
            if let artworkURL = playerManager.currentEpisode?.artworkURL {
                AsyncImage(url: artworkURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        defaultArtworkView
                    }
                }
                .frame(width: 248, height: 248)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(.white.opacity(colorScheme == .dark ? 0.14 : 0.45), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.16), radius: 28, y: 16)
            } else {
                defaultArtworkView
                    .frame(width: 248, height: 248)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(.white.opacity(colorScheme == .dark ? 0.16 : 0.5), lineWidth: 0.75)
                    )
                    .shadow(color: .indigo.opacity(colorScheme == .dark ? 0.28 : 0.18), radius: 28, y: 14)
            }
        }
        .scaleEffect(playerManager.isPlaying ? 1.0 : 0.94)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: playerManager.isPlaying)
    }

    private var defaultArtworkView: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.11, green: 0.14, blue: 0.24), Color(red: 0.07, green: 0.09, blue: 0.15)]
                    : [Color(red: 0.22, green: 0.30, blue: 0.56), Color(red: 0.13, green: 0.18, blue: 0.34)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(.cyan.opacity(0.18))
                .frame(width: 150, height: 150)
                .blur(radius: 36)

            VStack(spacing: 14) {
                Image(systemName: "airpodspro")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(.white.opacity(0.95))

                Text(playerManager.currentEpisode == nil ? "点击左上角 + 导入播客" : "轻滑耳机柄控进度")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    // MARK: - Title & Progress

    private var titleBlock: some View {
        VStack(spacing: 6) {
            Text(playerManager.currentEpisode?.title ?? "未在播放")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Text(playerManager.currentEpisode?.podcastName ?? "前往「发现」搜索播客，或点击左上角 +")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(1)

            if let error = playerManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 8)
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

    // MARK: - Transport Deck (Liquid Glass)

    private var transportDeck: some View {
        HStack(spacing: 28) {
            Button {
                playerManager.seek(by: -15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.title2.weight(.medium))
                    .frame(width: 52, height: 52)
                    .liquidGlass(in: Circle(), interactive: true)
            }
            .buttonStyle(.plain)
            .disabled(playerManager.currentEpisode == nil)
            .opacity(playerManager.currentEpisode == nil ? 0.45 : 1)

            Button {
                if playerManager.currentEpisode == nil {
                    Task { await playerManager.loadBuiltInTestTrack(autoPlay: true) }
                } else {
                    playerManager.togglePlayPause()
                }
            } label: {
                Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .frame(width: 72, height: 72)
                    .liquidGlass(in: Circle(), interactive: true, tint: .accentColor.opacity(0.20))
            }
            .buttonStyle(.plain)

            Button {
                playerManager.seek(by: 15)
            } label: {
                Image(systemName: "goforward.15")
                    .font(.title2.weight(.medium))
                    .frame(width: 52, height: 52)
                    .liquidGlass(in: Circle(), interactive: true)
            }
            .buttonStyle(.plain)
            .disabled(playerManager.currentEpisode == nil)
            .opacity(playerManager.currentEpisode == nil ? 0.45 : 1)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Utility Pills (Speed / Shownotes / Test Track)

    private var utilityPills: some View {
        HStack(spacing: 10) {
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
                Label(
                    String(format: "%.2gx", playerManager.settings.playbackRate),
                    systemImage: "speedometer"
                )
                .font(.footnote.weight(.semibold).monospacedDigit())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                showingShownotes = true
            } label: {
                Label("Shownotes", systemImage: "text.alignleft")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
            .disabled(playerManager.currentEpisode == nil)
            .opacity(playerManager.currentEpisode == nil ? 0.45 : 1)

            Button {
                showingQuickImport = true
            } label: {
                Label("音源", systemImage: "link")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .liquidGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Software Volume Card

    private var volumeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("App 音量微调", systemImage: "speaker.wave.2")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((playerManager.settings.softwareVolume * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: Binding(
                    get: { Double(playerManager.settings.softwareVolume) },
                    set: { playerManager.applySoftwareVolume(Float($0)) }
                ),
                in: 0...1
            )
            .tint(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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

    private var statusColor: Color {
        switch playerManager.interceptionStatus {
        case .active: return .green
        case .pausedVolumeUnlocked: return .orange
        case .routeNotMatched: return .blue
        case .disabledByUser: return .gray
        }
    }

    private var routeSymbol: String {
        if playerManager.routeMonitor.isAirPodsConnected {
            return "airpodspro"
        } else if playerManager.routeMonitor.isBluetoothConnected {
            return "headphones"
        } else {
            return "speaker.wave.2"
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
