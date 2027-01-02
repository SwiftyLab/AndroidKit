#if os(Android)
import AVFoundation
import CoreMedia
import Foundation
import NDKPlatform
import UIKitPlatform

/// Keep only timing metadata from the tap. Its callbacks run on the engine's tap queue.
private final class TapTimeline: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Int64] = []

    func observe(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        lock.withLock {
            guard samples.count < 2 else { return }
            let valid = time.isSampleTimeValid && buffer.frameLength == 256 && buffer.format.channelCount == 1
            samples.append(valid ? time.sampleTime : -1)
        }
    }

    var times: [Int64] { lock.withLock { samples } }
}

private final class RecordingEvents: NSObject, AVAudioRecorderDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var finished: Bool?
    private var failed = false
    var completion: Bool? { lock.withLock { finished } }
    var writeFailed: Bool { lock.withLock { failed } }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        lock.withLock { finished = flag }
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {
        lock.withLock { failed = error != nil }
    }
}

@MainActor
func testSilentAudioInput() async throws {
    guard let platform = Platforms.current as? NDKPlatform,
          platform.systemApps?.permissionState(["test.permission.SILENT_INPUT"]) == .granted,
          let cache = platform.documentServices?.cacheDirectory else { return }
    do {
        let engine = AVAudioEngine()
        let timeline = TapTimeline()
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 256, format: nil, block: timeline.observe)
        defer { engine.stop(); input.removeTap(onBus: 0) }
        try engine.start()
        for _ in 0..<300 where timeline.times.count < 2 { try await Task.sleep(for: .milliseconds(10)) }
        let times = timeline.times
        try check("Input tap timeline", times.count == 2 && times[0] >= 0 && times[1] == times[0] + 256)
    }

    for interrupt in [false, true] {
        let url = URL(fileURLWithPath: cache).appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let recorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000.0,
            AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
        ])
        let events = RecordingEvents()
        recorder.delegate = events
        guard recorder.prepareToRecord() else { throw CheckFailure(module: "Prepare emulator recording") }
        defer { recorder.stop() }
        if interrupt {
            // Close the prepared destination before the first input buffer. This triggers
            // the asynchronous writer's failure callback without filling the device.
            guard let file = Mirror(reflecting: recorder).descendant("file") as? AVAudioFile else {
                throw CheckFailure(module: "Prepared recording destination")
            }
            file.close()
        }
        guard recorder.record(forDuration: 0.05) else { throw CheckFailure(module: "Start emulator recording") }
        for _ in 0..<300 where events.completion == nil { try await Task.sleep(for: .milliseconds(10)) }
        if interrupt {
            try check("Recorder write error", events.writeFailed && !recorder.isRecording)
        } else {
            let recorded = try AVAudioFile(forReading: url)
            try check("Timed recording", events.completion == true && !events.writeFailed &&
                      !recorder.isRecording && recorded.length == 2400 && recorded.fileFormat.channelCount == 1)
        }
    }
}
#endif
