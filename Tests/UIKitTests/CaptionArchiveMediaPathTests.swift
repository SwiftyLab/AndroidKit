@testable import AVFoundation
import CoreMedia
import Foundation
import Testing

@Suite struct CaptionArchiveMediaPathTests {
    @Test func unknownRegionCodesFallBackToTheWholeVideo() throws {
        let writer = NSKeyedArchiver(requiringSecureCoding: false)
        writer.encode(nil as NSString?, forKey: "identifier")
        for field in ["x", "y", "width", "height"] {
            writer.encode(Double.zero, forKey: field)
            writer.encode(99, forKey: field + "Units")
        }
        for field in ["displayAlignment", "writingMode", "scroll"] {
            writer.encode(99, forKey: field)
        }
        writer.finishEncoding()
        let reader = try NSKeyedUnarchiver(forReadingFrom: writer.encodedData)
        defer { reader.finishDecoding() }
        let region = try #require(AVCaptionRegion(coder: reader))
        #expect(region.identifier == nil)
        #expect(region.origin.x.units == .unspecified && region.size.height.units == .unspecified)
        #expect(region.displayAlignment == .before)
        #expect(region.writingMode == .leftToRightAndTopToBottom)
        #expect(region.scroll == .none)
        let viewport = CGRect(x: 10, y: 30, width: 640, height: 480)
        #expect(region._frame(in: viewport) == viewport)
        let copy = try #require(region.copy() as? AVCaptionRegion)
        #expect(copy == region && copy.hash == region.hash)
    }

    @Test func emptyFlushAndRepeatedBoundaryPreserveTheNextCaption() throws {
        let grouper = AVCaptionGrouper()
        let boundary = CMTime(value: 1, timescale: 1)
        let end = CMTime(value: 2, timescale: 1)
        #expect(grouper.flushAddedCaptions(upTo: boundary).isEmpty)
        let caption = AVCaption("preview", timeRange: CMTimeRange(start: .zero, end: end))
        grouper.add(caption)
        let first = try #require(grouper.flushAddedCaptions(upTo: boundary).first)
        #expect(first.timeRange == CMTimeRange(start: .zero, end: boundary))
        #expect(grouper.flushAddedCaptions(upTo: boundary).isEmpty)
        let last = try #require(grouper.flushAddedCaptions(upTo: end).first)
        #expect(last.timeRange == CMTimeRange(start: boundary, end: end))
        #expect(last.captions == [caption])
        #expect(grouper.flushAddedCaptions(upTo: .positiveInfinity).isEmpty)
    }
}
