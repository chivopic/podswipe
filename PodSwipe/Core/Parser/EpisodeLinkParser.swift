import Foundation

enum EpisodeParseError: LocalizedError, Equatable {
    case emptyInput
    case invalidURL
    case unsupportedLink(String)
    case networkFailure(String)
    case audioNotFound

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "请粘贴音频直链、RSS、Apple Podcasts 或小宇宙分享文案"
        case .invalidURL:
            return "未能从输入内容中识别出有效链接"
        case .unsupportedLink(let host):
            return "暂不支持该链接（\(host)），支持音频直链、RSS、Apple Podcasts 与小宇宙链接"
        case .networkFailure(let message):
            return "抓取页面失败：\(message)"
        case .audioNotFound:
            return "未能从页面中提取到可播放音频或单集列表"
        }
    }
}

enum ResolvedLinkContent: Equatable, Sendable {
    case episode(PodcastEpisode)
    case show(PodcastShow)
}

struct DetectedClipboardLink: Equatable, Sendable {
    let rawText: String
    let url: URL
    let label: String
}

struct EpisodeLinkParser: Sendable {
    static let mobileSafariUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

    static let xiaoyuzhouReferer = "https://www.xiaoyuzhoufm.com/"

    private static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "wav", "ogg", "opus", "flac", "m3u8", "mp4"
    ]

    private let rssParser = RSSFeedParser()
    private let applePodcastsService = ApplePodcastsService()

    /// Resolves single episode inputs (Phase 1 compatibility).
    func resolve(input: String, session: URLSession = .shared) async throws -> PodcastEpisode {
        let content = try await resolveContent(input: input, session: session)
        switch content {
        case .episode(let ep):
            return ep
        case .show(let show):
            guard let first = show.episodes.first else {
                throw EpisodeParseError.audioNotFound
            }
            return first
        }
    }

    /// Resolves any supported link into either a single episode or a multi-episode podcast show.
    func resolveContent(input: String, session: URLSession = .shared) async throws -> ResolvedLinkContent {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw EpisodeParseError.emptyInput
        }

        guard let url = Self.extractURL(from: trimmed) else {
            throw EpisodeParseError.invalidURL
        }

        // 1. Direct audio URL
        if Self.isDirectAudioURL(url) {
            let inferredTitle = url.deletingPathExtension().lastPathComponent
            let title = inferredTitle.isEmpty ? "音频直链" : inferredTitle
            let source: EpisodeSourceType = Self.isXiaoyuzhouMediaHost(url) ? .xiaoyuzhou : .directURL
            let episode = PodcastEpisode(
                title: title,
                podcastName: url.host ?? "直链音频",
                audioURL: url,
                sourceType: source,
                sourcePageURL: url
            )
            return .episode(episode)
        }

        // 2. Xiaoyuzhou single episode page
        if Self.isXiaoyuzhouEpisodeURL(url) {
            let html = try await fetchHTML(url: url, session: session)
            let episode = try Self.parseXiaoyuzhouHTML(html, pageURL: url)
            return .episode(episode)
        }

        // 3. Xiaoyuzhou podcast show page (multi-episode)
        if Self.isXiaoyuzhouPodcastURL(url) {
            let html = try await fetchHTML(url: url, session: session)
            let show = try Self.parseXiaoyuzhouPodcastHTML(html, pageURL: url)
            return .show(show)
        }

        // 4. Apple Podcasts link -> try RSS first, fall back to Apple official episode lookup API
        if ApplePodcastsService.isApplePodcastsURL(url) {
            guard let podcastID = ApplePodcastsService.extractPodcastID(from: url),
                  let numericID = Int(podcastID) else {
                throw ApplePodcastsError.invalidPodcastURL
            }
            let result = try await applePodcastsService.lookup(podcastID: podcastID, session: session)
            if let feedURL = result.resolvedFeedURL,
               var show = try? await rssParser.fetchAndParse(feedURL: feedURL, session: session) {
                show.sourceType = .applePodcasts
                show.sourcePageURL = url
                show.applePodcastID = numericID
                if show.artworkURL == nil {
                    show.artworkURL = result.resolvedArtworkURL
                }
                return .show(show)
            }
            let fallbackShow = try await applePodcastsService.fetchShowEpisodes(
                podcastID: numericID,
                fallbackResult: result,
                session: session
            )
            return .show(fallbackShow)
        }

        // 5. Generic RSS / XML feed
        if Self.isLikelyRSSURL(url) {
            let show = try await rssParser.fetchAndParse(feedURL: url, session: session)
            return .show(show)
        }

        // 6. Fallback probe: try fetching as RSS if unknown URL returns XML
        let (data, response) = try await fetchRaw(url: url, session: session)
        let mime = response.mimeType?.lowercased() ?? ""
        if mime.contains("xml") || mime.contains("rss") || looksLikeRSSData(data) {
            let show = try rssParser.parse(data: data, feedURL: url)
            return .show(show)
        }

        throw EpisodeParseError.unsupportedLink(url.host ?? url.absoluteString)
    }

    // MARK: - Clipboard Detection (Fast, Offline)

    static func detectRecognizableLink(in text: String) -> DetectedClipboardLink? {
        guard let url = extractURL(from: text) else { return nil }
        if isXiaoyuzhouEpisodeURL(url) {
            return DetectedClipboardLink(rawText: text, url: url, label: "检测到小宇宙单集链接")
        }
        if isXiaoyuzhouPodcastURL(url) {
            return DetectedClipboardLink(rawText: text, url: url, label: "检测到小宇宙播客主页")
        }
        if ApplePodcastsService.isApplePodcastsURL(url),
           ApplePodcastsService.extractPodcastID(from: url) != nil {
            return DetectedClipboardLink(rawText: text, url: url, label: "检测到 Apple Podcasts 播客")
        }
        if isLikelyRSSURL(url) {
            return DetectedClipboardLink(rawText: text, url: url, label: "检测到 RSS 订阅链接")
        }
        if isDirectAudioURL(url) {
            return DetectedClipboardLink(rawText: text, url: url, label: "检测到音频直链")
        }
        return nil
    }

    // MARK: - Pure Parsing Helpers (Unit Tested)

    static func extractURL(from rawText: String) -> URL? {
        let pattern = #"https?://[^\s<>\"'\]）】》]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(rawText.startIndex..., in: rawText)
        guard let match = regex.firstMatch(in: rawText, options: [], range: range),
              let swiftRange = Range(match.range, in: rawText) else {
            return nil
        }

        var candidate = String(rawText[swiftRange])
        let trailingPunctuation = CharacterSet(charactersIn: ".,;!?。，；！？）)】》\"'")
        while let last = candidate.unicodeScalars.last, trailingPunctuation.contains(last) {
            candidate.removeLast()
        }
        return URL(string: candidate)
    }

    static func isDirectAudioURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if audioExtensions.contains(ext) {
            return true
        }
        if isXiaoyuzhouMediaHost(url) {
            return true
        }
        return false
    }

    static func isXiaoyuzhouMediaHost(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host.hasSuffix("xyzcdn.net")
    }

    static func isXiaoyuzhouEpisodeURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host.contains("xiaoyuzhoufm.com") && url.path.lowercased().contains("/episode/")
    }

    static func isXiaoyuzhouPodcastURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host.contains("xiaoyuzhoufm.com") && url.path.lowercased().contains("/podcast/")
    }

    static func isLikelyRSSURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ext == "xml" || ext == "rss" || ext == "atom" {
            return true
        }
        let path = url.path.lowercased()
        return path.contains("/feed") || path.contains("/rss")
    }

    static func parseXiaoyuzhouHTML(_ html: String, pageURL: URL) throws -> PodcastEpisode {
        if let episode = parseNextDataEpisode(from: html, pageURL: pageURL) {
            return episode
        }
        if let episode = parseOpenGraphFallback(from: html, pageURL: pageURL) {
            return episode
        }
        throw EpisodeParseError.audioNotFound
    }

    static func parseXiaoyuzhouPodcastHTML(_ html: String, pageURL: URL) throws -> PodcastShow {
        guard let root = extractNextDataRoot(from: html),
              let props = root["props"] as? [String: Any],
              let pageProps = props["pageProps"] as? [String: Any],
              let podcastDict = pageProps["podcast"] as? [String: Any] else {
            throw EpisodeParseError.audioNotFound
        }

        let showTitle = (podcastDict["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "小宇宙播客"
        let author = (podcastDict["author"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let summary = (podcastDict["description"] as? String ?? podcastDict["brief"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let artworkURL = ((podcastDict["image"] as? [String: Any])?["picUrl"] as? String).flatMap { URL(string: $0) }

        let rawEpisodes = (podcastDict["episodes"] as? [[String: Any]])
            ?? (pageProps["episodes"] as? [[String: Any]])
            ?? []

        let episodes: [PodcastEpisode] = rawEpisodes.compactMap { epDict in
            buildXiaoyuzhouEpisode(
                from: epDict,
                fallbackPodcastName: showTitle,
                fallbackArtworkURL: artworkURL,
                fallbackPageURL: pageURL
            )
        }

        guard !episodes.isEmpty else {
            throw EpisodeParseError.audioNotFound
        }

        return PodcastShow(
            title: showTitle,
            author: author,
            summary: summary,
            artworkURL: artworkURL,
            feedURL: nil,
            sourceType: .xiaoyuzhou,
            sourcePageURL: pageURL,
            episodes: episodes
        )
    }

    // MARK: - Private Helpers

    private func fetchHTML(url: URL, session: URLSession) async throws -> String {
        let (data, _) = try await fetchRaw(url: url, session: session)
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) else {
            throw EpisodeParseError.audioNotFound
        }
        return html
    }

    private func fetchRaw(url: URL, session: URLSession) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.setValue(Self.mobileSafariUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw EpisodeParseError.networkFailure(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw EpisodeParseError.networkFailure("HTTP \(http.statusCode)")
        }
        return (data, response)
    }

    private func looksLikeRSSData(_ data: Data) -> Bool {
        guard let prefix = String(data: data.prefix(512), encoding: .utf8)?.lowercased() else {
            return false
        }
        return prefix.contains("<rss") || prefix.contains("<feed") || prefix.contains("<?xml")
    }

    private static func extractNextDataRoot(from html: String) -> [String: Any]? {
        let pattern = #"<script[^>]*id=["']__NEXT_DATA__["'][^>]*>([\s\S]*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(html.startIndex..., in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              match.numberOfRanges >= 2,
              let jsonRange = Range(match.range(at: 1), in: html) else {
            return nil
        }

        let jsonString = String(html[jsonRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let jsonData = jsonString.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return nil
        }
        return root
    }

    private static func parseNextDataEpisode(from html: String, pageURL: URL) -> PodcastEpisode? {
        guard let root = extractNextDataRoot(from: html),
              let props = root["props"] as? [String: Any],
              let pageProps = props["pageProps"] as? [String: Any],
              let episodeDict = pageProps["episode"] as? [String: Any] else {
            return nil
        }

        let podcastDict = episodeDict["podcast"] as? [String: Any]
        let podcastName = (podcastDict?["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "小宇宙"
        let podcastArtwork = ((podcastDict?["image"] as? [String: Any])?["picUrl"] as? String).flatMap { URL(string: $0) }

        return buildXiaoyuzhouEpisode(
            from: episodeDict,
            fallbackPodcastName: podcastName,
            fallbackArtworkURL: podcastArtwork,
            fallbackPageURL: pageURL
        )
    }

    private static func buildXiaoyuzhouEpisode(
        from episodeDict: [String: Any],
        fallbackPodcastName: String,
        fallbackArtworkURL: URL?,
        fallbackPageURL: URL
    ) -> PodcastEpisode? {
        let enclosureURLString =
            (episodeDict["enclosure"] as? [String: Any])?["url"] as? String
            ?? ((episodeDict["media"] as? [String: Any])?["source"] as? [String: Any])?["url"] as? String
            ?? episodeDict["audioUrl"] as? String

        guard let audioString = enclosureURLString,
              let audioURL = URL(string: audioString) else {
            return nil
        }

        let title = (episodeDict["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? "小宇宙单集"

        let imageString = (episodeDict["image"] as? [String: Any])?["picUrl"] as? String
        let artworkURL = imageString.flatMap { URL(string: $0) } ?? fallbackArtworkURL

        let duration: TimeInterval
        if let d = episodeDict["duration"] as? Double {
            duration = d
        } else if let d = episodeDict["duration"] as? Int {
            duration = TimeInterval(d)
        } else {
            duration = 0
        }

        let shownotes = episodeDict["shownotes"] as? String ?? episodeDict["description"] as? String
        let episodePageURL: URL
        if let eid = episodeDict["eid"] as? String,
           let url = URL(string: "https://www.xiaoyuzhoufm.com/episode/\(eid)") {
            episodePageURL = url
        } else {
            episodePageURL = fallbackPageURL
        }

        return PodcastEpisode(
            title: title,
            podcastName: fallbackPodcastName,
            audioURL: audioURL,
            artworkURL: artworkURL,
            duration: duration,
            sourceType: .xiaoyuzhou,
            sourcePageURL: episodePageURL,
            shownotes: shownotes
        )
    }

    private static func parseOpenGraphFallback(from html: String, pageURL: URL) -> PodcastEpisode? {
        guard let audioString = extractMetaContent(property: "og:audio", from: html),
              let audioURL = URL(string: audioString) else {
            return nil
        }

        let title = extractMetaContent(property: "og:title", from: html) ?? "小宇宙单集"
        let artworkURL = extractMetaContent(property: "og:image", from: html).flatMap { URL(string: $0) }

        return PodcastEpisode(
            title: decodeHTMLEntities(title),
            podcastName: "小宇宙",
            audioURL: audioURL,
            artworkURL: artworkURL,
            duration: 0,
            sourceType: .xiaoyuzhou,
            sourcePageURL: pageURL
        )
    }

    private static func extractMetaContent(property: String, from html: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: property)
        let patterns = [
            #"<meta[^>]*property=["']\#(escaped)["'][^>]*content=["']([^"']+)["'][^>]*>"#,
            #"<meta[^>]*content=["']([^"']+)["'][^>]*property=["']\#(escaped)["'][^>]*>"#
        ]

        let range = NSRange(html.startIndex..., in: html)
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, options: [], range: range),
               match.numberOfRanges >= 2,
               let contentRange = Range(match.range(at: 1), in: html) {
                return String(html[contentRange])
            }
        }
        return nil
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }
}
