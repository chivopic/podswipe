import SwiftUI

@main
struct PodSwipeApp: App {
    @State private var playerManager = PodcastPlayerManager()

    var body: some Scene {
        WindowGroup {
            MainTabView(playerManager: playerManager)
                .task {
                    // Ensure hidden MPVolumeView is mounted on the key UIWindow once the scene is live.
                    playerManager.attachVolumeViewIfNeeded()
                }
        }
    }
}
