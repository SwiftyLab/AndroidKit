@testable import AVFoundation
import Foundation
import Testing

@Suite struct AudioFileMediaPathTests {
    @Test func byteOrderInAIFCComesFromTheCompressionCode() throws {
        for code in ["twos", "sowt", "NONE"] {
            let url = _AudioCodec.temporaryURL("aifc")
            defer { try? FileManager.default.removeItem(at: url) }

            // Two mono frames at 44.1 kHz. The COMM chunk uses an extended-precision sample rate.
            var data = Data("FORM".utf8)
            data.append(contentsOf: [0, 0, 0, 56])
            data.append(contentsOf: "AIFCCOMM".utf8)
            data.append(contentsOf: [0, 0, 0, 24, 0, 1, 0, 0, 0, 2, 0, 16])
            data.append(contentsOf: [0x40, 0x0e, 0xac, 0x44, 0, 0, 0, 0, 0, 0])
            data.append(contentsOf: code.utf8)
            data.append(contentsOf: [0, 0])
            data.append(contentsOf: "SSND".utf8)
            data.append(contentsOf: [0, 0, 0, 12, 0, 0, 0, 0, 0, 0, 0, 0])
            let samples: [UInt8] = code == "sowt" ? [0, 64, 0, 192] : [64, 0, 192, 0]
            data.append(contentsOf: samples)
            try data.write(to: url)
            let file = try AVAudioFile(forReading: url)
            #expect(file.length == 2 && file.processingFormat.sampleRate == 44_100)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2))
            try file.read(into: buffer)
            try #require(buffer.frameLength == 2)
            let planes = try #require(buffer.floatChannelData)
            #expect(abs(planes[0][0] - 0.5) < 0.0001)
            #expect(abs(planes[0][1] + 0.5) < 0.0001)
            file.framePosition = 1
            try file.read(into: buffer)
            #expect(buffer.frameLength == 1 && file.framePosition == 2)
            #expect(abs(planes[0][0] + 0.5) < 0.0001)
        }
    }
}
