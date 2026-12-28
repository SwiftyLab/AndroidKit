import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class ClearedBar: UISearchBar {
    override var text: String? {
        get { nil }
        set { super.text = newValue }
    }
}

private final class ClearedController: UISearchController {
    let cleared = ClearedBar()
    override var searchBar: UISearchBar { cleared }
}

private final class ClearedField: UITextField {
    override var text: String? {
        get { nil }
        set { super.text = newValue }
    }
}

private final class ClearedEditor: UITextView {
    override var text: String! {
        get { nil }
        set { super.text = newValue }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct InteractionRecoveryMountedEdgeTests {
        @Test func clearingTheSearchFieldDismissesInlineSearchAndPreservesImageOnlyScopes() throws {
            var query = "Tea"
            var active = false
            var scope = 2
            let search = Text("Ledger").searchable(
                text: Binding(get: { query }, set: { query = $0 }),
                isPresented: Binding(get: { active }, set: { active = $0 }))
            let content = search.searchScopes(Binding(get: { scope }, set: { scope = $0 })) {
                Text("All").tag(1)
                Color.blue.tag(2)
            }
            let root = ViewNode().reconcile(nil, with: content)
            defer { root.unmount() }
            let node = try #require(root.children.first as? SearchableNode)
            let scopes = try #require(node.contextForSuggestions.scopes)
            #expect(scopes.titles == ["All", ""])
            #expect(scopes.selected == 1)
            scopes.select(0)
            #expect(scope == 1)
            let editor = ClearedController(searchResultsController: nil)
            let coordinator = _SearchCoordinator()
            coordinator.node = node
            coordinator.searchBarTextDidBeginEditing(editor.searchBar)
            #expect(active)
            coordinator.updateSearchResults(for: editor)
            #expect(query.isEmpty)
            coordinator.searchBarTextDidEndEditing(editor.searchBar)
            #expect(!active)
            let originalHeight = node.measure(.unspecified).height
            node.child?.unmount()
            node.child = nil
            let barHeight = node.measure(.unspecified).height
            #expect(barHeight > 0 && barHeight < originalHeight)
        }

        @Test func editingDelegatesNormalizeMissingTextToAnEmptySelection() {
            var value = "Draft"
            var selection: TextSelection?
            let text = Binding(get: { value }, set: { value = $0 })
            let cursor = Binding(get: { selection }, set: { selection = $0 })
            let editor = _TextViewRepresentable(text: text)
            #expect(editor.selection == nil)
            let delegate = editor.makeCoordinator()
            delegate.text = text
            delegate.selection = cursor
            let view = ClearedEditor()
            view.selectedRange = NSRange(location: 0, length: 0)
            delegate.textViewDidChange(view)
            delegate.textViewDidChangeSelection(view)
            #expect(value.isEmpty)
            #expect(selection == TextSelection(insertionPoint: "".startIndex))
            selection = nil
            let field = ClearedField()
            field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
            let single = _TextFieldRepresentable(text: text, placeholder: "Title", isSecure: false,
                                                  environment: EnvironmentValues(), focus: nil,
                                                  onEditingChanged: { _ in }, onCommit: {}, selection: cursor)
            single.makeCoordinator().textFieldDidChangeSelection(field)
            #expect(selection == TextSelection(insertionPoint: "".startIndex))
        }

        @Test func aConverterKeptBeyondThePanFallsBackToNoTranslation() {
            let surface = UIView()
            let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter
            do {
                let pan = UIPanGestureRecognizer()
                surface.addGestureRecognizer(pan)
                pan.setTranslation(CGPoint(x: 7, y: -2), in: surface)
                converter = UIGestureRecognizerRepresentableCoordinateSpaceConverter(recognizer: pan)
                #expect(converter.localTranslation == CGPoint(x: 7, y: -2))
                surface.removeGestureRecognizer(pan)
            }
            #expect(converter.recognizer == nil)
            #expect(converter.localLocation == .zero)
            #expect(converter.location(in: .global) == .zero)
            #expect(converter.localTranslation == nil && converter.localVelocity == nil)
        }

        @Test func aGeometryReaderRerenderBeforePlacementUsesAnEmptyProxy() {
            let node = GeometryReaderNode()
            var sizes: [CGSize] = []
            func record(_ proxy: GeometryProxy) -> Text {
                sizes.append(proxy.size)
                return Text("Chart")
            }
            node.update(GeometryReader { proxy in record(proxy) })
            node.rerender()
            #expect(sizes == [.zero, .zero])
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 90))
            node.placeContent(in: container.bounds, proposal: .unspecified, container: container)
            node.rerender()
            #expect(sizes.suffix(2).allSatisfy { $0 == container.bounds.size })
            node.unmount()
            #expect(container.subviews.isEmpty)
        }

        @Test func scrollPositionDefaultsToTopAndMarginsUseTheStandardInset() async throws {
            let host = Hosted(ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<8) { row in
                        Text("Row \(row)").frame(height: 50).id(row)
                    }
                }
            }
            .contentMargins(.vertical, nil)
            .scrollPosition(id: .constant(Optional(3))), size: CGSize(width: 180, height: 120))
            await host.settle()
            let scroll = try #require(host.all(UIScrollView.self).first)
            #expect(scroll.contentSize.height == 432)
            #expect(abs(scroll.contentOffset.y - 166) < 0.5)
        }

        @Test func zeroHeightMarkersChangeVisibilityWhenTheScrollOriginPassesThem() async throws {
            var marker: [Bool] = []
            var outside: [Bool] = []
            let host = Hosted(ScrollView {
                VStack(spacing: 0) {
                    Color.blue.frame(height: 30)
                    Color.clear.frame(width: 2, height: 0).onScrollVisibilityChange { marker.append($0) }
                    Color.green.frame(height: 500)
                }
            }.onScrollVisibilityChange { outside.append($0) }, size: CGSize(width: 160, height: 100))
            await host.settle()
            let scroll = try #require(host.all(UIScrollView.self).first)
            #expect(marker.last == true)
            scroll.contentOffset.y = 60
            await host.settle()
            #expect(marker.last == false)
            scroll.contentOffset.y = 0
            await host.settle()
            #expect(marker.suffix(3) == [true, false, true])
            #expect(outside == [true])
        }

        @Test func unboundedSplitColumnReportsTheIdealWidth() async {
            var measured: CGFloat?
            let host = Hosted(Text("Filters")
                .navigationSplitViewColumnWidth(ideal: 224)
                .onPreferenceChange(_NavigationSplitViewColumnWidthKey.self) { measured = $0 })
            await host.settle()
            #expect(host.texts == ["Filters"])
            #expect(measured == 224)
        }

        @Test func unrestrictedCalendarTogglesADayInTheCurrentMonth() async {
            var days = Set<DateComponents>()
            let host = Hosted(MultiDatePicker("Days", selection: Binding(get: { days }, set: { days = $0 }))
                .environment(\.calendar, Calendar(identifier: .gregorian))
                .environment(\.locale, Locale(identifier: "en_US")))
            await host.settle()
            await host.tap(text: "16")
            #expect(days.count == 1 && days.first?.day == 16)
            await host.tap(text: "16")
            #expect(days.isEmpty)
        }
    }
}
