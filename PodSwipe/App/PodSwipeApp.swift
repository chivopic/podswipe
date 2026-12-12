import SwiftUI

@main
struct PodSwipeApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var playerManager = PodcastPlayerManager()

    init() {
        // Generous URLCache keeps podcast artwork & feed responses instant across sessions.
        URLCache.shared = URLCache(
            memoryCapacity: 50 * 1024 * 1024,
            diskCapacity: 200 * 1024 * 1024
        )
    }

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
                        playerManager.persistCurrentPositionIfNeeded(immediate: true)
                    }
                }
        }
    }
}
