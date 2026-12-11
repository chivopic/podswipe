import AVFoundation
import Foundation

@MainActor
final class SeekFeedbackSynthesizer {
    private var activePlayers: [AVAudioPlayer] = []
    private var cachedWAVData: [String: Data] = [:]

    func playFeedback(direction: SwipeDirection, tierIndex: Int) {
        let clampedTier = min(max(tierIndex, 0), 5)
        let key = "\(direction.rawValue)_\(clampedTier)"

        let wavData: Data
        if let cached = cachedWAVData[key] {
            wavData = cached
        } else {
            wavData = Self.synthesizeChirpWAV(direction: direction, tierIndex: clampedTier)
            cachedWAVData[key] = wavData
        }

        // Prune finished players
        activePlayers.removeAll { !$0.isPlaying }

        do {
            let player = try AVAudioPlayer(data: wavData)
            player.volume = 0.28
            player.prepareToPlay()
            player.play()
            activePlayers.append(player)
        } catch {
            // Non-fatal: feedback audio is best-effort
        }
    }

    private static func synthesizeChirpWAV(direction: SwipeDirection, tierIndex: Int) -> Data {
        let sampleRate = 22050
        let noteDuration = 0.042
        let gapDuration = 0.012
        let noteSamples = Int(Double(sampleRate) * noteDuration)
        let gapSamples = Int(Double(sampleRate) * gapDuration)
        let totalSamples = noteSamples * 2 + gapSamples

        // Higher acceleration tier subtly raises pitch so eyes-free user feels the gear shift.
        let tierMultiplier = pow(1.10, Double(tierIndex))
        let firstFreq: Double
        let secondFreq: Double
        switch direction {
        case .forward:
            firstFreq = 520.0 * tierMultiplier
            secondFreq = 680.0 * tierMultiplier
        case .backward:
            firstFreq = 540.0 * tierMultiplier
            secondFreq = 400.0 * tierMultiplier
        }

        var pcm = [Int16](repeating: 0, count: totalSamples)
        let amplitude = 0.65 * Double(Int16.max)

        func renderNote(offset: Int, frequency: Double) {
            for i in 0..<noteSamples {
                let progress = Double(i) / Double(noteSamples)
                // Smooth sine-squared envelope avoids clicks/pops
                let envelope = sin(.pi * progress)
                let t = Double(i) / Double(sampleRate)
                let wave = sin(2.0 * .pi * frequency * t) * 0.85
                    + sin(2.0 * .pi * (frequency * 2.0) * t) * 0.15
                let sample = Int16(max(min(wave * envelope * amplitude, Double(Int16.max)), Double(Int16.min)))
                pcm[offset + i] = sample
            }
        }

        renderNote(offset: 0, frequency: firstFreq)
        renderNote(offset: noteSamples + gapSamples, frequency: secondFreq)

        return WAVEncoder.encodeMono16BitPCM(samples: pcm, sampleRate: sampleRate)
    }
}

enum WAVEncoder {
    static func encodeMono16BitPCM(samples: [Int16], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataSize = UInt32(samples.count * MemoryLayout<Int16>.size)
        let chunkSize = 36 + dataSize

        var data = Data(capacity: Int(44 + dataSize))
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        data.appendLittleEndian(chunkSize)
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(UInt16(1)) // PCM
        data.appendLittleEndian(numChannels)
        data.appendLittleEndian(UInt32(sampleRate))
        data.appendLittleEndian(byteRate)
        data.appendLittleEndian(blockAlign)
        data.appendLittleEndian(bitsPerSample)
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        data.appendLittleEndian(dataSize)

        samples.withUnsafeBufferPointer { buffer in
            if let base = buffer.baseAddress {
                let raw = UnsafeRawBufferPointer(start: base, count: Int(dataSize))
                data.append(contentsOf: raw)
            }
        }
        return data
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
