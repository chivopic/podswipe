import Foundation

struct PodcastShow: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var author: String
    var summary: String
    var artworkURL: URL?
    var feedURL: URL?
    var applePodcastID: Int?
    var sourceType: EpisodeSourceType
    var sourcePageURL: URL?
    var episodes: [PodcastEpisode]
    var subscribedAt: Date
    var lastRefreshedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        author: String = "",
        summary: String = "",
        artworkURL: URL? = nil,
        feedURL: URL? = nil,
        applePodcastID: Int? = nil,
        sourceType: EpisodeSourceType,
        sourcePageURL: URL? = nil,
        episodes: [PodcastEpisode] = [],
        subscribedAt: Date = Date(),
        lastRefreshedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.summary = summary
        self.artworkURL = artworkURL
        self.feedURL = feedURL
        self.applePodcastID = applePodcastID
        self.sourceType = sourceType
        self.sourcePageURL = sourcePageURL
        self.episodes = episodes
        self.subscribedAt = subscribedAt
        self.lastRefreshedAt = lastRefreshedAt
    }

    var canonicalKey: String {
        if let feed = feedURL?.absoluteString.lowercased() {
            return "feed:\(feed)"
        }
        if let page = sourcePageURL?.absoluteString.lowercased() {
            return "page:\(page)"
        }
        return "id:\(id.uuidString)"
    }
}
