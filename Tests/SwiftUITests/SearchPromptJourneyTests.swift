import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct CatalogFilter: Identifiable {
    let id: String
}

private struct QueryScope: View {
    @Environment(\.self) var environment
    let capture: (EnvironmentValues) -> Void
    var body: some View {
        let _ = capture(environment)
        Text("Results")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct SearchPromptJourneyTests {
    private let name = "Catalog"
    private let key: LocalizedStringKey = "Catalog"
    private let resource = LocalizedStringResource("Catalog")

    @Test func allPromptTypesKeepTheQueryAndNotifyPresentationBindings() async throws {
        let state = State(initialValue: "pen")
        let active = State(initialValue: false)
        let query = state.projectedValue
        let presented = active.projectedValue
        let content = Text("Results")
        let title = Text(name)
        let simple = [
            AnyView(content.searchable(text: query, prompt: name)),
            AnyView(content.searchable(text: query, prompt: resource))
        ]
        let managed = [
            AnyView(content.searchable(text: query, isPresented: presented, prompt: name)),
            AnyView(content.searchable(text: query, isPresented: presented, prompt: key)),
            AnyView(content.searchable(text: query, isPresented: presented, prompt: resource))
        ]
        let suggested = [
            AnyView(content.searchable(text: query, prompt: name) { Text("Paper") }),
            AnyView(content.searchable(text: query, prompt: key) { Text("Paper") }),
            AnyView(content.searchable(text: query, prompt: title) { Text("Paper") })
        ]
        for (views, tracksPresentation, count) in [(simple, false, 0), (managed, true, 0), (suggested, false, 1)] {
            for view in views {
                state.wrappedValue = "pen"
                let host = Hosted(view)
                await host.settle()
                let bar = try #require(host.all(UISearchBar.self).first)
                let delegate = try #require(bar.delegate)
                #expect(bar.text == "pen" && bar.placeholder == name)
                #expect((bar.searchTextField.searchSuggestions?.count ?? 0) == count)
                delegate.searchBarTextDidBeginEditing(bar)
                #expect(active.wrappedValue == tracksPresentation)
                delegate.searchBar(bar, textDidChange: "paper")
                #expect(query.wrappedValue == "paper")
                bar.text = ""
                delegate.searchBarTextDidEndEditing(bar)
                #expect(!active.wrappedValue)
            }
        }
    }

    @Test func deletingAnInlineFilterUpdatesTheBoundCollectionAcrossTokenBuilders() async throws {
        let query = Binding<String>.constant("")
        let filters = State(initialValue: [CatalogFilter(id: "Ink"), CatalogFilter(id: "Paper")])
        let tokens = filters.projectedValue
        let suggested = Binding.constant([CatalogFilter(id: "Card")])
        let active = Binding.constant(false)
        let row = Text("Catalog")
        let fixed = [
            AnyView(row.searchable(text: query, tokens: tokens, prompt: name) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, prompt: key) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, prompt: resource) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, isPresented: active, prompt: resource) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, isPresented: active, prompt: name) { Text($0.id) })
        ]
        let editable = [
            AnyView(row.searchable(text: query, editableTokens: tokens, prompt: name) { Text($0.wrappedValue.id) }),
            AnyView(row.searchable(text: query, editableTokens: tokens, prompt: key) { Text($0.wrappedValue.id) }),
            AnyView(row.searchable(text: query, editableTokens: tokens, prompt: resource) { Text($0.wrappedValue.id) }),
            AnyView(row.searchable(text: query, editableTokens: tokens, isPresented: active, prompt: key) { Text($0.wrappedValue.id) }),
            AnyView(row.searchable(text: query, editableTokens: tokens, isPresented: active, prompt: resource) { Text($0.wrappedValue.id) })
        ]
        let suggestions = [
            AnyView(row.searchable(text: query, tokens: tokens, suggestedTokens: suggested, prompt: key) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, suggestedTokens: suggested, prompt: resource) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, suggestedTokens: suggested, isPresented: active,
                                   prompt: resource) { Text($0.id) }),
            AnyView(row.searchable(text: query, tokens: tokens, suggestedTokens: suggested, isPresented: active,
                                   prompt: name) { Text($0.id) })
        ]
        for (views, count) in [(fixed, 0), (editable, 0), (suggestions, 1)] {
            for view in views {
                tokens.wrappedValue = [CatalogFilter(id: "Ink"), CatalogFilter(id: "Paper")]
                let host = Hosted(view)
                await host.settle()
                let bar = try #require(host.all(UISearchBar.self).first)
                #expect(bar.placeholder == name)
                let field = bar.searchTextField
                #expect(field.tokens.compactMap { $0.representedObject as? String } == ["Ink", "Paper"])
                #expect((field.searchSuggestions?.count ?? 0) == count)
                try #require(field.tokens.count == 2)
                field.removeToken(at: 0)
                bar.delegate?.searchBar(bar, textDidChange: "")
                #expect(filters.wrappedValue.map(\.id) == ["Paper"])
            }
        }
    }

    @Test func scopeSelectionAndDismissalReachTheInlineSearchBar() async throws {
        let focused = FocusState<Bool>()
        let field = FocusState<String?>()
        #expect(Set([SearchToolbarBehavior.automatic, .minimize, .automatic]).count == 2)
        #expect(Set([TabSearchActivation.automatic, .searchTabSelection, .automatic]).count == 2)
        #expect(EnvironmentValues().searchSuggestionsPlacement == .automatic)
        for activation in [SearchScopeActivation.onTextEntry, .onSearchPresentation] {
            var values = EnvironmentValues()
            let selection = State(initialValue: 0)
            let content = QueryScope { values = $0 }
                .searchable(text: .constant("Map"))
                .searchFocused(focused.projectedValue).searchFocused(field.projectedValue, equals: "search")
                .searchSelection(.constant(nil)).searchToolbarBehavior(.automatic)
                .searchPresentationToolbarBehavior(.automatic).tabViewSearchActivation(.automatic)
            let host = Hosted(content.searchScopes(selection.projectedValue, activation: activation) {
                Text("All").tag(0)
                Text("Nearby").tag(1)
            })
            await host.settle()
            let bar = try #require(host.all(UISearchBar.self).first)
            #expect(values.searchSuggestionsPlacement != .content)
            #expect(bar.scopeButtonTitles == ["All", "Nearby"])
            bar.delegate?.searchBar(bar, selectedScopeButtonIndexDidChange: 1)
            #expect(selection.wrappedValue == 1)
            #expect(bar.text == "Map")
            values.dismissSearch()
            #expect(bar.text == "")
        }
    }

    @Test func anEmptySearchReportsTheQueryAndRecoveryHint() {
        let host = Hosted(VStack {
            SearchUnavailableContent.Label(text: "Ink")
            SearchUnavailableContent.Description()
            SearchUnavailableContent.Actions()
        })
        #expect(host.texts.contains("No Results for “Ink”"))
        #expect(host.texts.contains("Check the spelling or try a new search."))
        #expect(host.all(UIButton.self).isEmpty)
    }
}
}
