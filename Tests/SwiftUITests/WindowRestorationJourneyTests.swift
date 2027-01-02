import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct BookWindowID: Hashable, Codable {
    let value: Int
}

private final class BookDelegate: NSObject, UIHostingSceneDelegate {
    static var rootScene: some Scene { WindowGroup(id: "reader") { Text("Shelf") } }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct WindowRestorationJourneyTests {
    @Test func windowGroupsRestoreTheSelectedBookFromAnOptionalOrDefaultValue() async throws {
        let text = Text("Text")
        let key = LocalizedStringKey("Key")
        let resource = LocalizedStringResource("Resource")
        let title = String("Title")
        let optional: (Binding<BookWindowID?>) -> Text = { Text("Page \($0.wrappedValue?.value ?? 0)") }
        let required: (Binding<BookWindowID>) -> Button<Text> = { binding in
            Button("Page \(binding.wrappedValue.value)") {
                binding.wrappedValue = BookWindowID(value: binding.wrappedValue.value + 1)
            }
        }
        let initial = { BookWindowID(value: 10) }
        let readers: [any Scene] = [
            WindowGroup(id: "reader", for: BookWindowID.self, content: optional),
            WindowGroup(text, id: "reader", for: BookWindowID.self, content: optional),
            WindowGroup(key, id: "reader", for: BookWindowID.self, content: optional),
            WindowGroup(resource, id: "reader", for: BookWindowID.self, content: optional),
            WindowGroup(title, id: "reader", for: BookWindowID.self, content: optional),
            WindowGroup(for: BookWindowID.self, content: optional),
            WindowGroup(text, for: BookWindowID.self, content: optional),
            WindowGroup(key, for: BookWindowID.self, content: optional),
            WindowGroup(resource, for: BookWindowID.self, content: optional),
            WindowGroup(title, for: BookWindowID.self, content: optional)
        ]
        let writers: [any Scene] = [
            WindowGroup(id: "reader", for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(text, id: "reader", for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(key, id: "reader", for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(resource, id: "reader", for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(title, id: "reader", for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(text, for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(key, for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(resource, for: BookWindowID.self, content: required, defaultValue: initial),
            WindowGroup(title, for: BookWindowID.self, content: required, defaultValue: initial)
        ]
        let saved = _PresentedValue<BookWindowID>.shared
        let prior = saved.value
        defer { saved.value = prior }
        saved.value = nil
        let labels: [String?] = [nil, "Text", "Key", "Resource", "Title"]
        for (index, pair) in zip(readers, writers).enumerated() {
            let reader = try #require(_SceneResolver.windows(of: pair.0).first)
            let editor = try #require(_SceneResolver.windows(of: pair.1).first)
            #expect(reader.title == labels[index % labels.count] && editor.title == reader.title)
            #expect(reader.id == (index < 5 ? "reader" : nil) && editor.id == reader.id)
            if index == 0 { #expect(Hosted(reader.make()).texts == ["Page 0"]) }
            let hosted = Hosted(editor.make())
            await hosted.settle()
            await hosted.tap(text: "Page \(index + 10)")
            #expect(Hosted(reader.make()).texts == ["Page \(index + 11)"])
        }
        #expect(saved.value == BookWindowID(value: 20))
    }

    @Test func sceneActivationRequestsAndNamedMenuPreserveTheWindowRole() async throws {
        let requests = [
            UISceneSessionActivationRequest(hostingDelegateClass: BookDelegate.self),
            UISceneSessionActivationRequest(hostingDelegateClass: BookDelegate.self, id: "reader"),
            UISceneSessionActivationRequest(hostingDelegateClass: BookDelegate.self, value: BookWindowID(value: 1)),
            UISceneSessionActivationRequest(hostingDelegateClass: BookDelegate.self, id: "reader", value: BookWindowID(value: 2))
        ]
        for request in requests {
            let resolved = try #require(request)
            #expect(resolved.role == .windowApplication)
            #expect(resolved.session == nil)
        }
        let name = String("Books")
        let menu = CommandMenu(name) { Text("Open") }
        #expect(menu.name.plainString(in: EnvironmentValues()) == name)
        let scenes: [any Scene] = [
            WindowGroup(name, content: { Text("Immediate") }),
            WindowGroup(name, id: "a", content: { Text("Named") }),
            WindowGroup(name, makeContent: { Text("Deferred") }),
            WindowGroup(name, id: "b", makeContent: { Text("Named deferred") }),
            BookDelegate.rootScene
        ]
        let windows = scenes.flatMap { _SceneResolver.windows(of: $0) }
        #expect(windows.map(\.id) == [nil, "a", nil, "b", "reader"])
        #expect(windows.prefix(4).allSatisfy { $0.title == name })
        let titles = windows.flatMap { Hosted($0.make()).texts }
        #expect(titles == ["Immediate", "Named", "Deferred", "Named deferred", "Shelf"])
    }
}
}
