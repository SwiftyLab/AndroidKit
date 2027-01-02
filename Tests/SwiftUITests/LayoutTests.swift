import Foundation
import Testing
@testable import SwiftUI

extension SwiftUISharedStateTests {
@MainActor @Suite struct LayoutTests {
    @Test func vstackCentersAndSpaces() {
        let hosted = Hosted(VStack {
            Color.red.frame(width: 100, height: 40)
            Color.blue.frame(width: 60, height: 20)
        })
        let frames = hosted.shapeFrames()
        #expect(frames.count == 2)
        // 40 + 8 + 20 = 68 tall, centered in 400×800.
        #expect(frames[0].rounded == CGRect(x: 150, y: 366, width: 100, height: 40))
        #expect(frames[1].rounded == CGRect(x: 170, y: 414, width: 60, height: 20))
    }

    @Test func hstackSharesSpaceWithSpacers() {
        let hosted = Hosted(HStack(spacing: 0) {
            Color.red.frame(width: 100, height: 40)
            Spacer()
            Color.blue.frame(width: 60, height: 20)
        }.frame(width: 300))
        let frames = hosted.shapeFrames()
        #expect(frames[0].rounded == CGRect(x: 50, y: 380, width: 100, height: 40))
        #expect(frames[1].rounded == CGRect(x: 290, y: 390, width: 60, height: 20))
    }

    @Test func flexibleChildrenSplitWhatsLeft() {
        let hosted = Hosted(HStack(spacing: 10) {
            Color.red.frame(width: 50)
            Color.green
            Color.blue
        }.frame(width: 270, height: 30))
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames.map(\.width) == [50, 100, 100])
        #expect(frames.map(\.minX) == [65, 125, 235])
    }

