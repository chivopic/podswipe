import XCTest
@testable import PodSwipe

final class Phase2FeaturesTests: XCTestCase {
    func testApplePodcastsURLIDExtraction() {
        let cnURL = URL(string: "https://podcasts.apple.com/cn/podcast/%E7%BA%B5%E6%A8%AA%E5%9B%9B%E6%B5%B7/id1638025958")!
        XCTAssertTrue(ApplePodcastsService.isApplePodcastsURL(cnURL))
        XCTAssertEqual(ApplePodcastsService.extractPodcastID(from: cnURL), "1638025958")

        let usURL = URL(string: "https://podcasts.apple.com/us/podcast/huberman-lab/id1545953110?i=1000600000")!
        XCTAssertEqual(ApplePodcastsService.extractPodcastID(from: usURL), "1545953110")
    }

    func testXiaoyuzhouPodcastMultiEpisodeHTMLParsing() throws {
        let html = """
        <html><body>
        <script id="__NEXT_DATA__" type="application/json">
        {
          "props": {
            "pageProps": {
              "podcast": {
                "title": "独立开发电台",
                "author": "Chiv",
                "description": "聊独立开发与效率工具",
                "image": { "picUrl": "https://image.xyzcdn.net/show.jpg" },
                "episodes": [
                  {
                    "eid": "ep002",
                    "title": "EP2 耳机柄交互探索",
                    "duration": 1800,
                    "enclosure": { "url": "https://media.xyzcdn.net/ep2.m4a" },
                    "shownotes": "01:00 开场\\n10:30 核心原理"
                  },
                  {
                    "eid": "ep001",
                    "title": "EP1 为什么做播客 App",
                    "duration": 1200,
                    "enclosure": { "url": "https://media.xyzcdn.net/ep1.m4a" }
                  }
                ]
              }
            }
          }
        }
        </script>
        </body></html>
        """
        let pageURL = URL(string: "https://www.xiaoyuzhoufm.com/podcast/654321")!
        let show = try EpisodeLinkParser.parseXiaoyuzhouPodcastHTML(html, pageURL: pageURL)

        XCTAssertEqual(show.title, "独立开发电台")
        XCTAssertEqual(show.author, "Chiv")
        XCTAssertEqual(show.sourceType, .xiaoyuzhou)
        XCTAssertEqual(show.episodes.count, 2)
        XCTAssertEqual(show.episodes[0].audioURL.absoluteString, "https://media.xyzcdn.net/ep2.m4a")
        XCTAssertTrue(show.episodes[0].requiresXiaoyuzhouHeaders)
        XCTAssertEqual(show.episodes[0].sourcePageURL?.absoluteString, "https://www.xiaoyuzhoufm.com/episode/ep002")
    }

    func testClipboardLinkDetection() {
        let xyzEp = EpisodeLinkParser.detectRecognizableLink(in: "分享单集 https://www.xiaoyuzhoufm.com/episode/abc123")
        XCTAssertEqual(xyzEp?.label, "检测到小宇宙单集链接")

        let xyzShow = EpisodeLinkParser.detectRecognizableLink(in: "推荐节目 https://www.xiaoyuzhoufm.com/podcast/xyz789")
        XCTAssertEqual(xyzShow?.label, "检测到小宇宙播客主页")

        let apple = EpisodeLinkParser.detectRecognizableLink(in: "https://podcasts.apple.com/cn/podcast/foo/id123456")
        XCTAssertEqual(apple?.label, "检测到 Apple Podcasts 播客")

        let rss = EpisodeLinkParser.detectRecognizableLink(in: "https://example.com/podcast/feed.xml")
        XCTAssertEqual(rss?.label, "检测到 RSS 订阅链接")

        let unrelated = EpisodeLinkParser.detectRecognizableLink(in: "今天天气不错 https://example.com/about")
        XCTAssertNil(unrelated)
    }

