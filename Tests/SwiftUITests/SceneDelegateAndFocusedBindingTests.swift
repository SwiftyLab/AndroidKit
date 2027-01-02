import Foundation
import Observation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct DeskSearch: Hashable, Codable {
    let query: String
}

private struct DetailScene: Scene {
    var body: some Scene {
        WindowGroup(id: "detail", for: DeskSearch.self) { selection in
            Button("Choose") { selection.wrappedValue = DeskSearch(query: "Lobby") }
        }
    }
}

private struct DeskKey: FocusedValueKey {
    typealias Value = Binding<String>
}

private extension FocusedValues {
    var currentDesk: Binding<String>? {
        get { self[DeskKey.self] }
        set { self[DeskKey.self] = newValue }
    }
}

private struct DeskCommand: View {
    @FocusedBinding(\.currentDesk) var desk
    var body: some View {
        Button($desk.wrappedValue ?? "Unassigned") {
            $desk.wrappedValue = "South"
        }
    }
}

@Observable private final class ArrivalCount {
    var total = 1
}

private struct ArrivalCaption: ViewModifier {
    let count: ArrivalCount
    func body(content: Content) -> some View {
        HStack {
            content
            Text(verbatim: "Waiting \(count.total)")
        }
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct SceneDelegateAndFocusedBindingTests {
        @Test func sceneDelegateRoutesOnlyToMountedHandlersAfterRootReplacement() throws {
            let previousURLs = _OpenURLHandlers.handlers
            let previousActivities = _UserActivityHandlers.handlers
            _OpenURLHandlers.handlers = []
            _UserActivityHandlers.handlers = []
            defer {
                _OpenURLHandlers.handlers = previousURLs
                _UserActivityHandlers.handlers = previousActivities
            }
            var received: [String] = []
            func content(_ name: String) -> some View {
                Text(name)
                    .onOpenURL { received.append("\(name)/\($0.lastPathComponent)") }
                    .onContinueUserActivity("browse") { received.append("\(name)/\($0.activityType)") }
            }
            let host = Hosted(AnyView(content("First")))
            let scene = UIScene()
            let delegate = _SwiftUISceneDelegate()
            let address = try #require(URL(string: "sample://desk/second"))
            let context = UIOpenURLContext(_url: address, options: .init(_sourceApplication: nil))
            delegate.scene(scene, openURLContexts: [context])
            host.controller.rootView = AnyView(content("Next"))
            host.layout()
            delegate.scene(scene, openURLContexts: [context])
            delegate.scene(scene, continue: NSUserActivity(activityType: "browse"))
            delegate.scene(scene, continue: NSUserActivity(activityType: "ignored"))
            #expect(received == ["First/second", "Next/second", "Next/browse"])
            let graph = try #require(host.view as? _UIHostingView<AnyView>)
            graph.host.tearDown()
            delegate.scene(scene, openURLContexts: [context])
            #expect(received.count == 3)
        }

        @Test func windowValuesFlowBetweenOptionalAndRequiredBindings() async throws {
            let value = _PresentedValue<DeskSearch>.shared
            let previous = value.value
            defer { value.value = previous }
            value.value = nil
            let descriptor = try #require(_SceneResolver.windows(of: DetailScene()).first)
            #expect(descriptor.id == "detail")
            let host = Hosted(descriptor.make())
            await host.tap(text: "Choose")
            #expect(value.value?.query == "Lobby")
            let required = _PresentedValue<DeskSearch>.content({ $0 }, defaultValue: { DeskSearch(query: "All") })
            let optional = _PresentedValue<DeskSearch>.content { $0 }
            #expect(required.wrappedValue == optional.wrappedValue)
            optional.wrappedValue = nil
            #expect(required.wrappedValue.query == "All")
            required.wrappedValue = DeskSearch(query: "Garden")
            #expect(optional.wrappedValue?.query == "Garden")
        }

        @Test func aFocusedBindingTracksTheCurrentlyMountedSource() async throws {
            let destination = State(initialValue: "North")
            let publisher = Text("Editor").focusedValue(\.currentDesk, destination.projectedValue)
            let host = Hosted(AnyView(publisher))
            let binding = FocusedBinding(\.currentDesk).projectedValue
            #expect(binding.wrappedValue == "North")
            let commands = Hosted(DeskCommand())
            await commands.tap(text: "North")
            #expect(destination.wrappedValue == "South")
            #expect(binding.wrappedValue == "South")
            let before = _FocusedValuesStore.shared.values
            #expect(before == _FocusedValuesStore.shared.values)
            host.controller.rootView = AnyView(EmptyView())
            await host.settle()
            await commands.settle()
            #expect(binding.wrappedValue == nil)
            #expect(commands.texts == ["Unassigned"])
            binding.wrappedValue = "East"
            #expect(destination.wrappedValue == "South")
        }

        @Test func aStatefulModifierStopsWatchingTheOldModelAndRemountsWithNewData() async throws {
            let first = ArrivalCount()
            let second = ArrivalCount()
            second.total = 4
            let host = Hosted(AnyView(Text("Desk").modifier(ArrivalCaption(count: first))))
            first.total = 2
            await host.settle()
            #expect(host.texts == ["Desk", "Waiting 2"])
            host.controller.rootView = AnyView(Text("Desk").modifier(ArrivalCaption(count: second)))
            first.total = 8
            second.total = 5
            await host.settle()
            #expect(host.texts == ["Desk", "Waiting 5"])
            let graph = try #require((host.view as? _UIHostingView<AnyView>)?.host)
            graph.tearDown()
            #expect(graph.isTornDown)
            #expect(graph.sizeThatFits(.unspecified) == .zero)
            second.total = 6
            graph.remountIfNeeded()
            host.layout()
            #expect(host.texts == ["Desk", "Waiting 6"])
        }
    }
}