    @Test func layoutPriorityGetsSpaceFirst() {
        let hosted = Hosted(HStack(spacing: 0) {
            Color.red.frame(minWidth: 10, maxWidth: 200)
            Color.blue.frame(minWidth: 10, maxWidth: 200).layoutPriority(1)
        }.frame(width: 250, height: 10))
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames.map(\.width) == [50, 200])
    }

    @Test func alignmentInStacks() {
        let hosted = Hosted(VStack(alignment: .leading, spacing: 0) {
            Color.red.frame(width: 100, height: 10)
            Color.blue.frame(width: 40, height: 10)
        })
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames[0].minX == frames[1].minX)
        let trailing = Hosted(HStack(alignment: .bottom, spacing: 0) {
            Color.red.frame(width: 10, height: 50)
            Color.blue.frame(width: 10, height: 20)
        })
        let tf = trailing.shapeFrames().map(\.rounded)
        #expect(tf[0].maxY == tf[1].maxY)
    }

    @Test func zstackAlignsAndSizesToLargest() {
        let hosted = Hosted(ZStack(alignment: .topLeading) {
            Color.red.frame(width: 100, height: 100)
            Color.blue.frame(width: 20, height: 20)
        })
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames[0] == CGRect(x: 150, y: 350, width: 100, height: 100))
        #expect(frames[1] == CGRect(x: 150, y: 350, width: 20, height: 20))
    }

    @Test func paddingAndFrames() {
        let hosted = Hosted(Color.red.frame(width: 50, height: 50).padding(10).background(Color.blue))
        let frames = hosted.shapeFrames().map(\.rounded)
        // Background first (behind), then the padded content.
        #expect(frames.contains(CGRect(x: 165, y: 365, width: 70, height: 70)))
        #expect(frames.contains(CGRect(x: 175, y: 375, width: 50, height: 50)))
    }

    @Test func maxWidthInfinityFills() {
        let hosted = Hosted(Color.red.frame(maxWidth: .infinity).frame(height: 30))
        #expect(hosted.shapeFrames().first?.rounded == CGRect(x: 0, y: 385, width: 400, height: 30))
    }

    @Test func frameAlignmentPlacesContent() {
        let hosted = Hosted(Color.red.frame(width: 20, height: 20).frame(width: 100, height: 100, alignment: .bottomTrailing))
        #expect(hosted.shapeFrames().first?.rounded == CGRect(x: 230, y: 430, width: 20, height: 20))
    }

    @Test func fixedSizeAndText() {
        let long = String(repeating: "word ", count: 40)
        let hosted = Hosted(VStack {
            Text(long).frame(width: 100)
            Text("short").fixedSize()
        })
        let wrapped = hosted.frame(of: long)!
        #expect(wrapped.width <= 100)
        #expect(wrapped.height > 40)
        let short = hosted.frame(of: "short")!
        #expect(short.height < 40)
    }

    @Test func lineLimitOneKeepsOneLine() {
        let long = String(repeating: "word ", count: 40)
        let hosted = Hosted(Text(long).lineLimit(1).frame(width: 120))
        let frame = hosted.frame(of: long)!
        #expect(frame.width <= 120)
        #expect(frame.height < 40)
    }

    @Test func geometryReaderGetsItsSize() {
        let hosted = Hosted(GeometryReader { proxy in
            Text("\(Int(proxy.size.width))x\(Int(proxy.size.height))")
        }.frame(width: 120, height: 80))
        #expect(hosted.texts.contains("120x80"))
        // Content is placed at the top leading corner.
        let frame = hosted.frame(of: "120x80")!
        #expect(frame.minX.rounded() == 140)
        #expect(frame.minY.rounded() == 360)
    }

    @Test func aspectRatioFits() {
        let hosted = Hosted(Color.red.aspectRatio(2, contentMode: .fit).frame(width: 200, height: 200))
        #expect(hosted.shapeFrames().first?.rounded == CGRect(x: 100, y: 350, width: 200, height: 100))
    }

    @Test func offsetMovesWithoutChangingLayout() {
        let hosted = Hosted(VStack(spacing: 0) {
            Color.red.frame(width: 10, height: 10).offset(x: 5, y: 5)
            Color.blue.frame(width: 10, height: 10)
        })
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames[0] == CGRect(x: 200, y: 395, width: 10, height: 10))
        #expect(frames[1] == CGRect(x: 195, y: 400, width: 10, height: 10))
    }

    struct Column: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            return CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(0, +))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            var y = bounds.minY
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                subview.place(at: CGPoint(x: bounds.maxX, y: y), anchor: .topTrailing, proposal: .unspecified)
                y += size.height
            }
        }
    }

    @Test func customLayoutPlacesSubviews() {
        let hosted = Hosted(Column {
            Color.red.frame(width: 30, height: 10)
            Color.blue.frame(width: 10, height: 10)
        })
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames[0] == CGRect(x: 185, y: 390, width: 30, height: 10))
        #expect(frames[1] == CGRect(x: 205, y: 400, width: 10, height: 10))
    }

    @Test func groupAndForEachFlattenIntoStacks() {
        let hosted = Hosted(HStack(spacing: 0) {
            Group {
                Color.red.frame(width: 10, height: 10)
                Color.green.frame(width: 10, height: 10)
            }
            ForEach(0..<3) { _ in Color.blue.frame(width: 10, height: 10) }
        })
        let frames = hosted.shapeFrames().map(\.rounded)
        #expect(frames.map(\.minX) == [175, 185, 195, 205, 215])
        #expect(Set(frames.map(\.minY)) == [395])
    }

    @Test func hostingControllerSizesToContent() {
        let controller = UIHostingController(rootView: VStack(spacing: 0) {
            Color.red.frame(width: 120, height: 30)
            Color.blue.frame(width: 60, height: 30)
        })
        #expect(controller.sizeThatFits(in: CGSize(width: 400, height: 800)) == CGSize(width: 120, height: 60))
        controller.sizingOptions = .preferredContentSize
        #expect(controller.preferredContentSize == CGSize(width: 120, height: 60))
    }
}
}
