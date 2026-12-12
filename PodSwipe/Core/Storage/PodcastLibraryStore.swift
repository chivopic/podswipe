import Foundation
import Observation

@MainActor
@Observable
final class PodcastLibraryStore {
    private struct LibrarySnapshot: Codable {
        var shows: [PodcastShow]
        var recentEpisodes: [PodcastEpisode]
        /// Legacy field retained for seamless migration from Phase 2 single-file storage.
        var savedPositions: [String: TimeInterval]?
    }

    private(set) var shows: [PodcastShow] = []
    private(set) var recentEpisodes: [PodcastEpisode] = []
    private(set) var savedPositions: [String: TimeInterval] = [:]

    @ObservationIgnored private let libraryURL: URL
    @ObservationIgnored private let positionsURL: URL
    @ObservationIgnored private let ioQueue = DispatchQueue(label: "com.podswipe.library.io", qos: .utility)
    @ObservationIgnored private var pendingPositionWriteWorkItem: DispatchWorkItem?
    @ObservationIgnored private let maxRecentEpisodes = 40

    init(storageURL: URL? = nil) {
        if let storageURL {
            self.libraryURL = storageURL
            self.positionsURL = storageURL
                .deletingPathExtension()
                .appendingPathExtension("positions.json")
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("PodSwipe", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.libraryURL = dir.appendingPathComponent("library.json")
            self.positionsURL = dir.appendingPathComponent("positions.json")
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
            updated.applePodcastID = show.applePodcastID ?? updated.applePodcastID
            updated.episodes = show.episodes
            updated.lastRefreshedAt = Date()
            shows[idx] = updated
        } else {
            shows.insert(show, at: 0)
        }
        persistLibraryAsync()
    }

    func unsubscribe(showID: UUID) {
        shows.removeAll { $0.id == showID }
        persistLibraryAsync()
    }

    func updateShow(_ show: PodcastShow) {
        guard let idx = shows.firstIndex(where: { $0.id == show.id || $0.canonicalKey == show.canonicalKey }) else {
            return
        }
        var updated = show
        updated.lastRefreshedAt = Date()
        shows[idx] = updated
        persistLibraryAsync()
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
        persistLibraryAsync()
    }

    func savedPosition(for audioURL: URL) -> TimeInterval {
        savedPositions[audioURL.absoluteString] ?? 0
    }

    /// Hot-path position saver: updates memory in O(1) and writes ONLY the tiny positions map asynchronously
    /// on a background queue (avoiding re-encoding megabytes of shows/shownotes on MainActor).
    func savePosition(_ position: TimeInterval, duration: TimeInterval, for audioURL: URL, immediate: Bool = false) {
        let key = audioURL.absoluteString
        let newValue: TimeInterval?
        if duration > 0 && position >= duration - 5.0 {
            newValue = nil
        } else if position >= 2.0 {
            newValue = position
        } else {
            return
        }

        if let newValue {
            savedPositions[key] = newValue
        } else {
            savedPositions.removeValue(forKey: key)
        }

        if let idx = recentEpisodes.firstIndex(where: { $0.audioURL == audioURL }) {
            recentEpisodes[idx].lastPosition = newValue ?? 0
            if duration > 0 {
                recentEpisodes[idx].duration = duration
            }
        }

        persistPositionsAsync(immediate: immediate)
    }

    /// Blocks until any queued background writes complete (used in tests and graceful shutdown).
    func flushPendingWritesSync() {
        if let workItem = pendingPositionWriteWorkItem {
            workItem.cancel()
            pendingPositionWriteWorkItem = nil
            let positionsSnapshot = savedPositions
            let targetURL = positionsURL
            ioQueue.sync {
                Self.writeJSON(positionsSnapshot, to: targetURL)
            }
        } else {
            ioQueue.sync {}
        }
    }

    // MARK: - Disk I/O

    private func loadFromDisk() {
        var migratedPositions: [String: TimeInterval] = [:]

        if FileManager.default.fileExists(atPath: libraryURL.path),
           let data = try? Data(contentsOf: libraryURL),
           let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) {
            self.shows = snapshot.shows
            self.recentEpisodes = snapshot.recentEpisodes
            if let legacyPositions = snapshot.savedPositions {
                migratedPositions = legacyPositions
            }
        }

        if FileManager.default.fileExists(atPath: positionsURL.path),
           let posData = try? Data(contentsOf: positionsURL),
           let loaded = try? JSONDecoder().decode([String: TimeInterval].self, from: posData) {
            self.savedPositions = loaded
        } else if !migratedPositions.isEmpty {
            self.savedPositions = migratedPositions
            persistPositionsAsync(immediate: true)
        }
    }

    private func persistLibraryAsync() {
        let snapshot = LibrarySnapshot(
            shows: shows,
            recentEpisodes: recentEpisodes,
            savedPositions: nil
        )
        let targetURL = libraryURL
        ioQueue.async {
            Self.writeJSON(snapshot, to: targetURL)
        }
    }

    private func persistPositionsAsync(immediate: Bool) {
        pendingPositionWriteWorkItem?.cancel()
        let positionsSnapshot = savedPositions
        let targetURL = positionsURL

        let work = DispatchWorkItem {
            Self.writeJSON(positionsSnapshot, to: targetURL)
        }
        pendingPositionWriteWorkItem = work

        if immediate {
            ioQueue.async(execute: work)
        } else {
            ioQueue.asyncAfter(deadline: .now() + 1.5, execute: work)
        }
    }

    private nonisolated static func writeJSON<T: Encodable>(_ value: T, to url: URL) {
        do {
            let data = try JSONEncoder().encode(value)
            try data.write(to: url, options: .atomic)
        } catch {
            // Non-fatal persistence failure
        }
    }
}
