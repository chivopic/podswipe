import Foundation

enum RSSParseError: LocalizedError, Equatable {
    case invalidXML
    case nonXMLResponse
    case missingChannel
    case networkFailure(String)

    var errorDescription: String? {
        switch self {
        case .invalidXML:
            return "RSS XML 格式无效"
        case .nonXMLResponse:
            return "该 RSS 地址返回了网页或访问受限页面，非标准 RSS 源"
        case .missingChannel:
            return "未在 RSS 中找到有效的播客频道信息"
        case .networkFailure(let detail):
            return "拉取 RSS 失败：\(detail)"
        }
    }
}

private actor RSSShowCache {
    struct Entry {
        let show: PodcastShow
        let expiresAt: Date
    }

    private var entries: [URL: Entry] = [:]
    private let ttl: TimeInterval = 300 // 5 minutes

    func get(_ url: URL) -> PodcastShow? {
        guard let entry = entries[url], entry.expiresAt > Date() else {
            entries.removeValue(forKey: url)
            return nil
        }
        return entry.show
    }

    func set(_ show: PodcastShow, for url: URL) {
        entries[url] = Entry(show: show, expiresAt: Date().addingTimeInterval(ttl))
    }

    func invalidate(_ url: URL) {
        entries.removeValue(forKey: url)
    }
}

struct RSSFeedParser: Sendable {
    private static let cache = RSSShowCache()

    func fetchAndParse(
        feedURL: URL,
        forceRefresh: Bool = false,
        session: URLSession = .shared
    ) async throws -> PodcastShow {
        if !forceRefresh, let cached = await Self.cache.get(feedURL) {
            return cached
        }

        var request = URLRequest(url: feedURL)
        request.setValue("PodSwipe/1.0 (iOS Podcast Player)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/rss+xml, application/xml, text/xml;q=0.9, */*;q=0.5", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw RSSParseError.networkFailure(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw RSSParseError.networkFailure("HTTP \(http.statusCode)")
        }

        // Parse off MainActor so multi-MB RSS feeds never hitch UI scrolling.
        let show = try await Task.detached(priority: .userInitiated) {
            try Self.parseSync(data: data, feedURL: feedURL)
        }.value

        await Self.cache.set(show, for: feedURL)
        return show
    }

    func parse(data: Data, feedURL: URL) throws -> PodcastShow {
        try Self.parseSync(data: data, feedURL: feedURL)
    }

    private static func parseSync(data: Data, feedURL: URL) throws -> PodcastShow {
        if looksLikeHTMLPage(data) {
            throw RSSParseError.nonXMLResponse
        }

        let sanitized = sanitizeXMLData(data)
        let delegate = RSSXMLParserDelegate(feedURL: feedURL)
        let xmlParser = XMLParser(data: sanitized)
        xmlParser.delegate = delegate
        xmlParser.shouldProcessNamespaces = false
        let ok = xmlParser.parse()
        if !ok && delegate.episodes.isEmpty && delegate.channelTitle.isEmpty {
            throw RSSParseError.invalidXML
        }
        return try delegate.buildShow()
    }

    /// Detects HTML error/403 pages (e.g. feed.xyzfm.space returning HTTP 200 HTML) quickly from the first 512 bytes.
    static func looksLikeHTMLPage(_ data: Data) -> Bool {
        let prefix = data.prefix(512)
        guard let head = String(data: prefix, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        return head.hasPrefix("<!doctype html") || head.hasPrefix("<html")
    }

    /// Strips UTF-8 BOM, leading whitespace before `<?xml` / `<rss`, and illegal XML 1.0 control characters
    /// with a zero-copy fast path when the feed is already clean.
    static func sanitizeXMLData(_ data: Data) -> Data {
        guard !data.isEmpty else { return data }

        var startIndex = data.startIndex
        // Strip UTF-8 BOM (EF BB BF)
        if data.count >= 3,
           data[startIndex] == 0xEF,
           data[data.index(startIndex, offsetBy: 1)] == 0xBB,
           data[data.index(startIndex, offsetBy: 2)] == 0xBF {
            startIndex = data.index(startIndex, offsetBy: 3)
        }
        // Skip leading ASCII whitespace before XML declaration
        while startIndex < data.endIndex {
            let b = data[startIndex]
            if b == 0x20 || b == 0x0A || b == 0x0D || b == 0x09 {
                startIndex = data.index(after: startIndex)
            } else {
                break
            }
        }

        // Fast scan for illegal XML 1.0 control bytes (0x00–0x08, 0x0B, 0x0C, 0x0E–0x1F)
        var hasIllegalControl = false
        for byte in data[startIndex...] {
            if byte < 0x20 && byte != 0x09 && byte != 0x0A && byte != 0x0D {
                hasIllegalControl = true
                break
            }
        }

        if !hasIllegalControl {
            return startIndex == data.startIndex ? data : data.subdata(in: startIndex..<data.endIndex)
        }

        var cleaned = Data()
        cleaned.reserveCapacity(data.distance(from: startIndex, to: data.endIndex))
        for byte in data[startIndex...] {
            if byte >= 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D {
                cleaned.append(byte)
            }
        }
        return cleaned
    }

    static func parseDuration(_ raw: String) -> TimeInterval {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }

        if let seconds = Double(trimmed) {
            return max(0, seconds)
        }

        let parts = trimmed.split(separator: ":").compactMap { Double($0) }
        switch parts.count {
        case 2:
            return max(0, parts[0] * 60 + parts[1])
        case 3:
            return max(0, parts[0] * 3600 + parts[1] * 60 + parts[2])
        default:
            return 0
        }
    }
}

private final class RSSXMLParserDelegate: NSObject, XMLParserDelegate {
    private let feedURL: URL

