import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct FocusedProductName: View {
    @State private var name = "Tea"
    @State private var selection: TextSelection?
    @FocusState private var editing: Bool

    var body: some View {
        VStack {
            TextField("Name", text: $name, selection: $selection)
                .focused($editing)
            Text(editing ? "Editing" : "Preview")
            Text(verbatim: "Product \(name)")
            Button("Rename") { editing = true }
            Button("Select all") {
                selection = TextSelection(range: name.startIndex..<name.endIndex)
            }
            Button("Done") { editing = false }
        }
    }
}

private final class NoDisplayValue: Formatter, @unchecked Sendable {
    override func string(for obj: Any?) -> String? { nil }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct FieldFocusAndFormatterTests {
        @Test func editingButtonsTransferFocusAndWriteChangesBackToThePreview() async throws {
            let hosted = Hosted(FocusedProductName())
            let field = try #require(hosted.all(UITextField.self).first)
            #expect(hosted.texts.contains("Preview"))
            await hosted.tap(text: "Rename")
            await hosted.settle(until: { field.isFirstResponder })
            #expect(field.isFirstResponder && hosted.texts.contains("Editing"))
            await hosted.tap(text: "Select all")
            await hosted.settle()
            let range = try #require(field.selectedTextRange)
            #expect(field.offset(from: range.start, to: range.end) == 3)
            field.text = "Coffee"
            field.sendActions(for: .editingChanged)
            await hosted.settle()
            #expect(hosted.texts.contains("Product Coffee"))
            await hosted.tap(text: "Done")
            await hosted.settle(until: { !field.isFirstResponder })
            #expect(!field.isFirstResponder && hosted.texts.contains("Preview"))
            #expect(field.text == "Coffee")
        }

        @Test func interpolationKeepsTheDescriptionWhenAFormatterDeclinesAValue() {
            let formatter = NoDisplayValue()
            let number = NSNumber(value: 17)
            let caption: LocalizedStringKey = "Count \(number, formatter: formatter)"
            let host = Hosted(Text(caption))
            #expect(host.texts == ["Count 17"])
            #expect(Text(number, formatter: formatter).plainString(in: EnvironmentValues()).isEmpty)
        }
    }
}
