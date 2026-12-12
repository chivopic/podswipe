import SwiftUI

struct ShowDetailView: View {
    @Bindable var playerManager: PodcastPlayerManager
    @State var show: PodcastShow
    let onSelectEpisode: (PodcastEpisode) -> Void

    @State private var isRefreshing = false
    @State private var refreshError: String?

    private var isSubscribed: Bool {
        playerManager.libraryStore.isSubscribed(show: show)
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    artworkThumbnail
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(show.title)
                            .font(.headline)
                            .lineLimit(2)

                        if !show.author.isEmpty {
                            Text(show.author)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 10) {
                            Button {
                                if isSubscribed {
                                    if let existing = playerManager.libraryStore.shows.first(where: { $0.canonicalKey == show.canonicalKey }) {
                                        playerManager.libraryStore.unsubscribe(showID: existing.id)
                                    }
                                } else {
                                    playerManager.libraryStore.subscribe(show)
                                }
                            } label: {
                                Label(
                                    isSubscribed ? "已订阅" : "订阅节目",
                                    systemImage: isSubscribed ? "checkmark.circle.fill" : "plus.circle.fill"
                                )
                                .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(isSubscribed ? .green : .accentColor)

                            Button {
                                Task { await refreshEpisodes() }
                            } label: {
                                if isRefreshing {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                            }
                            .buttonStyle(.bordered)
                            .disabled(isRefreshing)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 4)

                if !show.summary.isEmpty {
                    Text(show.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }

                if let refreshError {
                    Text(refreshError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("单集列表（共 \(show.episodes.count) 集）") {
                ForEach(show.episodes) { episode in
                    let saved = playerManager.libraryStore.savedPosition(for: episode.audioURL)
                    let isCurrent = playerManager.currentEpisode?.audioURL == episode.audioURL

                    Button {
                        onSelectEpisode(episode)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(episode.title)
                                    .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                                    .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                                    .lineLimit(2)

                                HStack(spacing: 8) {
                                    if episode.duration > 0 {
                                        Text(formatDuration(episode.duration))
                                    }
                                    if saved > 0 {
                                        Text("已听至 \(formatDuration(saved))")
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: isCurrent && playerManager.isPlaying ? "waveform" : "play.circle")
                                .foregroundStyle(.tint)
                                .font(.title3)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .navigationTitle(show.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var artworkThumbnail: some View {
        if let url = show.artworkURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholderArtwork
            }
        } else {
            placeholderArtwork
        }
    }

    private var placeholderArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(.indigo.opacity(0.2))
            Image(systemName: "radio")
                .font(.title2)
                .foregroundStyle(.indigo)
        }
    }

    private func refreshEpisodes() async {
        isRefreshing = true
        refreshError = nil
        do {
            show = try await playerManager.refreshShow(show)
        } catch {
            refreshError = error.localizedDescription
        }
        isRefreshing = false
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}
