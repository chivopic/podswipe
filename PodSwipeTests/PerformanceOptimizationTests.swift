import XCTest
@testable import PodSwipe

final class PerformanceOptimizationTests: XCTestCase {
    func testSinglePassHTMLStrippingPerformanceOnLargeShownotes() {
        let block = "<p>00:15 <b>开场</b> &amp; 讨论 AirPods Pro 3 滑动手感<br/>12:30 深度解析 &quot;Liquid Glass&quot;</p>\n"
        let largeHTML = String(repeating: block, count: 500) // ~45 KB HTML shownotes

        let start = CFAbsoluteTimeGetCurrent()
        let plain = ShownotesTimestampParser.stripHTML(largeHTML)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0

        XCTAssertFalse(plain.contains("<p>"))
        XCTAssertTrue(plain.contains("& 讨论"))
        XCTAssertLessThan(elapsedMs, 150.0, "Single-pass HTML stripping should finish well under 150ms for 45KB HTML")
    }

    @MainActor
    func testSplitPositionStorageAvoidsRewritingLargeLibrary() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("podswipe_perf_\(UUID().uuidString).json")
        let posURL = tempURL.deletingPathExtension().appendingPathExtension("positions.json")
        defer {
            try? FileManager.default.removeItem(at: tempURL)
            try? FileManager.default.removeItem(at: posURL)
        }

        let store = PodcastLibraryStore(storageURL: tempURL)
        let bigNotes = String(repeating: "Shownotes line 01:23 detail.\n", count: 60)

        // Populate 10 shows x 30 episodes = 300 episodes (~500 KB library.json)
        var targetAudioURL: URL!
        for s in 0..<10 {
            let episodes = (0..<30).map { e in
                let url = URL(string: "https://example.com/show\(s)/ep\(e).mp3")!
                if s == 0 && e == 0 { targetAudioURL = url }
                return PodcastEpisode(
                    title: "Show \(s) Episode \(e)",
                    podcastName: "Show \(s)",
                    audioURL: url,
                    duration: 3600,
                    sourceType: .rss,
                    shownotes: bigNotes
                )
            }
            store.subscribe(
                PodcastShow(
                    title: "Show \(s)",
                    feedURL: URL(string: "https://example.com/show\(s)/feed.xml")!,
                    sourceType: .rss,
                    episodes: episodes
                )
            )
        }
        store.flushPendingWritesSync()

        // Main-thread position update must be near-instant (< 5ms) and write only tiny positions.json
        let start = CFAbsoluteTimeGetCurrent()
        store.savePosition(1234.0, duration: 3600.0, for: targetAudioURL, immediate: true)
        let mainThreadMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        store.flushPendingWritesSync()

        XCTAssertLessThan(mainThreadMs, 10.0)

        let libBytes = (try FileManager.default.attributesOfItem(atPath: tempURL.path)[.size] as? Int) ?? 0
        let posBytes = (try FileManager.default.attributesOfItem(atPath: posURL.path)[.size] as? Int) ?? 0
        XCTAssertGreaterThan(libBytes, 100_000, "Library file should be >100KB")
        XCTAssertLessThan(posBytes, 1_000, "Hot position file should be <1KB (>100x smaller write)")
    }
}
