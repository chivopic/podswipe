import Foundation

enum EpisodeSourceType: String, Codable, Sendable, CaseIterable {
    case builtInTestTrack
    case directURL
    case xiaoyuzhou
    case applePodcasts
    case rss
    case localFile
}

struct PodcastEpisode: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var podcastName: String
    var audioURL: URL
    var artworkURL: URL?
    var duration: TimeInterval
    var sourceType: EpisodeSourceType
    var sourcePageURL: URL?
    var localAudioPath: String?
    var lastPosition: TimeInterval
    var shownotes: String?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        podcastName: String,
        audioURL: URL,
        artworkURL: URL? = nil,
        duration: TimeInterval = 0,
        sourceType: EpisodeSourceType,
        sourcePageURL: URL? = nil,
        localAudioPath: String? = nil,
        lastPosition: TimeInterval = 0,
        shownotes: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.podcastName = podcastName
        self.audioURL = audioURL
        self.artworkURL = artworkURL
        self.duration = duration
        self.sourceType = sourceType
        self.sourcePageURL = sourcePageURL
        self.localAudioPath = localAudioPath
        self.lastPosition = lastPosition
        self.shownotes = shownotes
        self.createdAt = createdAt
    }

    var requiresXiaoyuzhouHeaders: Bool {
        if sourceType == .xiaoyuzhou {
            return true
        }
        guard let host = audioURL.host?.lowercased() else { return false }
        return host.hasSuffix("xyzcdn.net") || host.contains("xiaoyuzhoufm.com")
    }
}
