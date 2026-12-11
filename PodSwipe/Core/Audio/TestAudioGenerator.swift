import Foundation

enum TestAudioGenerator {
    static let durationSeconds: Int = 600 // 10 minutes
    private static let sampleRate: Int = 16000
    private static let fileName = "podswipe_test_track_10m_v1.wav"

    static func ensureTestTrackEpisode() async throws -> PodcastEpisode {
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let fileURL = cacheDir.appendingPathComponent(fileName)

        if !FileManager.default.fileExists(atPath: fileURL.path) {
            try await Task.detached(priority: .userInitiated) {
                let wavData = generate10MinuteSegmentedTrack()
                try wavData.write(to: fileURL, options: .atomic)
            }.value
        }

        return PodcastEpisode(
            title: "内置 10 分钟分节测试音轨",
            podcastName: "PodSwipe 离线校准 · 每 15s 变和声 / 整分双音提示",
            audioURL: fileURL,
            duration: TimeInterval(durationSeconds),
            sourceType: .builtInTestTrack,
            localAudioPath: fileURL.path,
            shownotes: "每 15 秒切换一次和声根音（C / D / E / G），每整分钟叠加清脆双音标记，方便无网盲测 ±15s / ±30s / ±60s / ±120s 跳转手感。"
        )
    }

    private static func generate10MinuteSegmentedTrack() -> Data {
        let totalSamples = durationSeconds * sampleRate
        var samples = [Int16](repeating: 0, count: totalSamples)

        // 4 distinct chords per minute (every 15s), slightly shifted across minutes for instant orientation.
        let baseRoots: [Double] = [261.63, 293.66, 329.63, 392.00] // C4, D4, E4, G4
        let minuteOffsets: [Double] = [1.0, 1.06, 1.12, 1.19, 1.26, 0.94, 0.89, 0.84, 1.33, 1.41]

        let maxAmp = Double(Int16.max) * 0.24
        let twoPi = 2.0 * Double.pi

        for second in 0..<durationSeconds {
            let minute = second / 60
            let quarterIndex = (second % 60) / 15
            let isQuarterBoundary = (second % 15) == 0
            let isMinuteBoundary = (second % 60) == 0

            let root = baseRoots[quarterIndex] * minuteOffsets[minute % minuteOffsets.count]
            let third = root * 1.25
            let fifth = root * 1.5

            let startSample = second * sampleRate
            for i in 0..<sampleRate {
                let t = Double(i) / Double(sampleRate)
                let globalT = Double(startSample + i) / Double(sampleRate)

                // Soft pulsing pad so playback feels alive and rhythmic
                let pulse = 0.65 + 0.35 * sin(twoPi * 1.0 * t)
                var value = (
                    sin(twoPi * root * globalT) * 0.55 +
                    sin(twoPi * third * globalT) * 0.25 +
                    sin(twoPi * fifth * globalT) * 0.20
                ) * pulse

                // Subtle 15-second section marker chime
                if isQuarterBoundary && t < 0.22 {
                    let env = sin(.pi * (t / 0.22))
                    value += sin(twoPi * (root * 2.0) * t) * env * 0.65
                }

                // Clear double-chime on every full minute boundary
                if isMinuteBoundary {
                    if t < 0.14 {
                        let env = sin(.pi * (t / 0.14))
                        value += sin(twoPi * 880.0 * t) * env * 0.8
                    } else if t >= 0.18 && t < 0.34 {
                        let env = sin(.pi * ((t - 0.18) / 0.16))
                        value += sin(twoPi * 1174.66 * t) * env * 0.85
                    }
                }

                let clamped = max(min(value * maxAmp, Double(Int16.max)), Double(Int16.min))
                samples[startSample + i] = Int16(clamped)
            }
        }

        return WAVEncoder.encodeMono16BitPCM(samples: samples, sampleRate: sampleRate)
    }
}
