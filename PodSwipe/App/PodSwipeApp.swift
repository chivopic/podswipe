import SwiftUI

@main
struct PodSwipeApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var playerManager = PodcastPlayerManager()

    var body: some Scene {
        WindowGroup {
            MainTabView(playerManager: playerManager)
                .preferredColorScheme(playerManager.settings.appearance.colorScheme)
                .task {
                    // Ensure hidden MPVolumeView is mounted on the key UIWindow once the scene is live.
                    playerManager.attachVolumeViewIfNeeded()
                    playerManager.checkClipboardForSupportedLink()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        playerManager.attachVolumeViewIfNeeded()
                        playerManager.checkClipboardForSupportedLink()
                    } else {
                        playerManager.persistCurrentPositionIfNeeded()
                    }
                }
        }
    }
}
