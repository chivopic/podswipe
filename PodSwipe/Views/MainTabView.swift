import SwiftUI

struct MainTabView: View {
    @Bindable var playerManager: PodcastPlayerManager
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            PlayerView(playerManager: playerManager)
                .tabItem {
                    Label("播放", systemImage: "play.circle.fill")
                }
                .tag(0)

            LibraryView(playerManager: playerManager) { episode in
                playerManager.load(episode: episode, autoPlay: true)
                selectedTab = 0
            }
            .tabItem {
                Label("订阅库", systemImage: "books.vertical.fill")
            }
            .tag(1)

            DiscoverView(playerManager: playerManager) { episode in
                playerManager.load(episode: episode, autoPlay: true)
                selectedTab = 0
            }
            .tabItem {
                Label("发现", systemImage: "magnifyingglass")
            }
            .tag(2)

            DiagnosticsView(playerManager: playerManager)
                .tabItem {
                    Label("诊断", systemImage: "waveform.path.ecg")
                }
                .tag(3)

            GestureSettingsView(playerManager: playerManager)
                .tabItem {
                    Label("设置", systemImage: "slider.horizontal.3")
                }
                .tag(4)
        }
        .safeAreaInset(edge: .top) {
            if let detected = playerManager.pendingClipboardLink {
                clipboardBanner(detected)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: playerManager.pendingClipboardLink)
    }

    private func clipboardBanner(_ detected: DetectedClipboardLink) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.on.clipboard.fill")
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(detected.label)
                    .font(.caption.weight(.semibold))
                Text(detected.url.absoluteString)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button("导入") {
                Task {
                    await playerManager.importPendingClipboardLink()
                    selectedTab = 0
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button {
                playerManager.dismissClipboardBanner()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }
}
