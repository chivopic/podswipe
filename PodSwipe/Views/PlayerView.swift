import SwiftUI
import UIKit

struct PlayerView: View {
    @Bindable var playerManager: PodcastPlayerManager

    @State private var pasteInput: String = ""
    @State private var isScrubbing: Bool = false
    @State private var scrubValue: TimeInterval = 0
    @State private var showingShownotes: Bool = false

    private let playbackRates: [Float] = [0.8, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    statusCapsule
                    episodeCard
                    progressSection
                    transportControls
                    quickToolsRow
                    softwareVolumeSection
                    sourceLoaderSection
                }
                .padding()
            }
            .navigationTitle("PodSwipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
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
        }
    }

    // MARK: - Sections

    private var statusCapsule: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)
                Text(playerManager.interceptionStatus.badgeText)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(playerManager.routeMonitor.outputName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(statusColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            if let action = playerManager.recentSeekAction {
                HStack(spacing: 8) {
                    Image(systemName: action.direction == .forward ? "goforward" : "gobackward")
                    Text("\(action.direction.displayName) \(action.formattedDelta)")
                        .font(.headline.monospacedDigit())
                    if playerManager.settings.customSteps.count > 1 {
                        Text("第 \(action.tierNumber) 档 · 连滑 \(action.streakCount) 次")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.tint.opacity(0.14), in: Capsule())
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: playerManager.recentSeekAction)
    }

    private var episodeCard: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        LinearGradient(
                            colors: [.indigo.opacity(0.85), .blue.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 150)

                if let artworkURL = playerManager.currentEpisode?.artworkURL {
                    AsyncImage(url: artworkURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "airpodspro")
                            .font(.system(size: 52))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "airpodspro")
                            .font(.system(size: 48))
                            .foregroundStyle(.white)
                        Text(playerManager.currentEpisode == nil ? "前往「发现」找播客，或点下方加载测试音轨" : "滑动耳机柄上下控进度")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }

            VStack(spacing: 4) {
                Text(playerManager.currentEpisode?.title ?? "未加载单集")
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Text(playerManager.currentEpisode?.podcastName ?? "PodSwipe 播客播放器")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            if let error = playerManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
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
                    set: { newValue in
                        scrubValue = newValue
                    }
                ),
                in: 0...total,
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing {
                        playerManager.seek(to: scrubValue)
                    }
                }
            )
            .disabled(playerManager.currentEpisode == nil)

            HStack {
                Text(formatTime(displayedTime))
                Spacer()
                Text(formatTime(playerManager.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 32) {
            Button {
                playerManager.seek(by: -15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.title)
            }
            .disabled(playerManager.currentEpisode == nil)

            Button {
                if playerManager.currentEpisode == nil {
                    Task { await playerManager.loadBuiltInTestTrack(autoPlay: true) }
                } else {
                    playerManager.togglePlayPause()
                }
            } label: {
                Image(systemName: playerManager.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 62))
            }

            Button {
                playerManager.seek(by: 15)
            } label: {
                Image(systemName: "goforward.15")
                    .font(.title)
            }
            .disabled(playerManager.currentEpisode == nil)
        }
        .padding(.vertical, 4)
    }

    private var quickToolsRow: some View {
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
                Label(
                    String(format: "倍速 %.2gx", playerManager.settings.playbackRate),
                    systemImage: "speedometer"
                )
                .font(.subheadline.weight(.medium).monospacedDigit())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }

            Button {
                showingShownotes = true
            } label: {
                Label("Shownotes", systemImage: "text.alignleft")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            .disabled(playerManager.currentEpisode == nil)
        }
    }

    private var softwareVolumeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("App 软件音量微调", systemImage: "speaker.wave.2.fill")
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
        }
        .padding(12)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var sourceLoaderSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("快捷播放")
                .font(.headline)

            Button {
                Task { await playerManager.loadBuiltInTestTrack(autoPlay: true) }
            } label: {
                HStack {
                    if playerManager.isLoading {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "waveform")
                    }
                    Text("加载内置 10 分钟分节测试音轨（离线可用）")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                }
                .padding(12)
                .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            .disabled(playerManager.isLoading)

            VStack(spacing: 8) {
                TextField("粘贴音频直链、RSS、Apple Podcasts 或小宇宙链接…", text: $pasteInput, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                HStack(spacing: 10) {
                    Button {
                        if let clipboard = UIPasteboard.general.string {
                            pasteInput = clipboard
                        }
                    } label: {
                        Label("读取剪贴板", systemImage: "doc.on.clipboard")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        let text = pasteInput
                        Task { _ = await playerManager.loadFromPastedInput(text, autoPlay: true) }
                    } label: {
                        Label("解析并播放", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(pasteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || playerManager.isLoading)
                }
            }
        }
        .padding(14)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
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