    func testShownotesTimestampExtraction() {
        let html = """
        <p>本期时间轴：</p>
        <p>00:15 为什么需要盲操快进</p>
        <p>12:30 AirPods Pro 3 5% 步进实测</p>
        <p>1:05:40 展望 Phase 3</p>
        <p>无效时间 12:99 不应被匹配</p>
        """
        let matches = ShownotesTimestampParser.extractTimestamps(from: html)
        XCTAssertEqual(matches.count, 3)
        XCTAssertEqual(matches[0].label, "00:15")
        XCTAssertEqual(matches[0].seconds, 15)
        XCTAssertEqual(matches[1].label, "12:30")
        XCTAssertEqual(matches[1].seconds, 750)
        XCTAssertEqual(matches[2].label, "1:05:40")
        XCTAssertEqual(matches[2].seconds, 3940)
    }

    @MainActor
    func testLibraryStorePersistenceAndResumePosition() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("podswipe_test_\(UUID().uuidString).json")
        let posURL = tempURL.deletingPathExtension().appendingPathExtension("positions.json")
        defer {
            try? FileManager.default.removeItem(at: tempURL)
            try? FileManager.default.removeItem(at: posURL)
        }

        let audioURL = URL(string: "https://example.com/ep1.mp3")!
        let episode = PodcastEpisode(
            title: "EP 1",
            podcastName: "Test Show",
            audioURL: audioURL,
            duration: 600,
            sourceType: .rss
        )
        let show = PodcastShow(
            title: "Test Show",
            author: "Host",
            feedURL: URL(string: "https://example.com/feed.xml")!,
            sourceType: .rss,
            episodes: [episode]
        )

        let store1 = PodcastLibraryStore(storageURL: tempURL)
        store1.subscribe(show)
        store1.recordPlayedEpisode(episode)
        store1.savePosition(145.0, duration: 600.0, for: audioURL, immediate: true)
        store1.flushPendingWritesSync()

        // Reload from disk in a brand new instance
        let store2 = PodcastLibraryStore(storageURL: tempURL)
        XCTAssertEqual(store2.shows.count, 1)
        XCTAssertEqual(store2.shows.first?.title, "Test Show")
        XCTAssertEqual(store2.savedPosition(for: audioURL), 145.0, accuracy: 0.1)

        // Reaching near end clears saved position
        store2.savePosition(598.0, duration: 600.0, for: audioURL, immediate: true)
        store2.flushPendingWritesSync()
        XCTAssertEqual(store2.savedPosition(for: audioURL), 0)
    }

    func testApplePodcastsLookupEpisodeFallbackDecoding() throws {
        let json = """
        {
          "resultCount": 2,
          "results": [
            {
              "wrapperType": "track",
              "kind": "podcast",
              "collectionId": 1634356920,
              "collectionName": "张小珺Jùn｜商业访谈录",
              "artistName": "张小珺",
              "feedUrl": "https://feed.xyzfm.space/dk4yh3pkpjp3",
              "artworkUrl600": "https://is1-ssl.mzstatic.com/cover.jpg"
            },
            {
              "wrapperType": "podcastEpisode",
              "kind": "podcast-episode",
              "trackName": "160. 齐俊元第二次创业的4小时访谈",
              "episodeUrl": "https://dts-api.xiaoyuzhoufm.com/track/demo/ep160.m4a",
              "trackTimeMillis": 16307000,
              "description": "00:10 开场\\n12:30 创业复盘",
              "releaseDate": "2026-12-11T00:00:00Z"
            }
          ]
        }
        """

        let show = try ApplePodcastsService.decodeLookupShow(
            from: Data(json.utf8),
            podcastID: 1634356920
        )
        XCTAssertEqual(show.title, "张小珺Jùn｜商业访谈录")
        XCTAssertEqual(show.applePodcastID, 1634356920)
        XCTAssertEqual(show.episodes.count, 1)
        XCTAssertEqual(show.episodes[0].duration, 16307, accuracy: 0.1)
        XCTAssertTrue(show.episodes[0].requiresXiaoyuzhouHeaders)
    }
}
