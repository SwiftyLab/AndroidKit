import Combine
import Foundation
import Observation
import Testing
@testable import SwiftUI
@testable import UIKit

private enum BookLevel: Int { case introductory = 1, advanced = 4 }
private enum BookMode: String { case audio, print }
private final class BookSection: Observable {
    let title: String
    init(title: String) { self.title = title }
}

private struct OptionalSectionLabel: View {
    @Environment(BookSection.self) var section: BookSection?
    var body: some View { Text(section?.title ?? "Overview") }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct StoredPreferenceJourneyTests {
    private func verify<Value: Equatable>(_ app: AppStorage<Value>, _ appOptional: AppStorage<Value?>,
                                          _ scene: SceneStorage<Value>, _ sceneOptional: SceneStorage<Value?>,
                                          initial: Value, changed: Value) {
        defer {
            appOptional.wrappedValue = nil
            sceneOptional.wrappedValue = nil
        }
        #expect(app.wrappedValue == initial && scene.wrappedValue == initial)
        #expect(appOptional.wrappedValue == nil && sceneOptional.wrappedValue == nil)
        app.projectedValue.wrappedValue = changed
        #expect(appOptional.wrappedValue == changed && sceneOptional.wrappedValue == nil)
        scene.projectedValue.wrappedValue = changed
        #expect(sceneOptional.wrappedValue == changed)
        appOptional.projectedValue.wrappedValue = initial
        sceneOptional.projectedValue.wrappedValue = initial
        #expect(app.wrappedValue == initial && scene.wrappedValue == initial)
        appOptional.wrappedValue = nil
        sceneOptional.wrappedValue = nil
        #expect(appOptional.wrappedValue == nil && sceneOptional.wrappedValue == nil)
        #expect(app.wrappedValue == initial && scene.wrappedValue == initial)
    }

    @Test func storageTypesRoundTripThroughOptionalAndRequiredBindings() throws {
        let prefix = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: prefix))
        defer { defaults.removePersistentDomain(forName: prefix) }
        verify(AppStorage(wrappedValue: false, "bool", store: defaults), AppStorage<Bool?>("bool", store: defaults),
               SceneStorage(wrappedValue: false, prefix + "bool"), SceneStorage<Bool?>(prefix + "bool"),
               initial: false, changed: true)
        verify(AppStorage(wrappedValue: 1, "index", store: defaults), AppStorage<Int?>("index", store: defaults),
               SceneStorage(wrappedValue: 1, prefix + "index"), SceneStorage<Int?>(prefix + "index"),
               initial: 1, changed: 3)
        verify(AppStorage(wrappedValue: 1.5, "rating", store: defaults), AppStorage<Double?>("rating", store: defaults),
               SceneStorage(wrappedValue: 1.5, prefix + "rating"), SceneStorage<Double?>(prefix + "rating"),
               initial: 1.5, changed: 4.75)
        verify(AppStorage(wrappedValue: "Before", "title", store: defaults), AppStorage<String?>("title", store: defaults),
               SceneStorage(wrappedValue: "Before", prefix + "title"), SceneStorage<String?>(prefix + "title"),
               initial: "Before", changed: "After")
        verify(AppStorage(wrappedValue: URL(fileURLWithPath: "/one"), "link", store: defaults), AppStorage<URL?>("link", store: defaults),
               SceneStorage(wrappedValue: URL(fileURLWithPath: "/one"), prefix + "link"), SceneStorage<URL?>(prefix + "link"),
               initial: URL(fileURLWithPath: "/one"), changed: URL(fileURLWithPath: "/two"))
        verify(AppStorage(wrappedValue: Date(timeIntervalSince1970: 100), "time", store: defaults), AppStorage<Date?>("time", store: defaults),
               SceneStorage(wrappedValue: Date(timeIntervalSince1970: 100), prefix + "time"), SceneStorage<Date?>(prefix + "time"),
               initial: Date(timeIntervalSince1970: 100), changed: Date(timeIntervalSince1970: 200))
        verify(AppStorage(wrappedValue: Data(), "payload", store: defaults), AppStorage<Data?>("payload", store: defaults),
               SceneStorage(wrappedValue: Data(), prefix + "payload"), SceneStorage<Data?>(prefix + "payload"),
               initial: Data(), changed: Data([12, 20, 28]))
        verify(AppStorage(wrappedValue: BookLevel.introductory, "level", store: defaults), AppStorage<BookLevel?>("level", store: defaults),
               SceneStorage(wrappedValue: BookLevel.introductory, prefix + "level"), SceneStorage<BookLevel?>(prefix + "level"),
               initial: .introductory, changed: .advanced)
        verify(AppStorage(wrappedValue: BookMode.audio, "mode", store: defaults), AppStorage<BookMode?>("mode", store: defaults),
               SceneStorage(wrappedValue: BookMode.audio, prefix + "mode"), SceneStorage<BookMode?>(prefix + "mode"),
               initial: .audio, changed: .print)
        let style = AppStorage<ToolbarLabelStyle>("toolbar", store: defaults)
        #expect(style.wrappedValue == .automatic)
        style.wrappedValue = .automatic
        #expect(defaults.object(forKey: "toolbar") as? Int == 0)
        #expect(AppStorage<ToolbarLabelStyle>("toolbar", store: defaults).wrappedValue == .automatic)
    }

    @Test func projectedBindingsIgnoreIncompatibleEditsAndOptionalEnvironmentFallsBack() async {
        let state = State(initialValue: "Index")
        let optional = Binding<String?>(state.projectedValue)
        let erased = Binding<AnyHashable>(state.projectedValue)
        let hosted = Hosted(VStack {
            OptionalSectionLabel()
            OptionalSectionLabel().environment(BookSection(title: "Contents"))
            Button("Rename") { erased.wrappedValue = "Chapters" }
        })
        await hosted.settle()
        #expect(hosted.texts.contains("Overview"))
        #expect(hosted.texts.contains("Contents"))
        await hosted.tap(text: "Rename")
        #expect(optional.wrappedValue == "Chapters")
        optional.wrappedValue = nil
        erased.wrappedValue = 12
        #expect(state.wrappedValue == "Chapters")
        optional.wrappedValue = "Index"
        #expect(erased.wrappedValue == AnyHashable("Index"))
    }

    @Test func rendererObserversSeeEachMutationBeforeTheNextSnapshot() throws {
        let renderer = ImageRenderer(content: Color.red.frame(width: 20, height: 12))
        var changes = 0
        let subscription = renderer.objectWillChange.sink { changes += 1 }
        defer { subscription.cancel() }
        let before = try #require(renderer.cgImage)
        #expect(before.width == 20 && before.height == 12)
        renderer.content = Color.blue.frame(width: 32, height: 18)
        #expect(changes == 1)
        renderer.colorMode = .linear
        #expect(changes == 2)
        renderer.isOpaque = true
        #expect(changes == 3)
        let after = try #require(renderer.cgImage)
        #expect(after.width == 32 && after.height == 18)
        #expect(before.width == 20)
    }
}
}
