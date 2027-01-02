import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
    @MainActor @Suite struct ContainerLifecycleMountedEdgeTests {
        @Test func stackAndGridCanBeMeasuredAndPlacedBeforeReceivingTheirFirstRow() {
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 150, height: 60))
            let stack = StackNode()
            let grid = GridNode()
            let fits = ViewThatFitsNode()
            let cell = Color.blue.frame(width: 40, height: 20)
            let layouts: [(SingleChildNode, any View)] = [
                (stack, VStack { cell }),
                (grid, Grid { GridRow { cell } }),
                (fits, ViewThatFits { cell }),
            ]
            #expect(stack.firstBaseline(size: .zero) == nil)
            #expect(stack.lastBaseline(size: .zero) == nil)
            for (node, content) in layouts {
                let graph = ViewHost()
                graph.view = container
                node.host = graph
                defer { graph.view = nil }
                #expect(node.measure(.unspecified) == .zero)
                node.placeContent(in: container.bounds, proposal: .unspecified, container: container)
                #expect(container.subviews.isEmpty)
                node.update(content)
                let measured = node.measure(.unspecified)
                #expect(measured == CGSize(width: 40, height: 20))
                node.placeContent(in: CGRect(origin: .zero, size: measured), proposal: .unspecified, container: container)
                #expect(container.subviews.map(\.frame) == [CGRect(origin: .zero, size: measured)])
                node.unmount()
                #expect(container.subviews.isEmpty)
            }
        }

        @Test func sectionPreflightIncludesOnlyTheGapUntilItReceivesRows() {
            let graph = ViewHost()
            defer { graph.view = nil }
            let list = ListRowsNode()
            let section = SectionNode()
            list.host = graph
            section.host = graph
            section.parent = list
            let proposal = ProposedViewSize(width: 210, height: nil)
            #expect(list.measure(proposal) == CGSize(width: 210, height: 0))
            #expect(section.stackItems.isEmpty)
            list.child = section
            #expect(list.measure(proposal) == CGSize(width: 210, height: 20))
            section.update(Section {
                Text("One")
                Text("Two")
            } header: { Text("Today") } footer: { Text("Count") })
            #expect(section.stackItems.count == 4)
            let populated = list.measure(proposal)
            #expect(populated.width == 210 && populated.height > 100)
            let container = UIView(frame: CGRect(origin: .zero, size: populated))
            graph.view = container
            list.placeContent(in: container.bounds, proposal: proposal, container: container)
            #expect(container.subviews.compactMap { ($0 as? UILabel)?.text } == ["Today", "One", "Two", "Count"])
            list.unmount()
            #expect(container.subviews.isEmpty)
        }

        @Test func lazyGridKeepsItsTracksWhileRebuildingTheRows() {
            let node = LazyGridNode()
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 90))
            let graph = ViewHost()
            graph.view = container
            node.host = graph
            defer { graph.view = nil }
            let proposal = ProposedViewSize(width: 100, height: nil)
            let content = LazyVGrid(columns: [GridItem(.fixed(50))], spacing: 4) {
                Color.blue.frame(height: 18)
                Color.green.frame(height: 20)
            }
            node.update(content)
            let size = node.measure(proposal)
            #expect(size == CGSize(width: 100, height: 42))
            node.placeContent(in: container.bounds, proposal: proposal, container: container)
            #expect(container.subviews.count == 2)
            node.child?.unmount()
            node.child = nil
            #expect(node.measure(proposal) == CGSize(width: 100, height: 0))
            node.placeContent(in: container.bounds, proposal: proposal, container: container)
            #expect(container.subviews.isEmpty)
            node.update(content)
            #expect(node.measure(proposal) == size)
            graph.resetCursor(for: container)
            node.placeContent(in: container.bounds, proposal: proposal, container: container)
            #expect(container.subviews.map(\.frame.minY) == [0, 22])
            node.unmount()
            #expect(container.subviews.isEmpty)
        }

        @Test func framePaddingAndSizingKeepTheirOwnConstraintsWhenTheChildIsRemoved() throws {
            let chip = Color.blue.frame(width: 32, height: 16)
            let cases: [(any View, CGSize)] = [
                (chip.padding(5), CGSize(width: 10, height: 10)),
                (chip.frame(width: 60, height: 24), CGSize(width: 60, height: 24)),
                (chip.fixedSize(), .zero),
                (chip.aspectRatio(2, contentMode: .fit), .zero),
                (chip.containerRelativeFrame(.horizontal), .zero),
            ]
            for (content, placeholder) in cases {
                let node = try #require(ViewNode.make(for: content) as? SingleChildNode)
                node.update(content)
                let size = node.measure(.unspecified)
                #expect(size.height >= 16)
                let original = try #require(node.child)
                original.unmount()
                node.child = nil
                #expect(node.measure(.unspecified) == placeholder)
                node.update(content)
                #expect(node.child !== original)
                #expect(node.measure(.unspecified) == size)
                node.unmount()
            }
        }

        @Test func emptyLayoutsDoNotInventCellsOrConsumeSpace() {
            let row = GridRowNode()
            #expect(row.cells.isEmpty)
            row.update(GridRow { Text("A"); Text("B") })
            #expect(row.cells.count == 2)
            let layout = LayoutNode<HStackLayout>()
            #expect(layout.subviews(nil).isEmpty)
            layout.update(HStackLayout(spacing: 3) {
                Color.red.frame(width: 10, height: 20)
                Color.blue.frame(width: 20, height: 20)
            })
            #expect(layout.subviews(nil).count == 2)
            #expect(layout.measure(.unspecified) == CGSize(width: 33, height: 20))
            let empty = StackNode()
            empty.update(ZStack { ForEach(0..<0) { _ in Text("Missing") } })
            #expect(empty.measure(.unspecified) == .zero)
            row.unmount()
            layout.unmount()
            empty.unmount()
        }

        @Test func observingAnEmptyScrollHierarchyDoesNotCreatePhantomViews() {
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 180, height: 70))
            let scroll = ScrollViewNode()
            #expect(scroll.measure(.unspecified) == .zero)
            #expect(scroll.measure(ProposedViewSize(container.bounds.size)) == container.bounds.size)
            let observers: [ViewNode] = [ScrollGeometryNode(), ScrollTargetVisibilityNode()]
            for node in observers {
                node.placeContent(in: container.bounds, proposal: .unspecified, container: container)
                #expect(node.children.isEmpty && container.subviews.isEmpty)
            }
            let tabs = TabViewNode()
            #expect(tabs.children.isEmpty)
            tabs.environment.tabViewIsPaged = true
            #expect(tabs.measure(.unspecified) == CGSize(width: 320, height: 0))
            #expect(PreferenceOverlayNode().children.isEmpty)
            #expect(SearchableNode().children.isEmpty)
        }
    }
}
