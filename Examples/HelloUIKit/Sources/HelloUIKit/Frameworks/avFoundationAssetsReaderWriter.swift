import UIKit
import AVFoundation
import CoreMedia

// MARK: - Reader and writer

/// Counts a video's samples with AVAssetReader and sample cursors, and writes a tone with AVAssetWriter.
@available(iOS 18.0, *)
final class AVFoundationAssetsReaderWriterViewController: AVFoundationAssetsScreen {
    private var output: UILabel!
    private var player: AVPlayer?
    private var written: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Reader and writer"
        addButton("Count samples") { [weak self] in self?.countSamples() }
        addButton("Write a tone") { [weak self] in self?.writeTone() }
        addButton("Play the tone") { [weak self] in self?.playTone() }
        output = addLabel("Counts the video's samples per track (downloading it first), or writes a one-second tone as WAVE and AAC.",
                          font: .monospacedSystemFont(ofSize: 12, weight: .regular))
    }

    private func countSamples() {
        guard let url else { return }
        output.text = "Downloading…"
        Task { @MainActor in
            do {
                let local: URL
                if url.isFileURL {
                    local = url
                } else {
                    let (downloaded, _) = try await URLSession.shared.download(from: url)
                    local = FileManager.default.temporaryDirectory.appendingPathComponent("reader-\(UUID().uuidString).mp4")
                    try FileManager.default.moveItem(at: downloaded, to: local)
                }
                output.text = "Reading…"
                let started = Date()
                let lines = try await Task.detached { try await Self.count(local) }.value
                output.text = (lines + [String(format: "Read in %.2f s", Date().timeIntervalSince(started))]).joined(separator: "\n")
            } catch {
                output.text = "Couldn't read: \(error.localizedDescription)"
            }
        }
    }

    nonisolated private static func count(_ url: URL) async throws -> [String] {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        var lines: [String] = []
        for track in tracks {
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            output.alwaysCopiesSampleData = false
            reader.add(output)
            guard reader.startReading() else { throw reader.error ?? AVError(.unknown) }
            var buffers = 0, samples = 0, bytes = 0
            while let buffer = output.copyNextSampleBuffer() {
                buffers += 1
                samples += buffer.numSamples
                bytes += buffer.totalSampleSize
            }
            if let error = reader.error { throw error }
            lines.append("Track \(track.trackID) (\(track.mediaType.rawValue)): \(samples) samples in \(buffers) buffers, \(bytes / 1024) KB")
            // Sync samples, walking the track with a cursor.
            if track.mediaType == .video, let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder() {
                var sync = 0, total = 0
                repeat {
                    total += 1
                    if cursor.currentSampleSyncInfo.sampleIsFullSync.boolValue { sync += 1 }
                } while cursor.stepInDecodeOrder(byCount: 1) == 1
                lines.append("  \(sync) key frames of \(total)")
            }
        }
        return lines
    }

    private func writeTone() {
        output.text = "Writing…"
        Task { @MainActor in
            var lines: [String] = []
            for (type, ext, settings) in [
                (AVFileType.wav, "wav", [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                                          AVLinearPCMBitDepthKey: 16] as [String: Any]),
                (AVFileType.m4a, "m4a", [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                                          AVEncoderBitRateKey: 64000] as [String: Any]),
            ] {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("tone-\(UUID().uuidString).\(ext)")
                do {
                    try await Self.write(url, type: type, settings: settings)
                    let asset = AVURLAsset(url: url)
                    let duration = try await asset.load(.duration)
                    let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
                    lines.append("\(ext): \(Self.describe(duration)), \(size / 1024) KB")
                    if type == .m4a { written = url }
                } catch {
                    lines.append("\(ext): \(error.localizedDescription)")
                }
            }
            output.text = lines.joined(separator: "\n")
        }
    }

    /// One second of a 440 Hz tone, written in tenths.
    nonisolated private static func write(_ url: URL, type: AVFileType, settings: [String: Any]) async throws {
        let asbd = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
                                               mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                               mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
                                               mBitsPerChannel: 16, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil, magicCookie: nil)
        let writer = try AVAssetWriter(outputURL: url, fileType: type)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings, sourceFormatHint: format)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? AVError(.unknown) }
        writer.startSession(atSourceTime: .zero)
        for part in 0..<10 {
            var samples = [Int16](repeating: 0, count: 4410)
            for i in samples.indices {
                let t = Double(part * 4410 + i) / 44100
                samples[i] = Int16(sin(2 * .pi * 440 * t) * 12000)
            }
            let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
            let block = try CMBlockBuffer(length: data.count)
            try data.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
            let buffer = try CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: 4410,
                                            presentationTimeStamp: CMTime(value: Int64(part * 4410), timescale: 44100), packetDescriptions: [])
            guard input.append(buffer) else { throw writer.error ?? AVError(.unknown) }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }

    private func playTone() {
        guard let written else {
            output.text = "Write the tone first."
            return
        }
        player = AVPlayer(url: written)
        player?.play()
        output.text = "Playing \(written.lastPathComponent)"
    }
}
