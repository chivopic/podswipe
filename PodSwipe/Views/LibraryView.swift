import SwiftUI

struct LibraryView: View {
    @Bindable var playerManager: PodcastPlayerManager
    let onPlayEpisode: (PodcastEpisode) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("已订阅节目（\(playerManager.libraryStore.shows.count)）") {
                    if playerManager.libraryStore.shows.isEmpty {
                        ContentUnavailableView(
                            "还没有订阅播客",
                            systemImage: "books.vertical",
                            description: Text("前往「发现」搜索 Apple Podcasts，或粘贴 RSS / 小宇宙节目主页链接订阅")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(playerManager.libraryStore.shows) { show in
                            NavigationLink {
                                ShowDetailView(
                                    playerManager: playerManager,
                                    show: show,
                                    onSelectEpisode: onPlayEpisode
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    showCover(url: show.artworkURL)
                                        .frame(width: 52, height: 52)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(show.title)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                        Text(show.author.isEmpty ? "\(show.episodes.count) 集" : "\(show.author) · \(show.episodes.count) 集")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                let show = playerManager.libraryStore.shows[index]
                                playerManager.libraryStore.unsubscribe(showID: show.id)
                            }
                        }
                    }
                }

                if !playerManager.libraryStore.recentEpisodes.isEmpty {
                    Section("最近播放（支持断点续播）") {
                        ForEach(playerManager.libraryStore.recentEpisodes) { episode in
                            let saved = playerManager.libraryStore.savedPosition(for: episode.audioURL)
                            Button {
                                onPlayEpisode(episode)
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(episode.title)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                        HStack(spacing: 8) {
                                            Text(episode.podcastName)
                                                .lineLimit(1)
                                            if saved > 0 {
                                                Text("续播 \(formatTime(saved))")
                                                    .foregroundStyle(.orange)
                                                    .monospacedDigit()
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "play.circle.fill")
                                        .foregroundStyle(.tint)
                                        .font(.title3)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("订阅库")
        }
    }

    @ViewBuilder
    private func showCover(url: URL?) -> some View {
        if let url {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.indigo.opacity(0.18))
                    .overlay(Image(systemName: "radio").foregroundStyle(.indigo))
            }
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(.indigo.opacity(0.18))
                .overlay(Image(systemName: "radio").foregroundStyle(.indigo))
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let m = total / 60
        let s = total % 60
        return String(format: "%02d:%02d", m, s)
    }
}
