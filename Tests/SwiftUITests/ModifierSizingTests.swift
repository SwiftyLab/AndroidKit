import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct ModifierSizingTests {
    private func root<V: View>(_ host: Hosted<V>) throws -> ViewNode {
        let view = try #require(host.view as? _UIHostingView<V>)
        return try #require(view.host.root)
    }

    private func check<V: View, M>(_ view: V, _ type: ModifierNode<M>.Type) throws {
        let host = Hosted(view)
        let node = try #require(try root(host) as? ModifierNode<M>)
        let child = try #require(node.child)
        #expect(node.isTransparent)
        #expect(node.sizeThatFits(.unspecified) == child.sizeThatFits(.unspecified))
        #expect(host.texts.contains("Browse"))
    }

    @Test func navigationAndPresentationKeepTheSizingOfTheOriginalLabel() throws {
        let label = Text("Browse")
        try check(label.navigationDestination(for: Int.self) { Text(String($0)) }, NavigationDestinationNode.self)
        try check(label.navigationDestination(isPresented: .constant(false)) { Text("Details") }, NavigationPresentedNode.self)
        try check(label.toolbar { ToolbarItem { Text("Save") } }, ToolbarNode.self)
        try check(label.sheet(isPresented: .constant(false)) { Text("Details") }, PresentationNode.self)
        try check(label.dismissalConfirmationDialog(LocalizedStringKey("Save?"), shouldPresent: false) {
            Button("Discard") {}
        }, DismissalConfirmationNode.self)
        try check(label.onPreferenceChange(_NavigationSplitViewColumnWidthKey.self) { _ in }, PreferenceChangeNode.self)
        var width = _NavigationSplitViewColumnWidthKey.defaultValue
        _NavigationSplitViewColumnWidthKey.reduce(value: &width) { 180 }
        _NavigationSplitViewColumnWidthKey.reduce(value: &width) { 200 }
        #expect(width == 180)
    }

    @Test func searchAndSceneHandlersDoNotIntroduceAnotherLayoutContainer() throws {
        let label = Text("Browse")
        try check(label.onOpenURL { _ in }, OpenURLNode.self)
        try check(label.onContinueUserActivity("browse") { _ in }, ContinueUserActivityNode.self)
        try check(label.userActivity("browse", isActive: false) { _ in }, UserActivityNode.self)
        try check(label.statusBarHidden(false), SystemBarsNode.self)
        try check(label.searchSuggestions { Text("North") }, SearchSuggestionsNode.self)
        try check(label.searchScopes(Binding.constant(1)) { Text("North").tag(1) }, SearchScopesNode.self)
        try check(label.searchFocused(FocusState<Bool>().projectedValue), SearchFocusNode.self)
        let any = try #require(AnyView(_fromValue: label))
        #expect(_AccessibilityText.of(any, in: EnvironmentValues()) == "Browse")
        #expect(AnyView(_fromValue: "Browse") == nil)
        #expect(AccessibilityActionCategory(name: "Edit") == AccessibilityActionCategory(Text("Edit")))
        #expect(AccessibilityActionKind(kind: .named("Browse")) == AccessibilityActionKind(named: label))
    }

    @Test func aSpacerHonorsItsMinimumAndContainerBaselinesFollowTheirChildren() throws {
        var proposal = ProposedViewSize.unspecified
        proposal[.horizontal] = 80
        proposal[.vertical] = 4
        let spacer = try root(Hosted(Spacer(minLength: 12)))
        let space = spacer.sizeThatFits(proposal)
        #expect(space == CGSize(width: 80, height: 12))
        #expect(spacer.sizeThatFits(.infinity) == CGSize(width: 12, height: 12))
        #expect(spacer.lastBaseline(size: space) == nil)
        let dimensions = ViewDimensions(size: space)
        #expect(dimensions[VerticalAlignment.lastTextBaseline] == space.height)
        #expect(dimensions[HorizontalAlignment.center] == 40)
        let host = Hosted(Group { ForEach(0..<1) { _ in Text("Line") } })
        let group = try root(host)
        let size = group.sizeThatFits(.unspecified)
        let first = try #require(group.firstBaseline(size: size))
        #expect(group.lastBaseline(size: size) == first)
        #expect(first > 0 && first <= size.height)
    }

    @Test func layoutValuesRemainScopedToTheMenuGridRowAndSizeCandidate() throws {
        let id = ObjectIdentifier(_GridCellColumnsKey.self)
        let row = try root(Hosted(GridRow { Text("Wide").gridCellColumns(2) }))
        let menu = try root(Hosted(Menu { Button("Open") {} } label: { Text("Browse").gridCellColumns(3) }))
        let fits = try root(Hosted(ViewThatFits { Text("Short").gridCellColumns(4) }))
        for node in [row, menu, fits] {
            #expect(node.layoutValue(id) == nil)
        }
        let list = try root(Hosted(List { Text("Item") }))
        let geometry = try root(Hosted(GeometryReader { _ in Text("Item") }))
        let scroll = try root(Hosted(ScrollView { Text("Item") }))
        for container in [list, geometry, scroll] {
            #expect(container.firstBaseline(size: CGSize(width: 100, height: 200)) == nil)
        }
        #expect(list.layoutPriority == 0)
        #expect(list.spacerMinLength == nil)
    }
}
}
