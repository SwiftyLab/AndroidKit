import Foundation
import Testing
@testable import SwiftUI

extension SwiftUISharedStateTests {
    @MainActor @Suite struct OutlineIdentityContentBoundaryTests {
        private struct Entry {
            let code: String
            let name: String
            var contents: [Entry]?
        }

        private func identities(in node: ViewNode) -> [AnyHashable] {
            var result = [AnyHashable]()
            if let row = (node as? CompositeNode)?.view as? _OutlineRow<Entry> {
                result.append(row.idOf(row.element))
            }
            for child in node.children { result.append(contentsOf: identities(in: child)) }
            return result
        }

        @Test func duplicateLabelsKeepDistinctKeysAsTheirParentExpandsAndCollapses() async throws {
            let sections = [Entry(code: "archives", name: "Archives", contents: [
                Entry(code: "spring", name: "Minutes"),
                Entry(code: "fall", name: "Minutes")
            ])]
            let outline = OutlineGroup(sections, id: \.code, children: \.contents) { Text($0.name) }
            let host = Hosted(AnyView(outline))
            await host.settle()
            let view = try #require(host.view as? _UIHostingView<AnyView>)
            let root = try #require(view.host.root)
            #expect(identities(in: root) == [AnyHashable("archives")])
            await host.tap(text: "Archives")
            await host.settle()
            #expect(host.texts.filter { $0 == "Minutes" }.count == 2)
            #expect(identities(in: root) == ["archives", "spring", "fall"].map(AnyHashable.init))
            await host.tap(text: "Archives")
            await host.settle()
            #expect(!host.texts.contains("Minutes"))
            #expect(identities(in: root) == [AnyHashable("archives")])
        }
    }
}
