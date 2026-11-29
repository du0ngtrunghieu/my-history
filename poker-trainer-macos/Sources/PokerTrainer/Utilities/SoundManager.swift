import AppKit
import Foundation

/// Synthesizes crisp lightweight PCM WAV sound effects in memory without external audio assets.
@MainActor
final class SoundManager {
    static let shared = SoundManager()

    enum SoundEffect {
        case deal
        case chip
        case check
        case fold
        case win
    }

    private var cachedSounds: [SoundEffect: Data] = [:]

    private init() {
        cachedSounds[.deal] = makeToneData(frequencies: [620, 480], duration: 0.055, volume: 0.18)
        cachedSounds[.chip] = makeToneData(frequencies: [1950, 2400], duration: 0.065, volume: 0.20)
        cachedSounds[.check] = makeToneData(frequencies: [220, 170], duration: 0.065, volume: 0.24)
        cachedSounds[.fold] = makeToneData(frequencies: [310, 190], duration: 0.075, volume: 0.16)
        cachedSounds[.win] = makeChordData(frequencies: [523.25, 659.25, 783.99, 1046.5], duration: 0.26, volume: 0.20)
    }

    func play(_ effect: SoundEffect, enabled: Bool) {
        guard enabled, let data = cachedSounds[effect] else { return }
        if let sound = NSSound(data: data) {
            sound.play()
        }
    }

    private func makeToneData(frequencies: [Double], duration: Double, volume: Double) -> Data {
        let sampleRate = 22050
        let totalSamples = Int(Double(sampleRate) * duration)
        var pcm = [Int16](repeating: 0, count: totalSamples)
        let split = max(1, totalSamples / max(1, frequencies.count))

        for i in 0..<totalSamples {
            let freqIdx = min(frequencies.count - 1, i / split)
            let freq = frequencies[freqIdx]
            let t = Double(i) / Double(sampleRate)
            let env = exp(-t * 28.0)
            let sample = sin(2.0 * .pi * freq * t) * env * volume
            pcm[i] = Int16(max(-32767, min(32767, sample * 32767.0)))
        }
        return encodeWAV(pcm: pcm, sampleRate: sampleRate)
    }

    private func makeChordData(frequencies: [Double], duration: Double, volume: Double) -> Data {
        let sampleRate = 22050
        let totalSamples = Int(Double(sampleRate) * duration)
        var pcm = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            let env = exp(-t * 8.5)
            var sum = 0.0
            for (idx, f) in frequencies.enumerated() {
                let startOffset = Double(idx) * 0.04
                if t >= startOffset {
                    sum += sin(2.0 * .pi * f * (t - startOffset))
                }
            }
            let sample = (sum / Double(frequencies.count)) * env * volume
            pcm[i] = Int16(max(-32767, min(32767, sample * 32767.0)))
        }
        return encodeWAV(pcm: pcm, sampleRate: sampleRate)
    }

    private func encodeWAV(pcm: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        let dataSize = UInt32(pcm.count * 2)
        let chunkSize = UInt32(36) + dataSize
        let sr = UInt32(sampleRate)
        let byteRate = sr * 2

        data.append(contentsOf: "RIFF".utf8)
        appendLE(&data, chunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE(&data, UInt32(16))      // PCM chunk size
        appendLE(&data, UInt16(1))       // AudioFormat = PCM
        appendLE(&data, UInt16(1))       // Mono
        appendLE(&data, sr)
        appendLE(&data, byteRate)
        appendLE(&data, UInt16(2))       // BlockAlign
        appendLE(&data, UInt16(16))      // BitsPerSample
        data.append(contentsOf: "data".utf8)
        appendLE(&data, dataSize)

        pcm.withUnsafeBytes { raw in
            data.append(contentsOf: raw)
        }
        return data
    }

    private func appendLE<T: FixedWidthInteger>(_ data: inout Data, _ value: T) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
