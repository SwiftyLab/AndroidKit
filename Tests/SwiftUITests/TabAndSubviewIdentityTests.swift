import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct CategoryRow: Identifiable {
    let id: Int
    let title: String
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct TabAndSubviewIdentityTests {
        private let rows = [CategoryRow(id: 8, title: "Local"), CategoryRow(id: 2, title: "Remote")]

        @Test func repeatedTabsKeepIdentifiersSeparateFromDisplayOrderAndSelection() {
            func tab(_ index: Int) -> Tab<Int, Text, EmptyView> {
                Tab(value: index) { Text("Details \(index)") }
            }
            func optional(_ index: Int) -> Tab<Int?, Text, EmptyView> {
                Tab(value: index) { Text("Details \(index)") }
            }
            let requiredByID = ForEach(rows) { tab($0.id) }
            let optionalByID = ForEach(rows) { optional($0.id) }
            let requiredByTitle = ForEach(rows, id: \.title) { tab($0.id) }
            let optionalByTitle = ForEach(rows, id: \.title) { optional($0.id) }
            let requiredByRange = ForEach(5..<8) { tab($0) }
            let optionalByRange = ForEach(5..<8) { optional($0) }
            #expect(rows.map(requiredByID.idOf) == [8, 2])
            #expect(rows.map(optionalByID.idOf) == [8, 2])
            #expect(rows.map(requiredByTitle.idOf) == ["Local", "Remote"])
            #expect(rows.map(optionalByTitle.idOf) == ["Local", "Remote"])
            #expect(requiredByRange.data.map(requiredByRange.idOf) == [5, 6, 7])
            #expect(optionalByRange.data.map(optionalByRange.idOf) == [5, 6, 7])
            #expect(requiredByTitle._tabEntries().compactMap { $0.value?.base as? Int } == [8, 2])
            let absent: Tab<Int, Text, EmptyView>? = nil
            #expect(absent._tabEntries().isEmpty)
            let visible = Optional(tab(8))
            #expect(visible._tabEntries().first?.value == AnyHashable(8))
            let label = DefaultTabLabel(title: Text("Local"), image: nil)
            #expect(ViewInspection.text(in: label) == "Local")
            #expect(ViewInspection.image(in: label) == nil)
        }

        @Test func subviewIdentitiesFollowRowsWhenTheOrderChanges() throws {
            func extract(_ elements: [CategoryRow]) -> [Subview] {
                let content = ForEach(elements) { item in
                    Text(item.title).tag(item.id).searchCompletion(item.title)
                }
                return _Subviews.of(content)
            }
            let original = extract(rows)
            let reversed = extract(Array(rows.reversed()))
            #expect(original.map(\.id) == Array(reversed.map(\.id).reversed()))
            #expect(reversed.compactMap { $0.containerValues.tag(for: Int.self) } == [2, 8])
            let host = Hosted(VStack { SubviewsCollection(subviews: reversed) })
            #expect(host.texts == ["Remote", "Local"])
            var supplementary: Text? = Text("Recent")
            #expect(_Subviews.of(supplementary).count == 1)
            #expect(ViewInspection.text(in: supplementary) == "Recent")
            supplementary = nil
            #expect(_Subviews.of(supplementary).isEmpty)
            #expect(ViewInspection.flatten(supplementary).isEmpty)
        }

        @Test func emptyPagedContentHasAStableDefaultSizeAndUnknownVisibilityUsesAutomatic() throws {
            let decoded = try JSONDecoder().decode(NavigationSplitViewVisibility.self, from: Data(#""unrecognized""#.utf8))
            #expect(decoded == .automatic)
            let empty = Hosted(AnyView(TabView { EmptyView() }.tabViewStyle(.page)))
            let root = try #require((empty.view as? _UIHostingView<AnyView>)?.host.root)
            #expect(root.sizeThatFits(.unspecified) == CGSize(width: 320, height: 0))
            empty.controller.rootView = AnyView(TabView {
                Text("Local").frame(height: 30)
                Text("Remote").frame(height: 75)
            }.tabViewStyle(.page))
            empty.layout()
            #expect(root.sizeThatFits(.unspecified) == CGSize(width: 320, height: 75))
        }

        @Test func imageOnlySearchTokensCanBeSuggestedEditedAndRemoved() {
            let current = State(initialValue: Array(rows.prefix(1)))
            let suggested = State(initialValue: Array(rows.suffix(1)))
            let access = Text._tokenAccess(current.projectedValue) { _ in Image(systemName: "book") }
            let suggestions = Text._suggestedTokenAccess(suggested.projectedValue, tokens: current.projectedValue) {
                _ in Image(systemName: "bookmark")
            }
            #expect(access.0() == [""] && suggestions.0() == [""])
            suggestions.1(0)
            #expect(current.wrappedValue.map(\.id) == [8, 2])
            var last: Binding<CategoryRow>?
            let edit = Text._editableTokenAccess(current.projectedValue) { binding in
                last = binding
                return Image(systemName: "star")
            }
            #expect(edit.0() == ["", ""])
            last?.wrappedValue = CategoryRow(id: 2, title: "Online")
            access.1(0)
            #expect(current.wrappedValue.map(\.title) == ["Online"])
            edit.1(0)
            #expect(current.wrappedValue.isEmpty && suggested.wrappedValue.count == 1)
        }
    }
}
