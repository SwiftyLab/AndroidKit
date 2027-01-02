import Testing
@testable import SwiftUI

extension SwiftUISharedStateTests {
@MainActor @Suite struct NavigationBuilderTests {
    /// Every arity has two implementations, depending on whether the content supports customization.
    @Test func fixedArityToolbarsPreserveItemOrderAndPlacement() {
        let placements: [ToolbarItemPlacement] = [
            .navigation, .principal, .status, .primaryAction, .keyboard,
            .cancellationAction, .confirmationAction, .title, .bottomBar, .secondaryAction,
        ]
        let items = placements.enumerated().map { index, placement in
            ToolbarItem(id: "item\(index)", placement: placement) { Text("Item \(index)") }
        }
        let groups = placements.enumerated().map { index, placement in
            ToolbarItemGroup(placement: placement) { Text("Group \(index)") }
        }
        func slots(_ content: some ToolbarContent) -> [ToolbarItemPlacement] {
            _ToolbarList.items(of: content).map(\.placement)
        }
        typealias Builder = ToolbarContentBuilder
        let customizable = [
            slots(Builder.buildBlock(items[0], items[1])),
            slots(Builder.buildBlock(items[0], items[1], items[2])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3], items[4])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3], items[4], items[5])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3], items[4], items[5], items[6])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3], items[4], items[5], items[6], items[7])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3], items[4], items[5], items[6], items[7], items[8])),
            slots(Builder.buildBlock(items[0], items[1], items[2], items[3], items[4], items[5], items[6], items[7], items[8], items[9]))
        ]
        let regular = [
            slots(Builder.buildBlock(groups[0], groups[1])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3], groups[4])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3], groups[4], groups[5])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3], groups[4], groups[5], groups[6])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3], groups[4], groups[5], groups[6], groups[7])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3], groups[4], groups[5], groups[6], groups[7], groups[8])),
            slots(Builder.buildBlock(groups[0], groups[1], groups[2], groups[3], groups[4], groups[5], groups[6], groups[7], groups[8], groups[9]))
        ]
        for (offset, result) in customizable.enumerated() {
            #expect(result == Array(placements.prefix(offset + 2)))
            #expect(regular[offset] == result)
        }
        #expect(Builder.buildIf(items.first)?.id == "item0")
        #expect(Builder.buildIf(groups.first) != nil)
    }

    @Test func fixedArityTabsRetainEveryTagAndItsBadge() {
        let tabs = (0..<10).map { index in
            Tab("Tab \(index)", systemImage: "circle", value: index) { Text("Page \(index)") }.badge(index)
        }
        func entries(_ content: some TabContent<Int>) -> [_TabEntry] {
            _tabEntries(of: content)
        }
        typealias Builder = TabContentBuilder<Int>
        let blocks = [
            entries(Builder.buildBlock(tabs[0], tabs[1])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3], tabs[4])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3], tabs[4], tabs[5])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3], tabs[4], tabs[5], tabs[6])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3], tabs[4], tabs[5], tabs[6], tabs[7])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3], tabs[4], tabs[5], tabs[6], tabs[7], tabs[8])),
            entries(Builder.buildBlock(tabs[0], tabs[1], tabs[2], tabs[3], tabs[4], tabs[5], tabs[6], tabs[7], tabs[8], tabs[9]))
        ]
        for (offset, result) in blocks.enumerated() {
            #expect(result.map(\.value) == (0..<(offset + 2)).map { AnyHashable($0) })
            #expect(result.map(\.badge) == (0..<(offset + 2)).map { $0 == 0 ? nil : String($0) })
        }
    }
}
}
