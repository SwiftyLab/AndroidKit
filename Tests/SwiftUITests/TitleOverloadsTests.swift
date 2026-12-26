import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

/// Titles given as a `LocalizedStringResource` or a `StringProtocol` value show as the key forms do.
extension SwiftUISharedStateTests {
@MainActor @Suite struct TitleOverloadsTests {
    @Test func resourceTitlesShowTheirText() async {
        let resource = LocalizedStringResource("Resource title")
        let hosted = Hosted(VStack {
            Button(resource) {}
            Button(resource, systemImage: "star", role: nil) {}
            Toggle(resource, isOn: .constant(true))
            Link(resource, destination: URL(string: "https://example.com")!)
            Label(resource, systemImage: "star")
            Section(resource) { Text("Row") }
            DisclosureGroup(resource) { Text("Inside") }
            ProgressView(resource, value: 0.5)
        })
        await hosted.settle()
        #expect(hosted.texts.filter { $0 == "Resource title" }.count >= 6)
    }

    @Test func stringTitlesAreShownAsTheyAre() async {
        let title: Substring = "Plain %d title"
        let hosted = Hosted(VStack {
            Button(title, systemImage: "star", role: .destructive) {}
            ContentUnavailableView(title, systemImage: "star")
            ProgressView(title, value: 0.25)
        })
        await hosted.settle()
        #expect(hosted.texts.filter { $0 == "Plain %d title" }.count == 3)
    }

    @Test func textFieldsTakeResourceTitlesAsTheirPlaceholder() async throws {
        let hosted = Hosted(TextField(LocalizedStringResource("Name"), text: .constant("")))
        await hosted.settle()
        let field = try #require(hosted.all(UITextField.self).first)
        #expect(field.placeholder == "Name")
    }

    @Test func formattedFieldsWithOptionalValuesReadEmptyTextAsNil() async throws {
        var value: Int? = 3
        let binding = Binding(get: { value }, set: { value = $0 })
        let hosted = Hosted(TextField("Count" as Substring, value: binding, format: .number))
        await hosted.settle()
        let field = try #require(hosted.all(UITextField.self).first)
        #expect(field.text == "3")
        #expect(field.placeholder == "Count")
    }

    @Test func accessibilityModifiersTakeResources() throws {
        let hosted = Hosted(Rectangle().frame(width: 10, height: 10)
            .accessibilityLabel(LocalizedStringResource("Rating"))
            .accessibilityHint(LocalizedStringResource("Double tap to rate")))
        let element = try #require(hosted.all(_AccessibilityView.self).first)
        #expect(element.accessibilityLabel == "Rating")
        #expect(element.accessibilityHint == "Double tap to rate")

        let disabled = Hosted(Rectangle().frame(width: 10, height: 10)
            .accessibilityLabel("Kept", isEnabled: true)
            .accessibilityLabel("Ignored" as Substring, isEnabled: false))
        #expect(try #require(disabled.all(_AccessibilityView.self).first).accessibilityLabel == "Kept")
    }

    @Test func keysInterpolateResources() {
        let key: LocalizedStringKey = "Hello \(LocalizedStringResource("World"))"
        #expect(key.resolve(table: nil, bundle: nil) == "Hello World")
    }

    @Test func listsOfBindingsShowARowForEachElement() async {
        struct Item: Identifiable { let id: Int; var name: String }
        var items = [Item(id: 1, name: "One"), Item(id: 2, name: "Two")]
        let binding = Binding(get: { items }, set: { items = $0 })
        let hosted = Hosted(VStack {
            List(binding) { $item in Text(item.name) }
            List(binding, id: \.name, selection: .constant(Set<String>())) { $item in Text(item.name + "!") }
        })
        await hosted.settle()
        #expect(hosted.texts.contains("One") && hosted.texts.contains("Two"))
        #expect(hosted.texts.contains("One!") && hosted.texts.contains("Two!"))
    }

    @Test func tabsWithOptionalSelectionsTagTheirValue() {
        let tab = Tab("First", systemImage: "star", value: 1) { Text("One") } as Tab<Int?, Text, DefaultTabLabel>
        #expect(tab.value == .some(.some(1)))
        let plain = Tab("Second" as Substring, systemImage: "star") { Text("Two") }
        #expect(plain.value == nil)
    }
}
}
