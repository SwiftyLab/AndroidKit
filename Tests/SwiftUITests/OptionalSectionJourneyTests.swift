import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct OptionalSectionJourneyTests {
    private var books: some TabContent<Int?> {
        TabSection(LocalizedStringResource("Library")) {
            Tab("Books", systemImage: "book", value: 1) { Text("Reading Books") }
        }
    }

    private var news: some TabContent<Int?> {
        TabSection(LocalizedStringKey("Current")) {
            Tab("News", systemImage: "newspaper", value: 2) { Text("Reading News") }
        }
    }

    private var notes: some TabContent<Int?> {
        TabSection {
            Tab("Notes", systemImage: "note", value: 3) { Text("Reading Notes") }
        }
    }

    private var archive: some TabContent<Int?> {
        TabSection {
            Tab("Archive", systemImage: "archivebox", value: 4) { Text("Reading Archive") }
        } header: { Text("History") }
    }

    @Test func switchingBetweenSectionsUpdatesTheOptionalDestination() async throws {
        let selected = State<Int?>(initialValue: 2)
        let hosted = Hosted(TabView(selection: selected.projectedValue) {
            books
            news
            notes
            archive
        })
        await hosted.settle()
        let tabs = try #require(hosted.controller.children.compactMap { $0 as? UITabBarController }.first)
        let names = ["Books", "News", "Notes", "Archive"]
        #expect(tabs.tabBar.items?.compactMap(\.title) == names)
        #expect(tabs.selectedIndex == 1)
        let pages = try #require(tabs.viewControllers)
        try #require(pages.count == names.count)
        for index in [3, 2, 0, 1] {
            tabs.selectedIndex = index
            tabs.delegate?.tabBarController(tabs, didSelect: pages[index])
            await hosted.settle()
            #expect(selected.wrappedValue == index + 1)
            #expect(hosted.texts.contains("Reading \(names[index])"))
        }
    }
}
}
