
import CoreGraphics
@testable import CoreImage
import Foundation
import Testing

@Suite struct MultiCodeAndGainMapTests {
    @Test func twoLabelsShareAPageWithoutSharingFinderPatterns() throws {
        let messages = ["North", "South"]
        let scale = 5
        let width = 340, height = 175
        var pixels = [UInt8](repeating: 255, count: width * height)
        for (index, message) in messages.enumerated() {
            let code = try #require(QRCode.encode(Array(message.utf8), level: .high))
            try #require(code.size * scale <= 140)
            for row in 0..<(code.size * scale) {
                for column in 0..<(code.size * scale) {
                    if code.modules[(row / scale) * code.size + column / scale] {
                        pixels[(row + 20) * width + index * 170 + 20 + column] = 0
                    }
                }
            }
        }
        let codes = QRLocator.find(luminance: pixels, width: width, height: height)
        let ordered = codes.sorted { $0.topLeft.x < $1.topLeft.x }
        #expect(ordered.compactMap { $0.symbol.message } == messages)
        let limited = QRLocator.find(luminance: pixels, width: width, height: height, maximumCount: 1)
        #expect(limited.count == 1)
    }

    @Test func gainMapsUseDeclaredHighlightsOrTheDefaultTwoStops() {
        let extent = CGRect(x: 0, y: 0, width: 8, height: 8)
        let image = CIImage(color: .white).cropped(to: extent)
        let map = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 2, height: 2)).settingContentHeadroom(2)
        let hdr = image.applyingGainMap(map.settingContentHeadroom(8))
        let sdr = image.applyingGainMap(map.settingContentHeadroom(1))
        #expect(hdr.extent == extent && hdr.contentHeadroom == 8)
        #expect(sdr.extent == extent && sdr.contentHeadroom == 4)
        #expect(map.contentHeadroom == 2)
    }
}
