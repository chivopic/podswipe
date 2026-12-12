import Foundation
import Observation

@MainActor
@Observable
final class PodcastLibraryStore {
    private struct Snapshot: Codable {
        var shows: [PodcastShow]
        var recentEpisodes: [PodcastEpisode]
        var savedPositions: [String: TimeInterval]
    }

    private(set) var shows: [PodcastShow] = []
    private(set) var recentEpisodes: [PodcastEpisode] = []
    private(set) var savedPositions: [String: TimeInterval] = [:]

    @ObservationIgnored private let storageURL: URL
    @ObservationIgnored private let maxRecentEpisodes = 40

    init(storageURL: URL? = nil) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("PodSwipe", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.storageURL = dir.appendingPathComponent("library.json")
        }
        loadFromDisk()
    }

    // MARK: - Subscriptions

    func isSubscribed(show: PodcastShow) -> Bool {
        shows.contains { $0.canonicalKey == show.canonicalKey }
    }

    func subscribe(_ show: PodcastShow) {
        if let idx = shows.firstIndex(where: { $0.canonicalKey == show.canonicalKey }) {
            var updated = shows[idx]
            updated.title = show.title
            updated.author = show.author
            updated.summary = show.summary
            updated.artworkURL = show.artworkURL ?? updated.artworkURL
            updated.feedURL = show.feedURL ?? updated.feedURL
            updated.episodes = show.episodes
            updated.lastRefreshedAt = Date()
            shows[idx] = updated
        } else {
            shows.insert(show, at: 0)
        }
        persist()
    }

    func unsubscribe(showID: UUID) {
        shows.removeAll { $0.id == showID }
        persist()
    }

    func updateShow(_ show: PodcastShow) {
        guard let idx = shows.firstIndex(where: { $0.id == show.id || $0.canonicalKey == show.canonicalKey }) else {
            return
        }
        var updated = show
        updated.lastRefreshedAt = Date()
        shows[idx] = updated
        persist()
    }

    // MARK: - Recent Episodes & Resume Positions

    func recordPlayedEpisode(_ episode: PodcastEpisode) {
        recentEpisodes.removeAll { $0.audioURL == episode.audioURL }
        var enriched = episode
        if let saved = savedPositions[episode.audioURL.absoluteString], saved > 0 {
            enriched.lastPosition = saved
        }
        recentEpisodes.insert(enriched, at: 0)
        if recentEpisodes.count > maxRecentEpisodes {
            recentEpisodes.removeLast(recentEpisodes.count - maxRecentEpisodes)
        }
        persist()
    }

    func savedPosition(for audioURL: URL) -> TimeInterval {
        savedPositions[audioURL.absoluteString] ?? 0
    }

    func savePosition(_ position: TimeInterval, duration: TimeInterval, for audioURL: URL) {
        let key = audioURL.absoluteString
        if duration > 0 && position >= duration - 5.0 {
            // Finished listening -> reset saved position so replay starts cleanly.
            savedPositions.removeValue(forKey: key)
        } else if position >= 2.0 {
            savedPositions[key] = position
        }

        if let idx = recentEpisodes.firstIndex(where: { $0.audioURL == audioURL }) {
            recentEpisodes[idx].lastPosition = savedPositions[key] ?? 0
            if duration > 0 {
                recentEpisodes[idx].duration = duration
            }
        }
        persist()
    }

    // MARK: - Disk I/O

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            self.shows = snapshot.shows
            self.recentEpisodes = snapshot.recentEpisodes
            self.savedPositions = snapshot.savedPositions
        } catch {
            // Ignore corrupt/legacy file and start clean
        }
    }

    private func persist() {
        let snapshot = Snapshot(
            shows: shows,
            recentEpisodes: recentEpisodes,
            savedPositions: savedPositions
        )
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Non-fatal persistence failure
        }
    }
}
