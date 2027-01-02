import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct HostingCellAndStackLayoutTests {
    private func root<V: View>(_ hosted: Hosted<V>) throws -> ViewNode {
        let view = try #require(hosted.view as? _UIHostingView<V>)
        return try #require(view.host.root)
    }

    @Test func aReusedHostingCellReplacesItsViewAndRecomputesItsMargins() throws {
        let host = Hosted(EmptyView())
        let first = UIHostingConfiguration { Text("Title").frame(width: 100, height: 26) }.margins(.all, 5)
        let updated = UIHostingConfiguration {
            HStack { Text("Open"); Text("Now") }.frame(width: 140, height: 42)
        }.background(Color.orange).margins(.all, 8)
        let cell = first.makeContentView()
        host.view.addSubview(cell)
        cell.frame = CGRect(x: 0, y: 0, width: 240, height: 36)
        cell.layoutIfNeeded()
        #expect(cell.supports(updated))
        #expect(!cell.supports(UIListContentConfiguration.cell()))
        #expect(cell.intrinsicContentSize.height == 36)
        let target = CGSize(width: 240, height: CGFloat.greatestFiniteMagnitude)
        #expect(cell.systemLayoutSizeFitting(target) == CGSize(width: 240, height: 36))
        #expect(host.texts == ["Title"])
        cell.configuration = updated
        let config = try #require(cell.configuration as? any _HostingConfigurationProtocol)
        let size = cell.systemLayoutSizeFitting(target)
        #expect(size == CGSize(width: 240, height: 58))
        cell.frame.size = size
        cell.layoutIfNeeded()
        #expect(host.texts == ["Open", "Now"])
        #expect(cell.subviews.first?.frame == cell.bounds)
        let duplicate = Hosted(config.anyRootView, size: size)
        #expect(duplicate.texts == host.texts)
    }

    @Test func nestedStacksReportTextBaselinesDespiteNontextChildren() throws {
        let hosted = Hosted(VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "book")
                Text("One").padding(.top, 5).frame(height: 36, alignment: .top).id("title")
            }
            HStack {
                Text("Two")
                Text("Three")
            }
        })
        let node = try root(hosted)
        let size = node.sizeThatFits(.unspecified)
        let first = try #require(node.firstBaseline(size: size))
        let last = try #require(node.lastBaseline(size: size))
        #expect(first > 0 && first < 36)
        #expect(last > 36 && last <= size.height)
        #expect(hosted.texts == ["One", "Two", "Three"])
        let positioned = Hosted(Text("Caption").position(x: 60, y: 40))
        let anchored = try root(positioned)
        #expect(anchored.firstBaseline(size: size) == nil && anchored.lastBaseline(size: size) == nil)
        let frame = try #require(positioned.frame(of: "Caption"))
        #expect(abs(frame.midX - 60) < 1 && abs(frame.midY - 40) < 1)
    }

    @Test func layoutsKeepChildTagsAndAlignmentGuidesScopedToTheChild() throws {
        let horizontal = HorizontalAlignment.leading.key
        let vertical = VerticalAlignment.top.key
        #expect(Set([horizontal, vertical, horizontal]).count == 2)
        let row = HStackLayout(spacing: 4)
        let source = row {
            Text("First").layoutPriority(2).tag(8)
            Text("Second").alignmentGuide(.leading) { _ in 4 }
        }
        let hosted = Hosted(source)
        let node = try root(hosted)
        let size = node.sizeThatFits(.unspecified)
        #expect(size.width > 4 && size.height > 0)
        #expect(node.layoutPriority == 0 && node.spacerMinLength == nil)
        #expect(node.layoutValue(ObjectIdentifier(_TagKey.self)) == nil)
        #expect(node.firstBaseline(size: size) == nil)
        #expect(node.explicitAlignment(horizontal, size: size) == nil)
        #expect(node.explicitAlignment(vertical, size: size) == nil)
        let first = try #require(hosted.frame(of: "First"))
        let second = try #require(hosted.frame(of: "Second"))
        #expect(second.minX >= first.maxX)
    }

    @Test func gridCompressionAndUnboundedLazyTracksReturnFiniteSizes() throws {
        let regular = Hosted(Grid(horizontalSpacing: 8, verticalSpacing: 4) {
            GridRow {
                Text("First column").frame(width: 140).tag(1)
                Text("Second column").frame(width: 100)
            }
            Text("Footer")
        })
        let grid = try root(regular)
        let small = grid.sizeThatFits(ProposedViewSize(width: 128, height: nil))
        let large = grid.sizeThatFits(.unspecified)
        #expect(small.width == 128 && large.width == 248)
        #expect(grid.firstBaseline(size: small) == nil)
        #expect(grid.layoutValue(ObjectIdentifier(_TagKey.self)) == nil)
        let tracks = [GridItem(.flexible(minimum: 45)), GridItem(.adaptive(minimum: 60))]
        let vertical = Hosted(LazyVGrid(columns: tracks) { Text("A"); Text("B") })
        let horizontal = Hosted(LazyHGrid(rows: tracks) { Text("A"); Text("B") })
        let v = try root(vertical)
        let h = try root(horizontal)
        let minimum = v.sizeThatFits(.unspecified)
        let rotated = h.sizeThatFits(.unspecified)
        #expect(minimum.width >= 105 && minimum.width.isFinite)
        #expect(rotated.height >= 105 && rotated.height.isFinite)
        #expect(v.firstBaseline(size: minimum) == nil && h.firstBaseline(size: rotated) == nil)
        #expect(v.layoutValue(ObjectIdentifier(_TagKey.self)) == nil && h.layoutValue(ObjectIdentifier(_TagKey.self)) == nil)
    }

    @Test func pagingUsesTheOffsetWhereDraggingStoppedAndSkipsHiddenTargets() {
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 160, height: 90))
        scroll.contentSize = CGSize(width: 640, height: 90)
        let stack = UIView(frame: CGRect(origin: .zero, size: scroll.contentSize))
        scroll.addSubview(stack)
        for index in 0..<4 {
            let cell = UIView(frame: CGRect(x: index * 160, y: 0, width: 160, height: 90))
            cell.isHidden = index == 1
            stack.addSubview(cell)
        }
        stack.addSubview(UIView(frame: .zero))
        let rects = _ScrollTargetDelegate.alignmentRects(in: scroll)
        #expect(rects.map(\.minX) == [0, 320, 480])
        let delegate = _ScrollTargetDelegate()
        delegate.behavior = AnyScrollTargetBehavior(PagingScrollTargetBehavior())
        delegate.axes = .horizontal
        delegate.alignmentRects = { rects }
        scroll.contentOffset = CGPoint(x: 202, y: 0)
        var proposed = CGPoint(x: 440, y: 0)
        delegate.scrollViewWillEndDragging(scroll, withVelocity: CGPoint(x: 1, y: 0), targetContentOffset: &proposed)
        #expect(proposed == CGPoint(x: 320, y: 0))
        delegate.behavior = AnyScrollTargetBehavior(ViewAlignedScrollTargetBehavior(limitBehavior: .never, anchor: .center))
        proposed = CGPoint(x: 132, y: 0)
        delegate.scrollViewWillEndDragging(scroll, withVelocity: .zero, targetContentOffset: &proposed)
        #expect(proposed == .zero)
    }
}
}
