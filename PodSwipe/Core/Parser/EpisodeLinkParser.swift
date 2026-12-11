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
            return "请粘贴音频直链或小宇宙单集分享文案"
        case .invalidURL:
            return "未能从输入内容中识别出有效链接"
        case .unsupportedLink(let host):
            return "暂不支持该链接（\(host)），Phase 1 支持音频直链与小宇宙单集链接"
        case .networkFailure(let message):
            return "抓取页面失败：\(message)"
        case .audioNotFound:
            return "未能从页面中提取到可播放音频地址"
        }
    }
}

struct EpisodeLinkParser: Sendable {
    static let mobileSafariUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

    static let xiaoyuzhouReferer = "https://www.xiaoyuzhoufm.com/"

    private static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "wav", "ogg", "opus", "flac", "m3u8", "mp4"
    ]

    func resolve(input: String, session: URLSession = .shared) async throws -> PodcastEpisode {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw EpisodeParseError.emptyInput
        }

        guard let url = Self.extractURL(from: trimmed) else {
            throw EpisodeParseError.invalidURL
        }

        if Self.isDirectAudioURL(url) {
            let inferredTitle = url.deletingPathExtension().lastPathComponent
            let title = inferredTitle.isEmpty ? "音频直链" : inferredTitle
            let source: EpisodeSourceType = Self.isXiaoyuzhouMediaHost(url) ? .xiaoyuzhou : .directURL
            return PodcastEpisode(
                title: title,
                podcastName: url.host ?? "直链音频",
                audioURL: url,
                sourceType: source,
                sourcePageURL: url
            )
        }

        if Self.isXiaoyuzhouEpisodeURL(url) {
            var request = URLRequest(url: url)
            request.setValue(Self.mobileSafariUserAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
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

            guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) else {
                throw EpisodeParseError.audioNotFound
            }

            return try Self.parseXiaoyuzhouHTML(html, pageURL: url)
        }

        throw EpisodeParseError.unsupportedLink(url.host ?? url.absoluteString)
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
        let isXYZHost = host.contains("xiaoyuzhoufm.com")
        let isEpisodePath = url.path.lowercased().contains("/episode/")
        return isXYZHost && isEpisodePath
    }

    static func parseXiaoyuzhouHTML(_ html: String, pageURL: URL) throws -> PodcastEpisode {
        if let episode = parseNextDataJSON(from: html, pageURL: pageURL) {
            return episode
        }
        if let episode = parseOpenGraphFallback(from: html, pageURL: pageURL) {
            return episode
        }
        throw EpisodeParseError.audioNotFound
    }

    private static func parseNextDataJSON(from html: String, pageURL: URL) -> PodcastEpisode? {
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
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let props = root["props"] as? [String: Any],
              let pageProps = props["pageProps"] as? [String: Any],
              let episodeDict = pageProps["episode"] as? [String: Any] else {
            return nil
        }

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
        let podcastDict = episodeDict["podcast"] as? [String: Any]
        let podcastName = (podcastDict?["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? "小宇宙"

        let imageString =
            (episodeDict["image"] as? [String: Any])?["picUrl"] as? String
            ?? (podcastDict?["image"] as? [String: Any])?["picUrl"] as? String
        let artworkURL = imageString.flatMap { URL(string: $0) }

        let duration: TimeInterval
        if let d = episodeDict["duration"] as? Double {
            duration = d
        } else if let d = episodeDict["duration"] as? Int {
            duration = TimeInterval(d)
        } else {
            duration = 0
        }

        let shownotes = episodeDict["shownotes"] as? String ?? episodeDict["description"] as? String

        return PodcastEpisode(
            title: title,
            podcastName: podcastName,
            audioURL: audioURL,
            artworkURL: artworkURL,
            duration: duration,
            sourceType: .xiaoyuzhou,
            sourcePageURL: pageURL,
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
