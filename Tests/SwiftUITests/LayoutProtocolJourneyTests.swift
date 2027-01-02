import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private enum RowIndent: LayoutValueKey {
    static let defaultValue: CGFloat = 0
}

/// A compact column that uses the highest-priority row first and honors each row's indent.
private struct RankedColumn: Layout {
    struct Cache {
        let indices: [Int]
        let gap: CGFloat
    }

    func makeCache(subviews: Subviews) -> Cache {
        var edges = ViewSpacing.zero
        for item in subviews { edges.formUnion(item.spacing, edges: .vertical) }
        let surrounding = ViewSpacing.zero.union(edges)
        let ranked = subviews.indices.sorted { subviews[$0].priority > subviews[$1].priority }
        return Cache(indices: ranked, gap: surrounding.distance(to: edges, along: .vertical))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let ordered = subviews[cache.indices]
        var width: CGFloat = 0
        var height: CGFloat = 0
        for row in ordered {
            let dimensions = row.dimensions(in: .unspecified)
            width = max(width, row[RowIndent.self] + dimensions.width)
            height += dimensions.height
        }
        height += CGFloat(max(0, ordered.count - 1)) * cache.gap
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let ordered = subviews[cache.indices]
        let copy = ordered[ordered.startIndex..<ordered.endIndex]
        #expect(copy == ordered)
        var y = bounds.minY
        for row in copy {
            let dimensions = row.dimensions(in: .unspecified)
            let x = bounds.minX + row[RowIndent.self] + dimensions[HorizontalAlignment.center]
            row.place(at: CGPoint(x: x, y: y), anchor: .top, proposal: .unspecified)
            y += dimensions[VerticalAlignment.bottom] + cache.gap
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct LayoutProtocolJourneyTests {
    @Test func customColumnUsesCachePrioritySpacingAndLayoutValues() throws {
        let hosted = Hosted(RankedColumn {
            Color.red.frame(width: 30, height: 10).layoutValue(key: RowIndent.self, value: 6)
            Color.green.frame(width: 20, height: 12).layoutPriority(4)
            Color.blue.frame(width: 40, height: 16).layoutValue(key: RowIndent.self, value: 3).layoutPriority(2)
        })
        let rows = hosted.shapeFrames().sorted { $0.minY < $1.minY }
        try #require(rows.count == 3)
        #expect(rows.map(\.width) == [20, 40, 30])
        #expect(rows[1].minX - rows[0].minX == 3)
        #expect(rows[2].minX - rows[0].minX == 6)
        #expect(rows[1].minY - rows[0].maxY == 8)
        #expect(rows[2].minY - rows[1].maxY == 8)
    }

    @Test func erasedStackLayoutsMeasureAndPlaceTheSameChildren() throws {
        #expect(HStackLayout.layoutProperties.stackOrientation == .horizontal)
        #expect(VStackLayout.layoutProperties.stackOrientation == .vertical)
        #expect(ZStackLayout.layoutProperties.stackOrientation == nil)
        let layouts: [(AnyLayout, CGFloat, CGFloat)] = [
            (AnyLayout(HStackLayout(alignment: .bottom, spacing: 6)), 36, 8),
            (AnyLayout(VStackLayout(alignment: .trailing, spacing: 4)), 10, 24),
            (AnyLayout(ZStackLayout(alignment: .bottomTrailing)), 10, 8)
        ]
        for (layout, dx, dy) in layouts {
            let hosted = Hosted(layout {
                Color.blue.frame(width: 30, height: 20)
                Color.red.frame(width: 20, height: 12)
            })
            let frames = hosted.shapeFrames().sorted { $0.width > $1.width }
            try #require(frames.count == 2)
            #expect(frames[1].minX - frames[0].minX == dx)
            #expect(frames[1].minY - frames[0].minY == dy)
        }
    }

    @Test func explicitGuidesIgnoreMissingValuesAndAlignNestedRows() throws {
        let guides: [CGFloat?] = [2, nil, 18]
        #expect(Alignment.leadingLastTextBaseline.horizontal.combineExplicit(guides) == 10)
        #expect(Alignment.trailingLastTextBaseline.vertical.combineExplicit(guides) == 10)
        #expect(VerticalAlignment.top.combineExplicit([nil, nil] as [CGFloat?]) == nil)
        let hosted = Hosted(VStack(alignment: .leading, spacing: 0) {
            Color.green.frame(width: 40, height: 20)
                .alignmentGuide(.leading) { $0[HorizontalAlignment.center] }
            Color.blue.frame(width: 20, height: 10)
                .alignmentGuide(.leading) { $0[HorizontalAlignment.center] }
        })
        let frames = hosted.shapeFrames()
        try #require(frames.count == 2)
        #expect(frames[0].midX == frames[1].midX)
        #expect(frames[0].maxY == frames[1].minY)
    }
}
}
