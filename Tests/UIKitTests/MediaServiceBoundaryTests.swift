@testable import AVFoundation
import CoreMedia
import Foundation
import Testing
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct MediaServiceBoundaryTests {
        private func playSilentFile(frames: Int, speed: Float) async throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            defer { try? FileManager.default.removeItem(at: url) }
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            if frames > 0 {
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)))
                buffer.frameLength = AVAudioFrameCount(frames)
                buffer.floatChannelData?[0].update(repeating: 0, count: frames)
                try file.write(from: buffer)
            }
            file.close()
            let player = try AVAudioPlayer(contentsOf: url)
            defer { player.stop() }
            player.numberOfLoops = 1
            player.enableRate = true
            player.rate = speed
            player.volume = 0
            let completed = Box(0)
            player._onFinish = { completed.value += 1 }
            try #require(player.play())
            for _ in 0..<500 where completed.value == 0 { try await Task.sleep(for: .milliseconds(10)) }
            #expect(completed.value == 1)
            #expect(!player.isPlaying && player.currentTime == 0)
            #expect(abs(player.duration - Double(frames) / 48000) < 0.00001)
        }

        @Test func repeatedResampledOutputAndEmptyLoopsBothFinishOnce() async throws {
            try await playSilentFile(frames: 12000, speed: 1.5)
            try await playSilentFile(frames: 0, speed: 1)
        }

        @Test func unrecognizedContainerTagsDoNotHideTheFollowingMovieHeader() throws {
            let code: UInt32 = 0x818D8F90
            let unknown = MP4Builder.be(UInt32(8)) + MP4Builder.be(code)
            let movie = MP4Builder.box("moov", [MP4Builder.mvhd(timescale: 600, duration: 1200)])
            let bytes = MP4Builder.box("free", Data()) + unknown + movie
            var reader = _Bytes(bytes)
            let prefix = reader.nextBox()
            #expect(prefix?.type == "free")
            let peeked = reader.peekType(at: 0)
            let next = reader.nextBox()
            let header = try #require(next)
            #expect(header.typeCode == code && header.type == peeked)
            let tail = reader.nextBox()
            #expect(tail?.type == "moov" && reader.remaining == 0)
            let file = try MP4Builder.write(bytes)
            defer { try? FileManager.default.removeItem(at: file) }
            let duration = CMTime(value: 2, timescale: 1)
            #expect(_MP4Reader.read(url: file)?.duration == duration)
            #expect(_MP4Reader.read(data: bytes)?.duration == duration)
        }

        @Test func unnamedLanguagesDoNotReplaceOriginalMetadataWithEnglish() {
            for code in ["", "_CA", "@calendar=gregorian"] {
                let tag = _AssetInfo.languageTag(code)
                if Locale(identifier: code).language.languageCode == nil { #expect(tag == code) }
                let voice = AVSpeechSynthesisVoice(identifier: "fixture", language: code, quality: .default)
                #expect(voice.language == code)
                if Locale(identifier: "en").localizedString(forIdentifier: code) == nil { #expect(voice.name == code) }
                #expect(voice.identifier == "fixture" && voice.quality == .default)
            }
        }

        @Test func storageNamingRecoversAfterDirectoryAccessReturns() throws {
            let fs = FileManager.default
            let root = fs.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let folder = root.appendingPathComponent("DCIM")
            try fs.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? fs.removeItem(at: root) }
            let saved = CaptureServicesOverride.capture
            let capture = FakeCapture([])
            let info = StorageVolumeInfo(identifier: "A123-B456", name: "Test", path: root.path, freeBytes: 4096, totalBytes: 8192)
            capture.volumes = [info]
            CaptureServicesOverride.capture = capture
            defer { CaptureServicesOverride.capture = saved }
            let device = AVExternalStorageDevice(info: info)
            try fs.setAttributes([.posixPermissions: 0o300], ofItemAtPath: folder.path)
            defer { try? fs.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
            let initial = try device.nextAvailableURLs(withPathExtensions: ["jpg", "mov"])
            #expect(initial.map(\.lastPathComponent) == ["IMG_0001.jpg", "IMG_0001.mov"])
            try fs.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try Data([1]).write(to: try #require(initial.first))
            let next = try device.nextAvailableURLs(withPathExtensions: ["mov"])
            #expect(next.first?.lastPathComponent == "IMG_0002.mov")
        }
    }
}

extension SharedStateTests.MediaServiceBoundaryTests {
    @Test func allFourCharacterCodeOctetsPreserveSiblingAlignmentOnDiskAndInMemory() throws {
        var data = MP4Builder.box("free", Data())
        for byte in UInt8.min...UInt8.max {
            data += MP4Builder.be(UInt32(8))
            data.append(contentsOf: [byte, byte, byte, byte])
        }
        data += MP4Builder.box("moov", [MP4Builder.mvhd(timescale: 900, duration: 2700)])
        var reader = _Bytes(data)
        _ = reader.nextBox()
        for byte in UInt8.min...UInt8.max {
            let preview = reader.peekType(at: 0)
            let parsed = reader.nextBox()
            let box = try #require(parsed)
            #expect(box.typeCode == UInt32(byte) * 0x01010101)
            #expect(box.type == preview)
            #expect(box.payload.isEmpty)
            if !box.type.isEmpty || (32...126).contains(byte) {
                #expect(box.type.unicodeScalars.map(\.value) == [UInt32](repeating: UInt32(byte), count: 4))
            }
        }
        #expect(reader.peekType(at: 0) == "moov")
        let file = try MP4Builder.write(data)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(_MP4Reader.read(url: file)?.duration.seconds == 3)
        #expect(_MP4Reader.read(data: data)?.duration.seconds == 3)
    }

    @Test func rendererCanReplaceOutOfRangeHardwareRateWithStandardPCM() throws {
        let renderer = AVSampleBufferAudioRenderer()
        renderer.isMuted = true
        defer { renderer.flush() }
        // The paused queue is still useful for inspection when hardware cannot open the source rate.
        for rate in [1000, 48000] {
            let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(rate),
                                                    channels: 1, interleaved: true))
            let block = try CMBlockBuffer(length: rate)
            try Data(repeating: 0, count: rate).withUnsafeBytes { try block.replaceDataBytes(with: $0) }
            let sample = try CMSampleBuffer(dataBuffer: block, formatDescription: format.formatDescription,
                                            numSamples: rate / 2, presentationTimeStamp: .zero, packetDescriptions: [])
            renderer.enqueue(sample)
            #expect(renderer.status == .rendering)
            #expect(renderer.error == nil)
            #expect(renderer.hasSufficientMediaDataForReliablePlaybackStart)
            renderer.flush()
            #expect(!renderer.hasSufficientMediaDataForReliablePlaybackStart)
        }
    }

    @Test func untaggedAudioDoesNotInheritAnUnrelatedDisplayLanguage() {
        let option = AVMediaSelectionOption(mediaType: .audio, characteristics: [.audible],
                                            language: nil, extendedTag: nil)
        #expect(option.locale == nil)
        for identifier in ["en_US", "root", "zxx", "und", "qaa_ZZ"] {
            let locale = Locale(identifier: identifier)
            let title = option.displayName(with: locale)
            #expect(title == (locale.localizedString(forLanguageCode: "und") ?? "Unknown Language"))
        }
    }
}

#if os(Android)
extension SharedStateTests.MediaServiceBoundaryTests {
    @Test func droppingTheLastOutputReferenceInTheAudioCallbackAllowsReopening() async throws {
        // Do not keep a strong local reference while the callback runs. Subsequent
        // callbacks must stop instead of entering an already released stream.
        for _ in 0..<3 {
            let output = Box<_AudioStream?>(nil)
            defer { output.value?.stop(); output.value = nil }
            output.value = _AudioStream(input: false, sampleRate: 48000, channels: 1) { samples, frames in
                samples.update(repeating: 0, count: frames)
                output.value = nil
            }
            weak var active = output.value
            let started = output.value?.start()
            try #require(started == true)
            for _ in 0..<500 where active != nil { try await Task.sleep(for: .milliseconds(10)) }
            try #require(active == nil)
            #expect(output.value == nil)
        }
    }
}
#endif
