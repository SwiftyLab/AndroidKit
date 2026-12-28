import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct Topic: Identifiable {
    let id: Int
    let name: String
}

private final class Filters {
    var query = "cl"
    var tags = [Topic(id: 1, name: "Indoors"), Topic(id: 2, name: "Weekend")]
    var presented = false
    var submitted: [String] = []

    func binding<T>(_ path: ReferenceWritableKeyPath<Filters, T>) -> Binding<T> {
        Binding(get: { self[keyPath: path] }, set: { self[keyPath: path] = $0 })
    }
}

private struct WorkshopSearch: View {
    let filters: Filters
    let suggested = [Topic(id: 3, name: "Beginner")]

    var body: some View {
        NavigationStack {
            Text("All sessions")
                .searchable(text: filters.binding(\.query), tokens: filters.binding(\.tags), suggestedTokens: .constant(suggested),
                            isPresented: filters.binding(\.presented), placement: .navigationBarDrawer(displayMode: .always),
                            prompt: "Filter sessions") { tag in
                    Text(tag.name)
                }
                .searchSuggestions {
                    Text("Clay studio").searchCompletion("Pottery")
                    Text("By number").searchCompletion(suggested[0])
                    Text("Nearby")
                }
                .searchToolbarBehavior(.minimize)
                .searchPresentationToolbarBehavior(.avoidHidingContent)
                .tabViewSearchActivation(.searchTabSelection)
                .onSubmit(of: .search) { filters.submitted.append(filters.query) }
        }
    }
}

private struct Registration: Identifiable {
    let id: Int
    let name: String
    let room: String
    var children: [Registration]? = nil
}

private let registrations = [
    Registration(id: 1, name: "Denim", room: "West"),
    Registration(id: 2, name: "Silk", room: "East"),
    Registration(id: 3, name: "Wool", room: "North"),
]

private struct RegistrationTable: View {
    @State var selection = Set<Int>()
    @State var order = [KeyPathComparator(\Registration.name)]

