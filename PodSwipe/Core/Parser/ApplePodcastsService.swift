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

private struct ITunesSearchResponse: Codable {
    let resultCount: Int
    let results: [ApplePodcastSearchResult]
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
            return "未找到该播客的 RSS 订阅地址"
        case .networkFailure(let detail):
            return "Apple Podcasts 查询失败：\(detail)"
        }
    }
}

struct ApplePodcastsService: Sendable {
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
        let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
        return decoded.results.filter { $0.resolvedFeedURL != nil }
    }

    func lookup(podcastID: String, session: URLSession = .shared) async throws -> ApplePodcastSearchResult {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: podcastID),
            URLQueryItem(name: "entity", value: "podcast")
        ]
        guard let url = components.url else { throw ApplePodcastsError.invalidPodcastURL }
        let data = try await fetchData(from: url, session: session)
        let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
        guard let match = decoded.results.first(where: { $0.resolvedFeedURL != nil }) else {
            throw ApplePodcastsError.feedNotFound
        }
        return match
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
