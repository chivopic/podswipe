import XCTest
@testable import PodSwipe

final class RSSFeedParserTests: XCTestCase {
    func testParseStandardRSS2AndITunesTags() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:content="http://purl.org/rss/1.0/modules/content/">
          <channel>
            <title>声东击西</title>
            <itunes:author>徐涛</itunes:author>
            <description><![CDATA[<p>一档深度科技与社会播客。</p>]]></description>
            <itunes:image href="https://example.com/show-cover.jpg"/>
            <item>
              <title>#300 聊一聊 AI 时代的硬件交互</title>
              <enclosure url="https://cdn.example.com/ep300.mp3" type="audio/mpeg"/>
              <itunes:duration>01:05:30</itunes:duration>
              <itunes:image href="https://example.com/ep300.jpg"/>
              <pubDate>Fri, 11 Dec 2026 08:00:00 +0800</pubDate>
              <content:encoded><![CDATA[<p>00:30 开场</p><p>15:20 AirPods 滑动控进度</p>]]></content:encoded>
            </item>
            <item>
              <title>#299 短单集测试</title>
              <enclosure url="https://cdn.example.com/ep299.m4a" type="audio/mp4"/>
              <itunes:duration>2700</itunes:duration>
              <description>纯文本简介 05:10 重点</description>
            </item>
          </channel>
        </rss>
        """

        let parser = RSSFeedParser()
        let feedURL = URL(string: "https://example.com/feed.xml")!
        let show = try parser.parse(data: Data(xml.utf8), feedURL: feedURL)

        XCTAssertEqual(show.title, "声东击西")
        XCTAssertEqual(show.author, "徐涛")
        XCTAssertEqual(show.summary, "一档深度科技与社会播客。")
        XCTAssertEqual(show.artworkURL?.absoluteString, "https://example.com/show-cover.jpg")
        XCTAssertEqual(show.episodes.count, 2)

        let first = show.episodes[0]
        XCTAssertEqual(first.title, "#300 聊一聊 AI 时代的硬件交互")
        XCTAssertEqual(first.audioURL.absoluteString, "https://cdn.example.com/ep300.mp3")
        XCTAssertEqual(first.duration, 3930)
        XCTAssertEqual(first.artworkURL?.absoluteString, "https://example.com/ep300.jpg")
        XCTAssertTrue(first.shownotes?.contains("15:20") == true)

        let second = show.episodes[1]
        XCTAssertEqual(second.duration, 2700)
        XCTAssertEqual(second.artworkURL?.absoluteString, "https://example.com/show-cover.jpg")
    }

    func testDurationParsingVariants() {
        XCTAssertEqual(RSSFeedParser.parseDuration("3661"), 3661)
        XCTAssertEqual(RSSFeedParser.parseDuration("45:30"), 2730)
        XCTAssertEqual(RSSFeedParser.parseDuration("1:02:03"), 3723)
        XCTAssertEqual(RSSFeedParser.parseDuration(""), 0)
    }

    func testInvalidXMLThrowsError() {
        let parser = RSSFeedParser()
        let feedURL = URL(string: "https://example.com/broken.xml")!
        XCTAssertThrowsError(try parser.parse(data: Data("not xml at all".utf8), feedURL: feedURL))
    }
}