    var body: some View {
        VStack {
            Table(registrations.sorted(using: order), selection: $selection, sortOrder: $order) {
                TableColumn("Cloth", value: \.name).width(min: 100, ideal: 150, max: 300)
                TableColumn("Room", value: \.room).width(170)
            }
            .tableStyle(.inset)
            Text("Selected \(selection.count)")
        }
        .environment(\.horizontalSizeClass, .regular)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SearchAndTableFlowTests {
    @Test func choosingNavSuggestionsUpdatesTextAndTokenBindings() async throws {
        let filters = Filters()
        let hosted = Hosted(WorkshopSearch(filters: filters))
        await hosted.settle()
        let nav = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        let search = try #require(nav.topViewController?.navigationItem.searchController)
        let bar = search.searchBar
        let field = bar.searchTextField
        #expect(!search.hidesNavigationBarDuringPresentation)
        #expect(bar.placeholder == "Filter sessions")
        #expect(field.tokens.compactMap { $0.representedObject as? String } == ["Indoors", "Weekend"])
        let suggestions = try #require(field.searchSuggestions)
        try #require(suggestions.count == 4)
        let updater = try #require(search.searchResultsUpdater)
        updater.updateSearchResults(for: search, selecting: suggestions[0])
        #expect(bar.text == "Pottery" && filters.query == "Pottery")
        bar.delegate?.searchBarSearchButtonClicked(bar)
        #expect(filters.submitted == ["Pottery"])
        updater.updateSearchResults(for: search, selecting: suggestions[1])
        #expect(filters.query == "3")
        updater.updateSearchResults(for: search, selecting: suggestions[2])
        #expect(filters.query == "3")
        updater.updateSearchResults(for: search, selecting: suggestions[3])
        #expect(filters.query.isEmpty && filters.tags.map(\.id) == [1, 2, 3])
    }

    @Test(arguments: [true, false])
    func deletingAnInlineTokenRemovesTheRightItem(editable: Bool) async throws {
        let filters = Filters()
        let tags = filters.binding(\.tags)
        let query = filters.binding(\.query)
        let presented = filters.binding(\.presented)
        let view: AnyView
        if editable {
            view = AnyView(Text("Options").searchable(text: query, editableTokens: tags, isPresented: presented,
                                                      placement: .toolbarPrincipal, prompt: "Browse" as String) { token in
                Text(token.wrappedValue.name)
            })
        } else {
            view = AnyView(Text("Options").searchable(text: query, tokens: tags, isPresented: presented,
                                                      placement: .sidebar, prompt: "Browse") { Text($0.name) })
        }
        let hosted = Hosted(view)
        await hosted.settle()
        let bar = try #require(hosted.all(UISearchBar.self).first)
        #expect(bar.placeholder == "Browse")
        let delegate = try #require(bar.delegate)
        delegate.searchBarTextDidBeginEditing(bar)
        #expect(filters.presented)
        try #require(bar.searchTextField.tokens.count == 2)
        let index = editable ? 0 : 1
        bar.searchTextField.removeToken(at: index)
        delegate.searchBar(bar, textDidChange: "Blue")
        #expect(filters.query == "Blue")
        #expect(filters.tags.map(\.id) == [editable ? 2 : 1])
        bar.text = ""
        delegate.searchBarTextDidEndEditing(bar)
        #expect(!filters.presented)
    }

    @Test(arguments: [true, false])
    func onlyHidingTheMenuSuppressesSearchSuggestions(hideMenu: Bool) async throws {
        let hosted = Hosted(Text("Browse")
            .searchable(text: .constant(""), tokens: .constant([Topic]()), suggestedTokens: .constant([Topic(id: 1, name: "New")]),
                        prompt: "Search" as String) { Text($0.name) }
            .searchSuggestions(.hidden, for: hideMenu ? .menu : .content))
        await hosted.settle()
        let field = try #require(hosted.all(UISearchBar.self).first?.searchTextField)
        #expect((field.searchSuggestions?.count ?? 0) == (hideMenu ? 0 : 1))
    }

    @Test func multiSelectionSurvivesSortingByASecondColumn() async throws {
        let hosted = Hosted(RegistrationTable(), size: CGSize(width: 800, height: 600))
        await hosted.settle()
        await hosted.tap(text: "Wool")
        await hosted.tap(text: "Silk")
        #expect(hosted.texts.contains("Selected 2"))
        await hosted.tap(text: "Room")
        await hosted.settle()
        func names() -> [String] { hosted.texts.filter { ["Denim", "Wool", "Silk"].contains($0) } }
        #expect(names() == ["Silk", "Wool", "Denim"])
        await hosted.tap(text: "Room")
        await hosted.settle()
        #expect(names() == ["Denim", "Wool", "Silk"])
        await hosted.tap(text: "Wool")
        #expect(hosted.texts.contains("Selected 1"))
        await hosted.tap(text: "Silk")
        #expect(hosted.texts.contains("Selected 0"))
    }

    @Test func explicitRowsHonorDisabledSelectionAndExpandUsingTheBinding() async throws {
        var selected = Set<Int>()
        var expanded = false
        let selection = Binding(get: { selected }, set: { selected = $0 })
        let disclosure = Binding(get: { expanded }, set: { expanded = $0 })
        let hosted = Hosted(Table(of: Registration.self, selection: selection) {
            TableColumn("Cloth", value: \.name)
        } rows: {
            DisclosureTableRow(registrations[0], isExpanded: disclosure) {
                TableRow(registrations[1]).contextMenu { Button("Copy") {} }
            }
            TableRow(registrations[2]).draggable("Wool").selectionDisabled()
        }.tableStyle(.automatic).environment(\.horizontalSizeClass, .regular),
        size: CGSize(width: 800, height: 600))
        await hosted.settle()
        #expect(hosted.frame(of: "Silk") == nil)
        await hosted.tap(text: "Wool")
        #expect(selected.isEmpty)
        await hosted.tap(text: "Denim")
        #expect(selected == [1])
        let arrow = try #require(hosted.all(UIImageView.self).first { $0.window != nil })
        let rect = arrow.convert(arrow.bounds, to: hosted.window)
        await hosted.tap(CGPoint(x: rect.midX, y: rect.midY))
        #expect(expanded)
    }
}
}
