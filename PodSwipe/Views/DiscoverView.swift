import SwiftUI
import UIKit

struct DiscoverView: View {
    @Bindable var playerManager: PodcastPlayerManager
    let onPlayEpisode: (PodcastEpisode) -> Void

    @State private var searchQuery = ""
    @State private var searchResults: [ApplePodcastSearchResult] = []
    @State private var isSearching = false
    @State private var searchError: String?

    @State private var linkInput = ""
    @State private var isResolvingShow = false
    @State private var selectedShow: PodcastShow?

    private let appleService = ApplePodcastsService()

    var body: some View {
        NavigationStack {
            List {
                Section("搜索 Apple Podcasts") {
                    HStack {
                        TextField("输入播客名称（如 纵横四海 / 硅谷101）", text: $searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.search)
                            .onSubmit { Task { await performSearch() } }

                        Button("搜索") {
                            Task { await performSearch() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
                    }

                    if isSearching {
                        HStack {
                            ProgressView()
                            Text("正在检索 Apple Podcasts…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let searchError {
                        Text(searchError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    ForEach(searchResults) { item in
                        Button {
                            Task { await openAppleResult(item) }
                        } label: {
                            HStack(spacing: 12) {
                                if let artURL = item.resolvedArtworkURL {
                                    AsyncImage(url: artURL) { img in
                                        img.resizable().scaledToFill()
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 8).fill(.secondary.opacity(0.15))
                                    }
                                    .frame(width: 48, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.collectionName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(item.artistName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .disabled(isResolvingShow)
                    }
                }

                Section("粘贴链接导入（小宇宙 / Apple Podcasts / RSS / 直链）") {
                    TextField("粘贴节目主页、单集分享文案或 RSS 地址…", text: $linkInput, axis: .vertical)
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack(spacing: 10) {
                        Button {
                            if let clip = UIPasteboard.general.string {
                                linkInput = clip
                            }
                        } label: {
                            Label("读取剪贴板", systemImage: "doc.on.clipboard")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            Task { await importLink() }
                        } label: {
                            Label("解析导入", systemImage: "arrow.down.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(linkInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || playerManager.isLoading)
                    }

                    if let err = playerManager.errorMessage {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("发现")
            .overlay {
                if isResolvingShow {
                    ProgressView("正在拉取节目 RSS…")
                        .padding(18)
                        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .navigationDestination(item: $selectedShow) { show in
                ShowDetailView(
                    playerManager: playerManager,
                    show: show,
                    onSelectEpisode: onPlayEpisode
                )
            }
        }
    }

    private func performSearch() async {
        isSearching = true
        searchError = nil
        do {
            searchResults = try await appleService.search(term: searchQuery)
            if searchResults.isEmpty {
                searchError = "未找到匹配的播客节目"
            }
        } catch {
            searchError = error.localizedDescription
        }
        isSearching = false
    }

    private func openAppleResult(_ result: ApplePodcastSearchResult) async {
        isResolvingShow = true
        searchError = nil
        do {
            let show = try await playerManager.fetchShowFromAppleResult(result)
            selectedShow = show
        } catch {
            searchError = error.localizedDescription
        }
        isResolvingShow = false
    }

    private func importLink() async {
        let input = linkInput
        if let resolved = await playerManager.loadFromPastedInput(input, autoPlay: false) {
            switch resolved {
            case .episode(let ep):
                onPlayEpisode(ep)
            case .show(let show):
                selectedShow = show
            }
        }
    }
}

extension PodcastShow: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
