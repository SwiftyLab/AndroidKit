import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct SearchTag: Identifiable {
    var id: Int
    var title: String
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SearchPresentationAndTokenTests {
    @Test func navigationSearchTracksPresentationEditsAndInnerScopes() async throws {
        let query = State(initialValue: "blue")
        let scope = State(initialValue: -1)
        let presented = State(initialValue: false)
        let hosted = Hosted(NavigationStack {
            Text("Catalog")
                .searchScopes(scope.projectedValue) {
                    Text("Title").tag(1)
                    Text("Author").tag(2)
                }
                .searchSuggestions {
                    Text("Blue jacket").searchCompletion("Jacket")
                    Image(systemName: "book")
                }
                .searchable(text: query.projectedValue, isPresented: presented.projectedValue, prompt: "Find")
        })
        await hosted.settle()
        let navigation = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
        let controller = try #require(navigation.topViewController?.navigationItem.searchController)
        let coordinator = try #require(controller.delegate as? _SearchCoordinator)
        let node = try #require(coordinator.node)
        let bar = controller.searchBar
        #expect(bar.text == "blue")
        #expect(bar.showsScopeBar && bar.scopeButtonTitles == ["Title", "Author"])
        #expect(bar.selectedScopeButtonIndex == 0)
        coordinator.willPresentSearchController(controller)
        #expect(presented.wrappedValue)
        coordinator.didPresentSearchController(controller)
        node.contextForSuggestions.focus?(true)
        #expect(controller.isActive)
        bar.text = "new"
        coordinator.updateSearchResults(for: controller)
        #expect(query.wrappedValue == "new")
        coordinator.searchBar(bar, selectedScopeButtonIndexDidChange: 1)
        #expect(scope.wrappedValue == 2)
        let first = try #require(bar.searchTextField.searchSuggestions?.first)
        coordinator.updateSearchResults(for: controller, selecting: first)
        #expect(query.wrappedValue == "Jacket" && bar.text == "Jacket")
        node.contextForSuggestions.focus?(false)
        coordinator.didDismissSearchController(controller)
        controller.isActive = false
        #expect(!presented.wrappedValue && !bar.searchTextField.isFirstResponder)
    }

    @Test func inlineTokenEditsAndFocusShareTheSearchBarState() async throws {
        let query = State(initialValue: "")
        let tags = State(initialValue: [SearchTag(id: 1, title: "North"), SearchTag(id: 2, title: "East")])
        let focus = FocusState<Bool>()
        var editable: Binding<SearchTag>?
        let hosted = Hosted(Text("Directory")
            .searchable(text: query.projectedValue, editableTokens: tags.projectedValue) { token in
                let _ = editable = token
                Text(token.wrappedValue.title)
            }
            .searchFocused(focus.projectedValue))
        await hosted.settle()
        let bar = try #require(hosted.all(UISearchBar.self).first)
        let coordinator = try #require(bar.delegate as? _SearchCoordinator)
        let node = try #require(coordinator.node)
        let edit = try #require(editable)
        #expect(edit.wrappedValue.id == 2)
        edit.wrappedValue.title = "West"
        node.syncController()
        #expect(tags.wrappedValue.map(\.title) == ["North", "West"])
        #expect(bar.searchTextField.tokens.map { $0.representedObject as? String } == ["North", "West"])
        node.contextForSuggestions.focus?(true)
        #expect(bar.searchTextField.isFirstResponder)
        let anonymous = UISearchToken(icon: nil, text: "")
        bar.searchTextField.tokens = [anonymous]
        coordinator.searchBar(bar, textDidChange: "query")
        #expect(tags.wrappedValue.map(\.title) == ["West"] && query.wrappedValue == "query")
        bar.searchTextField.tokens = []
        coordinator.searchBar(bar, textDidChange: "")
        #expect(tags.wrappedValue.isEmpty && query.wrappedValue.isEmpty)
        node.contextForSuggestions.focus?(false)
        #expect(!bar.searchTextField.isFirstResponder)
    }

    @Test func nestedMenuSectionsDeliverTheirOwnUIButtonActions() throws {
        var events: [String] = []
        let nested = Menu {
            Button("Delete", role: .destructive) { events.append("delete") }
            Button("Archive") { events.append("archive") }
        } label: { Text("Manage") } primaryAction: { events.append("manage") }
        let host = Hosted(Menu {
            nested
            Section {
                Button("Print") { events.append("print") }
            } header: { Text("Share") }
        } label: { Text("More") } primaryAction: { events.append("more") })
        let button = try #require(host.all(_MenuButton.self).first)
        let menu = try #require(button.menu)
        #expect(!button.showsMenuAsPrimaryAction)
        button.sendActions(for: .touchUpInside)
        let groups = menu.children.compactMap { $0 as? UIMenu }
        try #require(groups.count == 2)
        #expect(groups.map(\.title) == ["Manage", "Share"])
        #expect(groups[1].options.contains(.displayInline))
        let delete = try #require(groups[0].children.first as? UIAction)
        let printAction = try #require(groups[1].children.first as? UIAction)
        #expect(delete.attributes.contains(.destructive) && !printAction.attributes.contains(.destructive))
        nested.anyPrimaryAction?()
        delete._handler(delete)
        printAction._handler(printAction)
        #expect(events == ["more", "manage", "delete", "print"])
    }
}
}
