import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct BlankAccessory: View, _PrimitiveView {
    typealias Body = Never
    func _makeNode() -> ViewNode { ViewNode() }
}

private struct PendingAccessory: View, _PrimitiveView {
    typealias Body = Never
    func _makeNode() -> ViewNode { SingleChildNode() }
}

private struct InvoiceAlignment: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat {
        context[explicit: HorizontalAlignment.leading] ?? context[HorizontalAlignment.center]
    }
}

private struct EditableLine: DynamicViewContent {
    let data: [String]
    var body: some View { Text(verbatim: data.joined(separator: " / ")) }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct LayoutGraphActionFlowTests {
        @Test func aZeroSizedAccessoryCanBeReplacedAndRemountedWithoutAStaleSize() throws {
            let host = Hosted(AnyView(BlankAccessory()))
            let view = try #require(host.view as? _UIHostingView<AnyView>)
            let graph = view.host
            let placeholder = try #require(graph.root?.children.first)
            #expect(graph.sizeThatFits(.unspecified) == .zero)
            placeholder.invalidate()
            graph.flushUpdates()
            #expect(placeholder.isMounted)
            host.controller.rootView = AnyView(PendingAccessory())
            host.layout()
            #expect(!placeholder.isMounted)
            #expect(graph.sizeThatFits(.unspecified) == .zero)
            #expect(graph.root?.layoutPriority == 0)
            host.controller.rootView = AnyView(Text("Ready").frame(width: 92, height: 32))
            host.layout()
            #expect(graph.sizeThatFits(.unspecified) == CGSize(width: 92, height: 32))
            #expect(host.texts == ["Ready"])
            graph.tearDown()
            #expect(graph.isTornDown && host.texts.isEmpty)
            graph.remountIfNeeded()
            host.layout()
            #expect(host.texts == ["Ready"])
        }

        @Test func aCustomGuideFallsBackToTheCenterUnlessTheRowSuppliesAnInset() throws {
            let guide = HorizontalAlignment(InvoiceAlignment.self)
            let contents = VStack(alignment: guide, spacing: 0) {
                Text("Net").frame(width: 100, height: 28).alignmentGuide(.leading) { _ in 20 }
                Text("Tax").frame(width: 80, height: 28)
            }
            let hosted = Hosted(contents)
            let net = try #require(hosted.frame(of: "Net"))
            let tax = try #require(hosted.frame(of: "Tax"))
            #expect(abs(net.midX - tax.midX - 30) < 1)
            #expect(abs(tax.midY - net.midY - 28) < 1)
        }

        @Test func editableContentWithoutForEachRemovesTheSingleVisibleRow() throws {
            var removed: [IndexSet] = []
            let row = EditableLine(data: ["Cup", "Saucer"]).onDelete { removed.append($0) }
            let host = Hosted(row.environment(\.editMode, .constant(.active)))
            #expect(host.texts == ["Cup / Saucer"])
            let delete = try #require(host.all(_ButtonControl.self).first)
            delete.sendActions(for: .touchUpInside)
            #expect(removed == [IndexSet(integer: 0)])
        }

        @Test func listRowsDoNotContributeASpacerOrTextBaselineToTheirContainer() throws {
            let content = _ListRows(content: Text("Price"), grouped: false)
            let hosted = Hosted(content)
            let view = try #require(hosted.view as? _UIHostingView<_ListRows<Text>>)
            let rows = try #require(view.host.root as? ListRowsNode)
            let size = rows.sizeThatFits(.unspecified)
            #expect(size.width > 0 && size.height > 0)
            #expect(rows.layoutPriority == 0)
            #expect(rows.spacerMinLength == nil)
            #expect(rows.firstBaseline(size: size) == nil)
            #expect(hosted.texts == ["Price"])
        }

        @Test func scrollTargetsUseTheMountedCellsAndFallBackToAnEmptySetAfterRemoval() throws {
            let host = Hosted(AnyView(ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    Text("A").frame(width: 80)
                    Text("B").frame(width: 80)
                    Text("C").frame(width: 80)
                }
            }.scrollTargetBehavior(.viewAligned).frame(width: 120, height: 60)))
            let delegate = try #require(host.all(_ScrollHostView.self).first?.delegate as? _ScrollTargetDelegate)
            let frames = delegate.alignmentRects()
            try #require(frames.count == 3)
            #expect(abs(frames[1].midX - frames[0].midX - 92) < 1)
            let unattached = _ScrollTargetDelegate()
            #expect(unattached.alignmentRects().isEmpty)
            host.controller.rootView = AnyView(EmptyView())
            host.layout()
            #expect(host.all(_ScrollHostView.self).isEmpty)
            #expect(delegate.alignmentRects().isEmpty)
            var transaction = Transaction()
            #expect(transaction.scrollTargetAnchor == nil)
            transaction.scrollTargetAnchor = .trailing
            #expect(transaction.scrollTargetAnchor == .trailing)
        }
    }
}

extension SwiftUISharedStateTests.LayoutGraphActionFlowTests {
    @Test func incompatibleErasedAnchorResetsOnlyThatTransactionEntry() throws {
        var initial = Transaction()
        initial.scrollTargetAnchor = .bottom
        let anchorKey = try #require(initial._values.keys.first)
        initial.tracksVelocity = true
        var changed = initial
        changed._values[anchorKey] = "outdated"
        #expect(changed.scrollTargetAnchor == nil)
        #expect(changed.tracksVelocity)
        changed.scrollTargetAnchor = .top
        #expect(changed.scrollTargetAnchor == .top)
        #expect(initial.scrollTargetAnchor == .bottom)
    }
}
