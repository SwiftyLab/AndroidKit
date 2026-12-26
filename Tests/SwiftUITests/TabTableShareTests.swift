import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private enum Pane: Hashable { case home, inbox, search, hidden }

private struct TabContentHost: View {
    @State var selection: Pane = .inbox
    var showsExtra = true

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house", value: .home) { Text("Home page") }
            Tab("Inbox", systemImage: "tray", value: Pane.inbox) { Text("Inbox page") }
                .badge(4)
                .accessibilityIdentifier("inbox-tab")
            TabSection("More") {
                Tab(value: Pane.search, role: .search) { Text("Search page") }
                if showsExtra {
                    Tab("Hidden", systemImage: "eye.slash", value: Pane.hidden) { Text("Hidden page") }.hidden()
                }
            }
        }
    }
}

private struct ValuelessTabsHost: View {
    var body: some View {
        TabView {
            Tab("One", systemImage: "1.circle") { Text("Page one") }
            Tab("Two", systemImage: "2.circle") { Text("Page two") }.disabled(true)
            ForEach(["Three", "Four"], id: \.self) { name in
                Tab(name, systemImage: "circle") { Text("Page \(name)") }
            }
        }
    }
}

private struct Person: Identifiable, Hashable {
    let id: Int
    let name: String
    let age: Int
    var children: [Person]? = nil
}

/// A row with Boolean and optional values, for the columns iOS sorts by them.
private struct Chore: Identifiable {
    let id: Int
    let done: Bool
    let due: Int?
    let note: String?
    let urgent: Bool?
}

private let people = [Person(id: 1, name: "Ada", age: 36), Person(id: 2, name: "Grace", age: 85), Person(id: 3, name: "Alan", age: 41)]

private struct SortedTableHost: View {
    @State var order = [KeyPathComparator(\Person.name)]
    @State var selection: Person.ID?
    var regular = true

    var body: some View {
        VStack {
            Table(people.sorted(using: order), selection: $selection, sortOrder: $order) {
                TableColumn("Name", value: \.name)
                TableColumn("Age", value: \.age) { Text("\($0.age) years") }
                    .width(80)
            }
            Text("Selected \(selection.map(String.init) ?? "none")")
            Text("Order \(order.first?.order == .forward ? "forward" : "reverse")")
        }
        .environment(\.horizontalSizeClass, regular ? .regular : .compact)
    }
}

private struct RowBuilderTableHost: View {
    @State var expanded = false

