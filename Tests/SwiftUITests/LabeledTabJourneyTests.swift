import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct TabRecord: Identifiable {
    let id: Int
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct LabeledTabJourneyTests {
    private func verify<Value>(_ tabs: [Tab<Value, Text, DefaultTabLabel>], hasSelection: Bool) {
        let expected = ["Browse", "Saved", "Recent"]
        for (index, tab) in tabs.enumerated() {
            let position = index % 3
            #expect(tab.label.title.plainString(in: EnvironmentValues()) == expected[position])
            #expect(tab.label.image?.label == "star")
            #expect(tab.role == (index < 6 ? nil : .search))
            #expect(tab.content.plainString(in: EnvironmentValues()) == "Page \(position + 1)")
            let entry = tab._tabEntries().first
            if hasSelection {
                #expect(entry?.value?.base as? Int == position + 1)
            } else {
                #expect(entry?.value == nil)
            }
        }
    }

    @Test func assetAndSystemLabelsCarryTheSameMetadataForEachSelectionMode() async throws {
        let key = LocalizedStringKey("Browse")
        let resource = LocalizedStringResource("Saved")
        let name = String("Recent")
        let required: [Tab<Int, Text, DefaultTabLabel>] = [
            .init(key, image: "star", value: 1) { Text("Page 1") },
            .init(resource, image: "star", value: 2) { Text("Page 2") },
            .init(name, image: "star", value: 3) { Text("Page 3") },
            .init(key, systemImage: "star", value: 1) { Text("Page 1") },
            .init(resource, systemImage: "star", value: 2) { Text("Page 2") },
            .init(name, systemImage: "star", value: 3) { Text("Page 3") },
            .init(key, image: "star", value: 1, role: .search) { Text("Page 1") },
            .init(resource, image: "star", value: 2, role: .search) { Text("Page 2") },
            .init(name, image: "star", value: 3, role: .search) { Text("Page 3") },
            .init(key, systemImage: "star", value: 1, role: .search) { Text("Page 1") },
            .init(resource, systemImage: "star", value: 2, role: .search) { Text("Page 2") },
            .init(name, systemImage: "star", value: 3, role: .search) { Text("Page 3") }
        ]
        let optional: [Tab<Int?, Text, DefaultTabLabel>] = [
            .init(key, image: "star", value: 1) { Text("Page 1") },
            .init(resource, image: "star", value: 2) { Text("Page 2") },
            .init(name, image: "star", value: 3) { Text("Page 3") },
            .init(key, systemImage: "star", value: 1) { Text("Page 1") },
            .init(resource, systemImage: "star", value: 2) { Text("Page 2") },
            .init(name, systemImage: "star", value: 3) { Text("Page 3") },
            .init(key, image: "star", value: 1, role: .search) { Text("Page 1") },
            .init(resource, image: "star", value: 2, role: .search) { Text("Page 2") },
            .init(name, image: "star", value: 3, role: .search) { Text("Page 3") },
            .init(key, systemImage: "star", value: 1, role: .search) { Text("Page 1") },
            .init(resource, systemImage: "star", value: 2, role: .search) { Text("Page 2") },
            .init(name, systemImage: "star", value: 3, role: .search) { Text("Page 3") }
        ]
        let plain: [Tab<Never, Text, DefaultTabLabel>] = [
            .init(key, image: "star") { Text("Page 1") },
            .init(resource, image: "star") { Text("Page 2") },
            .init(name, image: "star") { Text("Page 3") },
            .init(key, systemImage: "star") { Text("Page 1") },
            .init(resource, systemImage: "star") { Text("Page 2") },
            .init(name, systemImage: "star") { Text("Page 3") },
            .init(key, image: "star", role: .search) { Text("Page 1") },
            .init(resource, image: "star", role: .search) { Text("Page 2") },
            .init(name, image: "star", role: .search) { Text("Page 3") },
            .init(key, systemImage: "star", role: .search) { Text("Page 1") },
            .init(resource, systemImage: "star", role: .search) { Text("Page 2") },
            .init(name, systemImage: "star", role: .search) { Text("Page 3") }
        ]
        verify(required, hasSelection: true)
        verify(optional, hasSelection: true)
        verify(plain, hasSelection: false)
        let selection = State<Int?>(initialValue: 1)
        let host = Hosted(TabView(selection: selection.projectedValue) {
            optional[0]
            optional[4]
            optional[11]
        })
        await host.settle()
        let controller = try #require(host.controller.children.compactMap { $0 as? UITabBarController }.first)
        #expect(controller.tabBar.items?.map(\.title) == ["Browse", "Saved", "Recent"])
        let last = try #require(controller.viewControllers?.last)
        controller.selectedIndex = 2
        controller.delegate?.tabBarController(controller, didSelect: last)
        await host.settle()
        #expect(selection.wrappedValue == 3)
        #expect(host.texts.contains("Page 3"))
    }

    @Test func sectionHeadersDoNotReplaceTheContainedTabLabels() {
        let key = LocalizedStringKey("First")
        let resource = LocalizedStringResource("Second")
        let required = Tab<Int, Text, EmptyView>(value: 1) { Text("Page") }
        let optional = Tab<Int?, Text, EmptyView>(value: 2) { Text("Saved") }
        let plain = Tab<Never, Text, EmptyView> { Text("Manual") }
        let search = Tab<Int?, Text, DefaultTabLabel>(value: 3, role: .search) { Text("Search") }
        let recent = Tab<Int?, Text, Text>(value: 4, role: .prominent) { Text("Recent") } label: { Text("Last") }
        let featured = Tab<Int?, Text, Text>(value: 5) { Text("Today") } label: { Text("New") }
        #expect(plain._tabEntries().first?.value == nil)
        let sections: [AnyTabContent<Int>] = [
            AnyTabContent(TabSection(key) { required }),
            AnyTabContent(TabSection(resource) { required }),
            AnyTabContent(TabSection { required }),
            AnyTabContent(TabSection { required } header: { Text("Index") })
        ]
        for section in sections {
            #expect(section._tabEntries().map(\.value) == [AnyHashable(1)])
        }
        let options: [AnyTabContent<Int?>] = [
            AnyTabContent(TabSection(resource) { optional }),
            AnyTabContent(TabSection(key) { search }),
            AnyTabContent(TabSection(String("History")) { recent }),
            AnyTabContent(TabSection { featured }),
            AnyTabContent(TabSection { optional } header: { Text("Index") }),
            AnyTabContent(Group { optional; search; recent; featured })
        ]
        let values = options.map { $0._tabEntries().compactMap { $0.value?.base as? Int } }
        #expect(values == [[2], [3], [4], [5], [2], [2, 3, 4, 5]])
    }

    @Test func repeatedTabsKeepDataOrderWhenUsingOptionalOrRequiredTags() {
        let records = [TabRecord(id: 3), TabRecord(id: 1)]
        func required(_ id: Int) -> Tab<Int, Text, EmptyView> {
            Tab(value: id) { Text("Page \(id)") }
        }
        func optional(_ id: Int) -> Tab<Int?, Text, EmptyView> {
            Tab(value: id) { Text("Page \(id)") }
        }
        func values<T: TabContent>(_ tabs: T) -> [Int] {
            _tabEntries(of: tabs).compactMap { $0.value?.base as? Int }
        }
        let byID = ForEach(records) { required($0.id) }
        let byOptionalID = ForEach(records) { optional($0.id) }
        let byKey = ForEach(records, id: \.id) { optional($0.id) }
        let byIndex = ForEach(4..<7) { required($0) }
        let byOptionalIndex = ForEach(4..<7) { optional($0) }
        #expect(values(byID) == [3, 1])
        #expect(values(byOptionalID) == [3, 1])
        #expect(values(byKey) == [3, 1])
        #expect(values(byIndex) == [4, 5, 6])
        #expect(values(byOptionalIndex) == [4, 5, 6])
    }
}
}
