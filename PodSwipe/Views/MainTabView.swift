import SwiftUI

struct MainTabView: View {
    @Bindable var playerManager: PodcastPlayerManager

    var body: some View {
        TabView {
            PlayerView(playerManager: playerManager)
                .tabItem {
                    Label("播放", systemImage: "play.circle.fill")
                }

            DiagnosticsView(playerManager: playerManager)
                .tabItem {
                    Label("诊断", systemImage: "waveform.path.ecg")
                }

            GestureSettingsView(playerManager: playerManager)
                .tabItem {
                    Label("设置", systemImage: "slider.horizontal.3")
                }
        }
    }
}
