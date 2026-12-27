import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
/// A SwiftUI list draws its sections as the theme's lists do: Material's segmented rows with gaps and no lines, and
/// iOS's joined rows with lines, both with the theme's corners at a section's ends, also after the theme changes.
@MainActor @Suite struct ListThemeTests {
    private func hosted(_ theme: UITheme) -> Hosted<some View> {
        let hosted = Hosted(List {
            Section {
                Text("One")
                Text("Two")
                Text("Three")
            } header: {
                Text("Group")
            }
        }, size: CGSize(width: 400, height: 800))
        // The theme changes while the list shows.
        UITheme.current = theme
        _TraitChanges.visit(hosted.window, nil)
        hosted.controller.view.setNeedsLayout()
        hosted.layout()
        return hosted
    }

    /// The views a list draws behind its rows, from the top: as wide as an inset section.
    private func rows(_ hosted: Hosted<some View>) -> [_ShapeHostView] {
        hosted.all(_ShapeHostView.self).filter { $0.frame.width == 368 && $0.frame.height > 2 }.sorted { $0.frame.minY < $1.frame.minY }
    }

    /// The rows' extents: the views behind them joined where they touch.
    private func spans(_ views: [_ShapeHostView]) -> [ClosedRange<CGFloat>] {
        var spans: [ClosedRange<CGFloat>] = []
        for view in views {
            if let last = spans.last, view.frame.minY <= last.upperBound {
                spans[spans.count - 1] = last.lowerBound...max(last.upperBound, view.frame.maxY)
            } else {
                spans.append(view.frame.minY...view.frame.maxY)
            }
        }
        return spans
    }

    private func lines(_ hosted: Hosted<some View>) -> [_ShapeHostView] {
        hosted.all(_ShapeHostView.self).filter { $0.frame.height > 0 && $0.frame.height <= 1 }
    }

    @Test func materialSectionsAreSegmentedRowsWithGapsAndNoLines() throws {
        let hosted = hosted(.material)
        defer { UITheme.current = .iOSCompatible }
        let theme = UITheme.material
        let views = rows(hosted)
        let rows = spans(views)
        try #require(rows.count == 3)
        for row in rows { #expect(abs(row.upperBound - row.lowerBound - 56) < 0.5) }
        #expect(abs(rows[1].lowerBound - rows[0].upperBound - 2) < 0.5)
        #expect(abs(rows[2].lowerBound - rows[1].upperBound - 2) < 0.5)
        let top: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        let bottom: CACornerMask = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        // The section's ends are large, and the corners between rows extra small.
        let first = views.filter { $0.frame.minY == rows[0].lowerBound }, last = views.filter { $0.frame.maxY == rows[2].upperBound }
        #expect(first.map(\.layer.cornerRadius) == [theme.shapes.large] && first.first?.layer.maskedCorners == top)
        #expect(last.map(\.layer.cornerRadius) == [theme.shapes.large] && last.first?.layer.maskedCorners == bottom)
        let middle = views.filter { rows[1].contains($0.frame.midY) }
        #expect(middle.count == 1 && middle.first?.layer.cornerRadius == theme.shapes.extraSmall)
        #expect(middle.first?.layer.maskedCorners == top.union(bottom))
        #expect(lines(hosted).isEmpty)
        // The header is Material's: 14 points medium, in primary.
        let header = try #require(hosted.label("Group"))
        let font = try #require(header.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        #expect(font.pointSize == 14)
        let color = header.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect(color?.resolvedColor(with: header.traitCollection) == UITheme.StyleColor(\.primary).resolved(with: header.traitCollection))
    }

    @Test func iOSSectionsAreJoinedRowsWithLinesAndRoundEnds() throws {
        let hosted = hosted(.iOSCompatible)
        let views = rows(hosted)
        let rows = spans(views)
        try #require(rows.count == 1)
        #expect(abs(rows[0].upperBound - rows[0].lowerBound - 3 * 44) < 0.5)
        let first = views.filter { $0.frame.minY == rows[0].lowerBound }, last = views.filter { $0.frame.maxY == rows[0].upperBound }
        #expect(first.map(\.layer.cornerRadius) == [10] && first.first?.layer.maskedCorners == [.layerMinXMinYCorner, .layerMaxXMinYCorner])
        #expect(last.map(\.layer.cornerRadius) == [10] && last.first?.layer.maskedCorners == [.layerMinXMaxYCorner, .layerMaxXMaxYCorner])
        #expect(views.filter { $0.layer.cornerRadius == 0 }.count == views.count - 2)
        #expect(lines(hosted).count == 2)
    }
}
}