    var body: some View {
        Table(of: Person.self) {
            TableColumn("Name", value: \.name)
            TableColumn("Age") { Text("\($0.age)") }
        } rows: {
            Section("Team") {
                TableRow(people[0])
                DisclosureTableRow(people[1], isExpanded: $expanded) {
                    TableRow(Person(id: 4, name: "Child", age: 9))
                }
            }
            TableRow(people[2]).selectionDisabled()
        }
        .environment(\.horizontalSizeClass, .regular)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TabTableShareTests {
    private func tabController(_ hosted: Hosted<some View>) throws -> UITabBarController {
        try #require(hosted.controller.children.compactMap { $0 as? UITabBarController }.first)
    }

    @Test func tabsMakeTabBarItemsWithTheirValuesBadgesAndRoles() async throws {
        let hosted = Hosted(TabContentHost())
        await hosted.settle()
        let tabs = try tabController(hosted)
        let items = (tabs.viewControllers ?? []).compactMap(\.tabBarItem)
        // The hidden tab isn't in the bar, and the section's tabs are, after the others.
        #expect(items.map(\.title) == ["Home", "Inbox", "Search"])
        #expect(items[1].badgeValue == "4")
        #expect(items[1].accessibilityIdentifier == "inbox-tab")
        #expect(items[2].image != nil)
        #expect(tabs.selectedIndex == 1)
    }

    @Test func selectingATabSetsTheSelectionToItsValue() async throws {
        let hosted = Hosted(TabContentHost())
        await hosted.settle()
        let tabs = try tabController(hosted)
        let search = try #require(tabs.viewControllers?[2])
        tabs.selectedIndex = 2
        tabs.delegate?.tabBarController(tabs, didSelect: search)
        await hosted.settle()
        #expect(hosted.texts.contains("Search page"))
    }

    @Test func tabsWithoutValuesSelectByPositionAndCanBeDisabled() async throws {
        let hosted = Hosted(ValuelessTabsHost())
        await hosted.settle()
        let tabs = try tabController(hosted)
        let items = (tabs.viewControllers ?? []).compactMap(\.tabBarItem)
        #expect(items.map(\.title) == ["One", "Two", "Three", "Four"])
        #expect(items[1].isEnabled == false)
        #expect(items[0].isEnabled)
        #expect(tabs.selectedIndex == 0)
    }

    @Test func tabContentBuilderKeepsEveryKindOfContent() {
        let content = TabContentBuilder<Int>.buildBlock(
            Tab("A", systemImage: "a.circle", value: 1) { Text("A") },
            Group { Tab("B", systemImage: "b.circle", value: 2) { Text("B") } },
            AnyTabContent(Tab("C", systemImage: "c.circle", value: 3) { Text("C") }.badge("new"))
        )
        let entries = _tabEntries(of: content)
        #expect(entries.map(\_TabEntry.value) == [AnyHashable(1), AnyHashable(2), AnyHashable(3)])
        #expect(entries[2].badge == "new")
    }

    @Test func tableInRegularWidthShowsEveryColumnUnderAHeaderRow() async throws {
        let hosted = Hosted(SortedTableHost(), size: CGSize(width: 800, height: 600))
        await hosted.settle()
        #expect(hosted.frame(of: "Name") != nil)
        #expect(hosted.frame(of: "Age") != nil)
        let ada = try #require(hosted.frame(of: "Ada"))
        let age = try #require(hosted.frame(of: "36 years"))
        #expect(abs(ada.midY - age.midY) < 1)
        #expect(age.minX > ada.maxX)
        // Sorted by name.
        let names = hosted.texts.filter { ["Ada", "Alan", "Grace"].contains($0) }
        #expect(names == ["Ada", "Alan", "Grace"])
    }

    @Test func tappingASortableHeaderReversesTheOrderAndTappingARowSelectsIt() async throws {
        let hosted = Hosted(SortedTableHost(), size: CGSize(width: 800, height: 600))
        await hosted.settle()
        await hosted.tap(text: "Name")
        await hosted.settle()
        #expect(hosted.texts.contains("Order reverse"))
        let names = hosted.texts.filter { ["Ada", "Alan", "Grace"].contains($0) }
        #expect(names == ["Grace", "Alan", "Ada"])
        await hosted.tap(text: "Alan")
        await hosted.settle()
        #expect(hosted.texts.contains("Selected 3"))
    }

    @Test func tableInCompactWidthShowsTheFirstColumnAsAList() async throws {
        let hosted = Hosted(SortedTableHost(regular: false), size: CGSize(width: 390, height: 700))
        await hosted.settle()
        #expect(hosted.frame(of: "Ada") != nil)
        #expect(hosted.frame(of: "36 years") == nil)
        #expect(hosted.frame(of: "Age") == nil)
    }

    @Test func rowBuilderTablesShowSectionsAndDisclosureRows() async throws {
        let hosted = Hosted(RowBuilderTableHost(), size: CGSize(width: 800, height: 600))
        await hosted.settle()
        #expect(hosted.frame(of: "Team") != nil)
        #expect(hosted.frame(of: "Grace") != nil)
        #expect(hosted.frame(of: "Child") == nil)
        let chevrons = hosted.all(UIImageView.self).filter { $0.window != nil }
        #expect(!chevrons.isEmpty)
    }

    @Test func outlineTablesExpandRowsWithChildren() async throws {
        let tree = [Person(id: 10, name: "Parent", age: 60, children: [Person(id: 11, name: "Kid", age: 20)])]
        let hosted = Hosted(Table(tree, children: \.children) {
            TableColumn("Name", value: \.name)
        }.environment(\.horizontalSizeClass, .regular), size: CGSize(width: 800, height: 600))
        await hosted.settle()
        #expect(hosted.frame(of: "Parent") != nil)
        #expect(hosted.frame(of: "Kid") == nil)
    }

    /// Columns of Booleans and optional values build and sort as on iOS: false first, rows without a value first,
    /// and the other way round in reverse.
    @Test func booleanAndOptionalColumnsSortTheirRows() throws {
        let chores = [
            Chore(id: 1, done: true, due: 3, note: "b", urgent: true),
            Chore(id: 2, done: false, due: nil, note: nil, urgent: nil),
            Chore(id: 3, done: true, due: 1, note: "a", urgent: false),
        ]
        func ids(_ comparator: KeyPathComparator<Chore>?, reversed: Bool = false, _ rows: [Chore] = chores) throws -> [Int] {
            var comparator = try #require(comparator)
            if reversed { comparator.order = .reverse }
            return rows.sorted(using: comparator).map(\.id)
        }
        let done = TableColumn("Done", value: \Chore.done) { Text($0.done ? "Yes" : "No") }
        #expect(try ids(done.comparator, Array(chores.prefix(2))) == [2, 1])
        #expect(try ids(done.comparator, reversed: true, Array(chores.prefix(2))) == [1, 2])
        let due = TableColumn(Text("Due"), value: \Chore.due) { Text("\($0.due ?? 0)") }
        #expect(try ids(due.comparator) == [2, 3, 1])
        #expect(try ids(due.comparator, reversed: true) == [1, 3, 2])
        let note = TableColumn("Note", value: \Chore.note) { Text($0.note ?? "") }
        #expect(try ids(note.comparator) == [2, 3, 1])
        let urgent = TableColumn("Urgent" as String, value: \Chore.urgent) { Text("\($0.urgent ?? false)") }
        #expect(try ids(urgent.comparator) == [2, 3, 1])
        #expect(try ids(urgent.comparator, reversed: true) == [1, 3, 2])
        // A string column with content sorts by the string, and its comparator can be given.
        let named = TableColumn("Name", value: \Person.name, comparator: .lexical) { Text($0.name) }
        #expect(try #require(named.comparator).compare(people[0], people[1]) == .orderedAscending)
    }

    @Test func columnBuilderResolvesColumnsWithTheirWidthsAndAlignment() {
        let columns = TableColumnBuilder<Person, Never>.buildBlock(
            TableColumn<Person, Never, Text, Text>("Name", value: \.name).width(min: 50, ideal: 100, max: 200),
            TableColumn("Age") { (person: Person) in Text("\(person.age)") }.alignment(.trailing),
            TableColumnForEach(0..<2) { index in TableColumn("Extra \(index)") { (_: Person) in Text("-") } }
        )
        let entries = _tableColumnEntries(of: columns)
        #expect(entries.count == 4)
        #expect(entries[0].minWidth == 50 && entries[0].idealWidth == 100 && entries[0].maxWidth == 200)
        #expect(entries[1].alignment == .trailing)
    }

    @Test func standardValuesAreTransferable() async throws {
        #expect(String.exportedContentTypes().contains(.utf8PlainText))
        let data = try await "hello".exported(as: .plainText)
        #expect(String(decoding: data, as: UTF8.self) == "hello")
        let url = try await URL(importing: Data("https://example.com/a".utf8), contentType: .url)
        #expect(url.absoluteString == "https://example.com/a")
        #expect(try await Data([1, 2]).exported(as: nil) == Data([1, 2]))
    }

    @Test func shareLinkPresentsTheShareSheetWithItsItemsAndSubject() async throws {
        let hosted = Hosted(ShareLink(item: URL(string: "https://example.com")!, subject: Text("Look"), message: Text("See this")))
        await hosted.settle()
        #expect(hosted.texts.contains("Share"))
        await hosted.tap(text: "Share")
        await hosted.settle(until: { hosted.controller.presentedViewController is UIActivityViewController })
        let sheet = try #require(hosted.controller.presentedViewController as? UIActivityViewController)
        let items = try #require(Mirror(reflecting: sheet).children.first { $0.label == "_items" }?.value as? [Any])
        #expect(items.count == 2)
        #expect(items.first as? String == "See this")
        let source = try #require(items.last as? _SubjectActivityItem)
        #expect(source.subject == "Look")
        #expect(source.item as? URL == URL(string: "https://example.com"))
    }

    @Test func shareLinkExportsOtherTransferableItemsToFiles() async throws {
        let item = await _ShareSheetItems.activityItem(for: Data("bytes".utf8))
        let url = try #require(item as? URL)
        #expect(url.isFileURL)
        #expect(try Data(contentsOf: url) == Data("bytes".utf8))
        #expect(await _ShareSheetItems.activityItem(for: "text") as? String == "text")
    }

    @Test func sharePreviewsKeepTheirTitles() {
        let preview = SharePreview("Photo", image: Data())
        #expect(preview.title.plainString(in: EnvironmentValues()) == "Photo")
        #expect(SharePreview<Never, Never>("Only a title").image == nil)
    }
}
}
