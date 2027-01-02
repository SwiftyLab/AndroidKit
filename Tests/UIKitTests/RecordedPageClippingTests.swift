@testable import CoreGraphics
import Foundation
import Testing

@Suite struct RecordedPageClippingTests {
    final class Page: CGContextRecorder {
        var clipCounts: [Int] = []
        func record(_ operation: CGRecordedOperation, alpha: CGFloat, blendMode: CGBlendMode, clips: [CGRecordedClip]) {
            clipCounts.append(clips.count)
        }
    }

    @Test func recordedPageResolvesNestedClipsInUserSpace() {
        let page = Page()
        let context = CGContext(recordingTo: page, size: CGSize(width: 100, height: 80))
        let first = CGRect(x: 10, y: 20, width: 60, height: 50)
        context.clip(to: first)
        context.saveGState()
        let second = CGRect(x: 30, y: 10, width: 60, height: 50)
        context.clip(to: second)
        #expect(context.recordedClipBounds == first.intersection(second))
        context.fill(second)
        context.restoreGState()
        #expect(context.recordedClipBounds == first)
        context.fill(first)
        #expect(page.clipCounts == [2, 1])
        context.resetRecording(size: CGSize(width: 90, height: 50))
        #expect(context.recordedClipBounds == CGRect(x: 0, y: 0, width: 90, height: 50))
    }

    @Test func gradientStopDefaultsAndDashedPathsSurviveRecording() throws {
        let ramp = try #require(CGGradient(colorsSpace: nil, colors: [CGColor.black, CGColor.white, CGColor.black], locations: nil))
        #expect(ramp.locations == [0, 0.5, 1])
        #expect(CGGradient(colorsSpace: nil, colors: ["invalid"], locations: nil) == nil)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 10))
        path.addLine(to: CGPoint(x: 40, y: 10))
        let dashes = path._strokedOutline(width: 2, cap: .butt, join: .miter, miterLimit: 4, dashes: [4, 4])
        #expect(dashes.contains(CGPoint(x: 2, y: 10)))
        #expect(!dashes.contains(CGPoint(x: 6, y: 10)))
        let page = Page()
        let context = CGContext(recordingTo: page, size: CGSize(width: 40, height: 20))
        context.setLineDash(phase: 1, lengths: [4, 4])
        context.addPath(path)
        context.strokePath()
        #expect(page.clipCounts == [0])
    }
}