    var channelTitle = ""
    private var channelAuthor = ""
    private var channelSummary = ""
    private var channelArtworkURL: URL?
    private var insideChannel = false
    private var insideItem = false
    private var insideChannelImage = false

    private var currentElement = ""
    private var currentText = ""

    // Current item fields
    private var itemTitle = ""
    private var itemAudioURL: URL?
    private var itemArtworkURL: URL?
    private var itemDuration: TimeInterval = 0
    private var itemDescription = ""
    private var itemContentEncoded = ""
    private var itemPubDate: Date?

    var episodes: [PodcastEpisode] = []

    // Instance-local formatters avoid cross-thread lock contention when parsing on background threads.
    private let dateFormatters: [DateFormatter] = {
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "dd MMM yyyy HH:mm:ss Z",
            "yyyy-MM-dd'T'HH:mm:ssZ"
        ]
        return formats.map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = fmt
            return df
        }
    }()

    init(feedURL: URL) {
        self.feedURL = feedURL
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = elementName.lowercased()
        currentElement = name
        currentText = ""

        if name == "channel" {
            insideChannel = true
        } else if name == "item" {
            insideItem = true
            itemTitle = ""
            itemAudioURL = nil
            itemArtworkURL = nil
            itemDuration = 0
            itemDescription = ""
            itemContentEncoded = ""
            itemPubDate = nil
        } else if name == "image" && !insideItem {
            insideChannelImage = true
        } else if name == "enclosure" && insideItem {
            if let urlStr = attributeDict["url"], let url = URL(string: urlStr) {
                let type = (attributeDict["type"] ?? "").lowercased()
                if type.isEmpty || type.hasPrefix("audio") || EpisodeLinkParser.isDirectAudioURL(url) {
                    itemAudioURL = url
                }
            }
        } else if name == "itunes:image" {
            if let href = attributeDict["href"], let url = URL(string: href) {
                if insideItem {
                    itemArtworkURL = url
                } else {
                    channelArtworkURL = url
                }
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) {
            currentText += text
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = elementName.lowercased()
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if insideItem {
            switch name {
            case "title":
                if !trimmed.isEmpty { itemTitle = trimmed }
            case "itunes:duration":
                itemDuration = RSSFeedParser.parseDuration(trimmed)
            case "description", "itunes:summary":
                if itemDescription.isEmpty && !trimmed.isEmpty {
                    itemDescription = trimmed
                }
            case "content:encoded":
                if !trimmed.isEmpty { itemContentEncoded = trimmed }
            case "pubdate":
                itemPubDate = parseDate(trimmed)
            case "item":
                if let audioURL = itemAudioURL {
                    let notes = itemContentEncoded.isEmpty ? itemDescription : itemContentEncoded
                    let episode = PodcastEpisode(
                        title: itemTitle.isEmpty ? "未命名单集" : itemTitle,
                        podcastName: channelTitle.isEmpty ? (feedURL.host ?? "RSS 播客") : channelTitle,
                        audioURL: audioURL,
                        artworkURL: itemArtworkURL ?? channelArtworkURL,
                        duration: itemDuration,
                        sourceType: .rss,
                        sourcePageURL: feedURL,
                        shownotes: notes.isEmpty ? nil : notes,
                        createdAt: itemPubDate ?? Date()
                    )
                    episodes.append(episode)
                }
                insideItem = false
            default:
                break
            }
        } else if insideChannel {
            if insideChannelImage {
                if name == "url", channelArtworkURL == nil, let url = URL(string: trimmed) {
                    channelArtworkURL = url
                } else if name == "image" {
                    insideChannelImage = false
                }
            } else {
                switch name {
                case "title":
                    if channelTitle.isEmpty && !trimmed.isEmpty { channelTitle = trimmed }
                case "itunes:author", "author":
                    if channelAuthor.isEmpty && !trimmed.isEmpty { channelAuthor = trimmed }
                case "description", "itunes:summary":
                    if channelSummary.isEmpty && !trimmed.isEmpty { channelSummary = trimmed }
                case "channel":
                    insideChannel = false
                default:
                    break
                }
            }
        }

        currentText = ""
    }

    func buildShow() throws -> PodcastShow {
        guard !channelTitle.isEmpty || !episodes.isEmpty else {
            throw RSSParseError.missingChannel
        }

        let resolvedTitle = channelTitle.isEmpty ? (feedURL.host ?? "RSS 播客") : channelTitle
        let fixedEpisodes = episodes.map { ep -> PodcastEpisode in
            var copy = ep
            if copy.podcastName.isEmpty { copy.podcastName = resolvedTitle }
            if copy.artworkURL == nil { copy.artworkURL = channelArtworkURL }
            return copy
        }

        return PodcastShow(
            title: resolvedTitle,
            author: channelAuthor,
            summary: ShownotesTimestampParser.stripHTML(channelSummary),
            artworkURL: channelArtworkURL,
            feedURL: feedURL,
            sourceType: .rss,
            sourcePageURL: feedURL,
            episodes: fixedEpisodes
        )
    }

    private func parseDate(_ raw: String) -> Date? {
        for formatter in dateFormatters {
            if let date = formatter.date(from: raw) {
                return date
            }
        }
        return nil
    }
}
