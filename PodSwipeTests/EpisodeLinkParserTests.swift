import XCTest
@testable import PodSwipe

final class EpisodeLinkParserTests: XCTestCase {
    func testExtractURLFromChineseShareText() {
        let shareText = "推荐收听「Vol.42 聊聊 AirPods Pro 3 交互」https://www.xiaoyuzhoufm.com/episode/66f1234567890abcdef12345?s=eyJ1IjoiMTIzIn0=）分享自 @小宇宙"
        let extracted = EpisodeLinkParser.extractURL(from: shareText)
        XCTAssertEqual(
            extracted?.absoluteString,
            "https://www.xiaoyuzhoufm.com/episode/66f1234567890abcdef12345?s=eyJ1IjoiMTIzIn0="
        )
    }

    func testDirectAudioURLDetectionAndXiaoyuzhouHeaders() {
        let mp3URL = URL(string: "https://example.com/audio/sample-ep1.mp3")!
        XCTAssertTrue(EpisodeLinkParser.isDirectAudioURL(mp3URL))

        let xyzCDN = URL(string: "https://media.xyzcdn.net/abc123/test-track.m4a")!
        XCTAssertTrue(EpisodeLinkParser.isDirectAudioURL(xyzCDN))
        XCTAssertTrue(EpisodeLinkParser.isXiaoyuzhouMediaHost(xyzCDN))

        let ep = PodcastEpisode(
            title: "CDN Test",
            podcastName: "XYZ",
            audioURL: xyzCDN,
            sourceType: .directURL
        )
        XCTAssertTrue(ep.requiresXiaoyuzhouHeaders)
    }

    func testParseXiaoyuzhouNextDataHTML() throws {
        let html = """
        <!DOCTYPE html>
        <html>
        <head><title>小宇宙</title></head>
        <body>
        <script id="__NEXT_DATA__" type="application/json">
        {
          "props": {
            "pageProps": {
              "episode": {
                "title": "第 100 期：独立开发与音频工程",
                "duration": 3620,
                "shownotes": "00:15 开场\\n12:30 音频拦截原理",
                "enclosure": {
                  "url": "https://media.xyzcdn.net/ep100/audio.m4a"
                },
                "image": {
                  "picUrl": "https://image.xyzcdn.net/cover.jpg"
                },
                "podcast": {
                  "title": "代码电台"
                }
              }
            }
          }
        }
        </script>
        </body>
        </html>
        """
        let pageURL = URL(string: "https://www.xiaoyuzhoufm.com/episode/ep100")!
        let episode = try EpisodeLinkParser.parseXiaoyuzhouHTML(html, pageURL: pageURL)

        XCTAssertEqual(episode.title, "第 100 期：独立开发与音频工程")
        XCTAssertEqual(episode.podcastName, "代码电台")
        XCTAssertEqual(episode.audioURL.absoluteString, "https://media.xyzcdn.net/ep100/audio.m4a")
        XCTAssertEqual(episode.artworkURL?.absoluteString, "https://image.xyzcdn.net/cover.jpg")
        XCTAssertEqual(episode.duration, 3620)
        XCTAssertEqual(episode.sourceType, .xiaoyuzhou)
        XCTAssertTrue(episode.requiresXiaoyuzhouHeaders)
        XCTAssertNotNil(episode.shownotes)
    }

    func testParseXiaoyuzhouOpenGraphFallback() throws {
        let html = """
        <html>
        <head>
          <meta property="og:title" content="兜底测试单集 &amp; 音频">
          <meta content="https://media.xyzcdn.net/fallback/ep.mp3" property="og:audio">
          <meta property="og:image" content="https://image.xyzcdn.net/og.png">
        </head>
        <body></body>
        </html>
        """
        let pageURL = URL(string: "https://www.xiaoyuzhoufm.com/episode/fallback")!
        let episode = try EpisodeLinkParser.parseXiaoyuzhouHTML(html, pageURL: pageURL)

        XCTAssertEqual(episode.title, "兜底测试单集 & 音频")
        XCTAssertEqual(episode.audioURL.absoluteString, "https://media.xyzcdn.net/fallback/ep.mp3")
        XCTAssertEqual(episode.artworkURL?.absoluteString, "https://image.xyzcdn.net/og.png")
        XCTAssertEqual(episode.sourceType, .xiaoyuzhou)
    }

    func testParseHTMLWithoutAudioThrowsAudioNotFound() {
        let html = "<html><head><title>Empty</title></head><body>No audio here</body></html>"
        let pageURL = URL(string: "https://www.xiaoyuzhoufm.com/episode/empty")!
        XCTAssertThrowsError(try EpisodeLinkParser.parseXiaoyuzhouHTML(html, pageURL: pageURL)) { error in
            XCTAssertEqual(error as? EpisodeParseError, .audioNotFound)
        }
    }
}
