import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI
@testable import UIKit

private struct LinkRoutingProbe: View {
    @Environment(\.openURL) private var openURL
    let link: URL
    let record: (OpenURLAction.Result) -> Void
    var body: some View {
        let handler = openURL.handler
        Button("Open") { record(handler(link)) }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct ScopedCommandsActionFlowTests {
        @Test func aMissingResultsViewWithoutDescriptionStillOffersItsRetryAction() async {
            var retries = 0
            let host = Hosted(ContentUnavailableView(label: { Text("No products") }, actions: {
                Button("Refresh") { retries += 1 }
            }))
            #expect(host.texts == ["No products", "Refresh"])
            await host.tap(text: "Refresh")
            #expect(retries == 1)
        }

        @Test func linkPreferencesRemainLocalToTheirButton() async throws {
            let link = try #require(URL(string: "https://example.org/inventory"))
            var requests: [OpenURLAction.Result] = []
            func probe() -> LinkRoutingProbe {
                LinkRoutingProbe(link: link) { requests.append($0) }
            }
            let host = Hosted(VStack {
                probe()
                probe().onOpenURL(prefersInApp: true)
                probe().onOpenURL(prefersInApp: false)
            })
            for button in host.all(_ButtonControl.self) { button.sendActions(for: .touchUpInside) }
            try #require(requests.count == 3)
            #expect(requests.allSatisfy { !$0.handled })
            #expect(requests.map(\.prefersInApp) == [false, true, false])
            #expect(requests[0].url == nil && requests[1].url == link && requests[2].url == link)
        }

        @Test func aSceneForwardsOnlyChangesAfterTheInitialWindowAppears() async throws {
            var changes: [Int] = []
            func window(_ number: Int) throws -> AnyView {
                let scene = WindowGroup { Text("Queue \(number)") }
                    .onChange(of: number, perform: { changes.append($0) })
                let descriptor = try #require(_SceneResolver.windows(of: scene).first)
                return descriptor.make()
            }
            let host = Hosted(try window(1))
            await host.settle()
            #expect(changes.isEmpty)
            for number in [2, 2, 3] {
                host.controller.rootView = try window(number)
                await host.settle()
            }
            #expect(changes == [2, 3])
            #expect(host.texts == ["Queue 3"])
        }

        @Test func cancellingAMultiItemExportWithoutAHandlerDoesNotCompleteTheTransfer() throws {
            let visible = State(initialValue: false)
            var completed = false
            func check<V: View>(_ host: Hosted<V>) throws {
                let view = try #require(host.view as? _UIHostingView<V>)
                let node = try #require(view.host.root as? FilePickerNode)
                let coordinator = _FilePickerCoordinator(node: node)
                let picker = UIDocumentPickerViewController(forExporting: [])
                visible.wrappedValue = true
                coordinator.documentPickerWasCancelled(picker)
                #expect(!visible.wrappedValue)
                #expect(!completed)
            }
            let exporter = Text("Export").fileExporter(isPresented: visible.projectedValue, items: ["Red", "Blue"],
                                                       contentTypes: [.plainText], onCompletion: { _ in completed = true })
            try check(Hosted(exporter))
        }

        @Test func iconOnlyPickerCanChangeTheSelectedSegment() throws {
            let selection = State(initialValue: 1)
            let host = Hosted(Picker("Order", selection: selection.projectedValue) {
                Image(systemName: "arrow.up").tag(1)
                Image(systemName: "arrow.down").tag(2)
            }.pickerStyle(.segmented))
            let control = try #require(host.all(UISegmentedControl.self).first)
            #expect(control.numberOfSegments == 2 && control.selectedSegmentIndex == 0)
            control.selectedSegmentIndex = 1
            control.sendActions(for: .valueChanged)
            #expect(selection.wrappedValue == 2)
        }

        @Test func aSegmentedControlDoesNotReportTouchesUntilItsFirstUpdate() {
            var selected: [Int] = []
            let picker = _SegmentedControl(titles: ["Open", "Closed"], images: [nil, nil], selectedIndex: 1,
                                           onSelect: { selected.append($0) })
            let context = _SegmentedControl.Context(coordinator: picker.makeCoordinator(),
                                                    transaction: Transaction(), environment: EnvironmentValues())
            let native = picker.makeUIView(context: context)
            native.insertSegment(withTitle: "Loading", at: 0, animated: false)
            native.selectedSegmentIndex = 0
            native.sendActions(for: .valueChanged)
            #expect(selected.isEmpty)
            picker.updateUIView(native, context: context)
            #expect(native.selectedSegmentIndex == 1 && native.numberOfSegments == 2)
            native.selectedSegmentIndex = 0
            native.sendActions(for: .valueChanged)
            #expect(selected == [0])
        }

        @Test func searchFocusWritesTheBooleanBindingAndRespectsTheSelectedField() throws {
            func modifier<V: View>(_ host: Hosted<V>) throws -> _SearchFocusModifier {
                let view = try #require(host.view as? _UIHostingView<V>)
                let node = try #require(view.host.root as? SearchFocusNode)
                return node.modifier
            }
            let field = FocusState<Bool>()
            let host = Hosted(Text("Search").searchable(text: .constant("")).searchFocused(field.projectedValue))
            let focus = try modifier(host)
            #expect(!focus.isFocused())
            focus.setFocused(true)
            #expect(field.wrappedValue && focus.isFocused())
            focus.setFocused(false)
            #expect(!field.wrappedValue)
            let selected = FocusState<String?>()
            selected.wrappedValue = "name"
            let category = try modifier(Hosted(Text("Category").searchFocused(selected.projectedValue, equals: "category")))
            #expect(!category.isFocused())
            category.setFocused(false)
            #expect(selected.wrappedValue == "name")
            selected.wrappedValue = "category"
            #expect(category.isFocused())
        }

        @Test func changingTheColorWellUpdatesTheBindingAndReusesTheControl() async throws {
            let stored = State(initialValue: Color.primary)
            func palette(_ title: String) -> some View { ColorPicker(title, selection: stored.projectedValue) }
            let host = Hosted(palette("Ink"))
            let control = try #require(host.all(UIColorWell.self).first)
            let dynamic = UIColor(Color.primary)
            for mode in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: mode)
                let resolved = dynamic.resolvedColor(with: traits)
                #expect(resolved.isEqual(UIColor.label.resolvedColor(with: traits)))
            }
            control.selectedColor = .red
            control.sendActions(for: .valueChanged)
            #expect(stored.wrappedValue.uiColor.isEqual(UIColor.red))
            stored.wrappedValue = Color(uiColor: .blue)
            host.controller.rootView = palette("Accent")
            await host.settle()
            #expect(host.all(UIColorWell.self).first === control)
            #expect(control.selectedColor?.isEqual(UIColor.blue) == true)
        }
    }
}
