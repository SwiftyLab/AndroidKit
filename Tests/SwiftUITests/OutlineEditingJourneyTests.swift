import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct OutlineBook: Identifiable {
    let id: Int
    var name: String
    var notes: [OutlineBook]?
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct OutlineEditingJourneyTests {
    private let books = [
        OutlineBook(id: 1, name: "Guide", notes: [OutlineBook(id: 3, name: "Footnote")]),
        OutlineBook(id: 2, name: "Index")
    ]
    private let one = Binding<Int?>.constant(2)
    private let many = Binding<Set<Int>>.constant([1, 2])

    @Test func treeAndOutlineListsRevealOnlyTheSelectedBranch() async {
        let row: (OutlineBook) -> Text = { Text($0.name) }
        let root = books[0]
        let trees = [
            AnyView(OutlineGroup(root, children: \.notes, content: row)),
            AnyView(OutlineGroup(root, id: \.id, children: \.notes, content: row)),
            AnyView(OutlineGroup(books, id: \.id, children: \.notes, content: row)),
            AnyView(List(books, children: \.notes, rowContent: row)),
            AnyView(List(books, id: \.id, children: \.notes, rowContent: row)),
            AnyView(List(books, children: \.notes, selection: one, rowContent: row)),
            AnyView(List(books, id: \.id, children: \.notes, selection: one, rowContent: row)),
            AnyView(List(books, children: \.notes, selection: many, rowContent: row)),
            AnyView(List(books, id: \.id, children: \.notes, selection: many, rowContent: row))
        ]
        for (index, tree) in trees.enumerated() {
            let host = Hosted(tree)
            await host.settle()
            #expect(host.texts.contains("Guide") && !host.texts.contains("Footnote"))
            await host.tap(text: "Guide")
            await host.settle()
            #expect(host.texts.contains("Footnote"))
            #expect(host.texts.contains("Index") == (index >= 2))
            await host.tap(text: "Guide")
            await host.settle()
            #expect(!host.texts.contains("Footnote"))
        }
    }

    @Test func plainAndSelectableListsRetainCollectionOrder() {
        let row: (OutlineBook) -> Text = { Text($0.name) }
        let lists = [
            AnyView(List(books, rowContent: row)),
            AnyView(List(books, id: \.id, rowContent: row)),
            AnyView(List(books, selection: one, rowContent: row)),
            AnyView(List(books, id: \.id, selection: one, rowContent: row)),
            AnyView(List(books, selection: many, rowContent: row)),
            AnyView(List(books, id: \.id, selection: many, rowContent: row))
        ]
        for list in lists {
            let hosted = Hosted(list)
            #expect(hosted.texts.filter { !$0.isEmpty } == ["Guide", "Index"])
        }
        let ranges = [
            AnyView(List(3..<6) { Text("Page \($0)") }),
            AnyView(List(3..<6, selection: one) { Text("Page \($0)") }),
            AnyView(List(3..<6, selection: many) { Text("Page \($0)") })
        ]
        for range in ranges {
            let hosted = Hosted(range)
            #expect(hosted.texts.filter { !$0.isEmpty } == ["Page 3", "Page 4", "Page 5"])
        }
    }

    @Test func editingThroughBoundRowsWritesOnlyTheChosenBook() async {
        let state = State(initialValue: books)
        let data = state.projectedValue
        let row: (Binding<OutlineBook>) -> Button<Text> = { book in
            Button(book.wrappedValue.name) { book.name.wrappedValue = "Updated" }
        }
        let lists = [
            AnyView(List(data, rowContent: row)),
            AnyView(List(data, selection: one, rowContent: row)),
            AnyView(List(data, selection: many, rowContent: row)),
            AnyView(List(data, editActions: .all, rowContent: row)),
            AnyView(List(data, editActions: .all, selection: one, rowContent: row)),
            AnyView(List(data, editActions: .all, selection: many, rowContent: row)),
            AnyView(List(data, id: \.id, rowContent: row)),
            AnyView(List(data, id: \.id, selection: one, rowContent: row)),
            AnyView(List(data, id: \.id, selection: many, rowContent: row)),
            AnyView(List(data, id: \.id, editActions: .all, rowContent: row)),
            AnyView(List(data, id: \.id, editActions: .all, selection: one, rowContent: row)),
            AnyView(List(data, id: \.id, editActions: .all, selection: many, rowContent: row))
        ]
        for list in lists {
            state.wrappedValue = books
            let hosted = Hosted(list)
            await hosted.settle()
            await hosted.tap(text: "Index")
            await hosted.settle()
            #expect(state.wrappedValue.map(\.name) == ["Guide", "Updated"])
            #expect(state.wrappedValue.map(\.id) == [1, 2])
        }
    }

    @Test func dynamicSectionAndDisclosureLabelsRevealNestedRows() async {
        let expanded = State(initialValue: false)
        let hosted = Hosted(List {
            Section(String("Library")) {
                DisclosureGroup(String("First")) { Text("Chapter") }
                DisclosureGroup(String("Last"), isExpanded: expanded.projectedValue) { Text("End") }
            }
            Section(String("Notes"), isExpanded: Binding.constant(true)) { Text("Notes row") }
        })
        await hosted.settle()
        #expect(hosted.texts.contains("Notes row"))
        await hosted.tap(text: "First")
        await hosted.settle()
        #expect(hosted.texts.contains("Chapter"))
        await hosted.tap(text: "Last")
        #expect(expanded.wrappedValue)
    }
}
}
