import Foundation

struct ApplePodcastSearchResult: Identifiable, Codable, Equatable, Sendable {
    let collectionId: Int
    let collectionName: String
    let artistName: String
    let feedUrl: String?
    let artworkUrl600: String?
    let artworkUrl100: String?
    let trackCount: Int?
    let primaryGenreName: String?

    var id: Int { collectionId }

    var resolvedFeedURL: URL? {
        feedUrl.flatMap { URL(string: $0) }
    }

    var resolvedArtworkURL: URL? {
        (artworkUrl600 ?? artworkUrl100).flatMap { URL(string: $0) }
    }
}

struct ApplePodcastLookupItem: Codable, Sendable {
    let wrapperType: String?
    let kind: String?
    let collectionId: Int?
    let collectionName: String?
    let artistName: String?
    let feedUrl: String?
    let trackName: String?
    let episodeUrl: String?
    let trackTimeMillis: Double?
    let description: String?
    let shortDescription: String?
    let artworkUrl600: String?
    let artworkUrl160: String?
    let artworkUrl100: String?
    let releaseDate: String?
}

private struct ITunesSearchResponse: Codable {
    let resultCount: Int
    let results: [ApplePodcastSearchResult]
}

private struct ITunesLookupResponse: Codable {
    let resultCount: Int
    let results: [ApplePodcastLookupItem]
}

enum ApplePodcastsError: LocalizedError, Equatable {
    case invalidQuery
    case invalidPodcastURL
    case feedNotFound
    case networkFailure(String)

    var errorDescription: String? {
        switch self {
        case .invalidQuery:
            return "请输入播客关键词"
        case .invalidPodcastURL:
            return "未能从 Apple Podcasts 链接中提取节目 ID"
        case .feedNotFound:
            return "未找到该播客的订阅地址或单集列表"
        case .networkFailure(let detail):
            return "Apple Podcasts 查询失败：\(detail)"
        }
    }
}

struct ApplePodcastsService: Sendable {
    private static let isoDateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    func search(
        term: String,
        limit: Int = 25,
        country: String? = nil,
        session: URLSession = .shared
    ) async throws -> [ApplePodcastSearchResult] {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ApplePodcastsError.invalidQuery }

        var components = URLComponents(string: "https://itunes.apple.com/search")!
        var items = [
            URLQueryItem(name: "media", value: "podcast"),
            URLQueryItem(name: "entity", value: "podcast"),
            URLQueryItem(name: "term", value: trimmed),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50)))
        ]
        if let country, !country.isEmpty {
            items.append(URLQueryItem(name: "country", value: country))
        }
        components.queryItems = items

        guard let url = components.url else { throw ApplePodcastsError.invalidQuery }
        let data = try await fetchData(from: url, session: session)
        let decoded = try await Task.detached(priority: .userInitiated) {
            try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
        }.value
        return decoded.results
    }

    func lookup(podcastID: String, session: URLSession = .shared) async throws -> ApplePodcastSearchResult {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: podcastID),
            URLQueryItem(name: "entity", value: "podcast")
        ]
        guard let url = components.url else { throw ApplePodcastsError.invalidPodcastURL }
        let data = try await fetchData(from: url, session: session)
        let decoded = try await Task.detached(priority: .userInitiated) {
            try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
        }.value
        guard let match = decoded.results.first else {
            throw ApplePodcastsError.feedNotFound
        }
        return match
    }

    /// Official Apple iTunes Lookup API for podcast episodes.
    /// Serves as a reliable fallback when a show's RSS host (such as feed.xyzfm.space) blocks direct XML fetches.
    func fetchShowEpisodes(
        podcastID: Int,
        fallbackResult: ApplePodcastSearchResult? = nil,
        limit: Int = 200,
        session: URLSession = .shared
    ) async throws -> PodcastShow {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: String(podcastID)),
            URLQueryItem(name: "media", value: "podcast"),
            URLQueryItem(name: "entity", value: "podcastEpisode"),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 200)))
        ]
        guard let url = components.url else { throw ApplePodcastsError.invalidPodcastURL }
        let data = try await fetchData(from: url, session: session)
        return try await Task.detached(priority: .userInitiated) {
            try Self.decodeLookupShow(
                from: data,
                podcastID: podcastID,
                fallbackResult: fallbackResult
            )
        }.value
    }

    static func decodeLookupShow(
        from data: Data,
        podcastID: Int,
        fallbackResult: ApplePodcastSearchResult? = nil
    ) throws -> PodcastShow {
        let decoded = try JSONDecoder().decode(ITunesLookupResponse.self, from: data)
        let showItem = decoded.results.first { $0.wrapperType == "track" || $0.kind == "podcast" }

        let showTitle = showItem?.collectionName
            ?? fallbackResult?.collectionName
            ?? "Apple Podcasts 节目"
        let showAuthor = showItem?.artistName
            ?? fallbackResult?.artistName
            ?? ""
        let showArtwork = (showItem?.artworkUrl600 ?? showItem?.artworkUrl100).flatMap { URL(string: $0) }
            ?? fallbackResult?.resolvedArtworkURL
        let feedURL = (showItem?.feedUrl).flatMap { URL(string: $0) }
            ?? fallbackResult?.resolvedFeedURL

        let episodes: [PodcastEpisode] = decoded.results.compactMap { item in
            guard item.wrapperType == "podcastEpisode" || item.kind == "podcast-episode",
                  let epURLStr = item.episodeUrl,
                  let audioURL = URL(string: epURLStr) else {
                return nil
            }
            let title = item.trackName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "未命名单集"
            let durationSec = max(0, (item.trackTimeMillis ?? 0) / 1000.0)
            let notes = item.description ?? item.shortDescription
            let epArtwork = (item.artworkUrl600 ?? item.artworkUrl160).flatMap { URL(string: $0) } ?? showArtwork
            let releaseDate = item.releaseDate.flatMap { isoDateFormatter.date(from: $0) } ?? Date()

            return PodcastEpisode(
                title: title,
                podcastName: showTitle,
                audioURL: audioURL,
                artworkURL: epArtwork,
                duration: durationSec,
                sourceType: .applePodcasts,
                sourcePageURL: URL(string: "https://podcasts.apple.com/podcast/id\(podcastID)"),
                shownotes: notes,
                createdAt: releaseDate
            )
        }

        guard !episodes.isEmpty else {
            throw ApplePodcastsError.feedNotFound
        }

        return PodcastShow(
            title: showTitle,
            author: showAuthor,
            summary: "",
            artworkURL: showArtwork,
            feedURL: feedURL,
            applePodcastID: podcastID,
            sourceType: .applePodcasts,
            sourcePageURL: URL(string: "https://podcasts.apple.com/podcast/id\(podcastID)"),
            episodes: episodes
        )
    }

    static func isApplePodcastsURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host.contains("podcasts.apple.com") || host.contains("itunes.apple.com")
    }

    static func extractPodcastID(from url: URL) -> String? {
        let pattern = #"id(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let absolute = url.absoluteString
        let range = NSRange(absolute.startIndex..., in: absolute)
        guard let match = regex.firstMatch(in: absolute, options: [], range: range),
              match.numberOfRanges >= 2,
              let idRange = Range(match.range(at: 1), in: absolute) else {
            return nil
        }
        return String(absolute[idRange])
    }

    private func fetchData(from url: URL, session: URLSession) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw ApplePodcastsError.networkFailure("HTTP \(http.statusCode)")
            }
            return data
        } catch let err as ApplePodcastsError {
            throw err
        } catch {
            throw ApplePodcastsError.networkFailure(error.localizedDescription)
        }
    }
}
