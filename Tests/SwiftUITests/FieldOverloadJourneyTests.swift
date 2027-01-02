import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct FieldOverloadJourneyTests {
    private let title = "Count"
    private let key: LocalizedStringKey = "Count"
    private let resource = LocalizedStringResource("Count")

    @Test func fieldsForwardEditsAndSubmitOnlyWithinTheNearestScope() async throws {
        var value = ""
        let binding = Binding(get: { value }, set: { value = $0 })
        let prompt = Text("Count")
        let plain: [TextField<Text>] = [
            .init(key, text: binding),
            .init(resource, text: binding),
            .init(title, text: binding),
            .init(key, text: binding, prompt: prompt),
            .init(resource, text: binding, prompt: prompt),
            .init(title, text: binding, prompt: prompt),
            .init(key, text: binding, axis: .vertical),
            .init(resource, text: binding, axis: .vertical),
            .init(title, text: binding, axis: .vertical),
            .init(key, text: binding, prompt: prompt, axis: .horizontal),
            .init(resource, text: binding, prompt: prompt, axis: .horizontal),
            .init(title, text: binding, prompt: prompt, axis: .horizontal),
        ]
        let secure: [SecureField<Text>] = [
            .init(text: binding, prompt: prompt) { Text("Code") },
            .init(key, text: binding),
            .init(resource, text: binding),
            .init(title, text: binding),
            .init(key, text: binding, prompt: prompt),
            .init(resource, text: binding, prompt: prompt),
            .init(title, text: binding, prompt: prompt),
        ]
        for (views, hidden) in [(plain.map { AnyView($0) }, false), (secure.map { AnyView($0) }, true)] {
            for view in views {
                value = "11"
                var submissions: [String] = []
                let hosted = Hosted(view.onSubmit { submissions.append(value) }
                    .submitScope().onSubmit { submissions.append("Outside") })
                await hosted.settle()
                let field = try #require(hosted.all(UITextField.self).first)
                #expect(field.placeholder == title && field.text == value)
                #expect(field.isSecureTextEntry == hidden)
                field.text = "12"
                field.sendActions(for: .editingChanged)
                #expect(value == "12")
                #expect(field.delegate?.textFieldShouldReturn(field) == true)
                #expect(submissions == ["12"])
            }
        }
    }

    @Test func nativeSelectionMovesBetweenStringAndUTF16Offsets() async throws {
        let text = "A🟦B"
        var range: TextSelection?
        let selection = Binding(get: { range }, set: { range = $0 })
        let content = Binding.constant(text)
        let fields: [TextField<Text>] = [
            .init(text: content, selection: selection, prompt: Text("Count")) { Text("Code") },
            .init(key, text: content, selection: selection),
            .init(resource, text: content, selection: selection),
            .init(title, text: content, selection: selection),
        ]
        for view in fields {
            range = TextSelection(range: text.index(after: text.startIndex)..<text.index(before: text.endIndex))
            let hosted = Hosted(view)
            await hosted.settle()
            let field = try #require(hosted.all(UITextField.self).first)
            let native = try #require(field.selectedTextRange)
            #expect(field.offset(from: native.start, to: native.end) == 2)
            field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
            field.delegate?.textFieldDidChangeSelection(field)
            #expect(range == TextSelection(insertionPoint: text.endIndex))
        }
    }

    @Test func numericFormattersKeepTheLastValidNumber() async throws {
        var count = 5
        let number = Binding(get: { count }, set: { count = $0 })
        let style = IntegerFormatStyle<Int>(locale: Locale(identifier: "en_US"))
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        let fields: [TextField<Text>] = [
            .init(value: number, formatter: formatter, prompt: Text("Count")) { Text("Quantity") },
            .init(value: number, format: style, prompt: Text("Count")) { Text("Quantity") },
            .init(key, value: number, formatter: formatter),
            .init(resource, value: number, formatter: formatter),
            .init(title, value: number, formatter: formatter),
            .init(key, value: number, format: style),
            .init(resource, value: number, format: style),
            .init(title, value: number, format: style),
        ]
        for view in fields {
            count = 5
            let hosted = Hosted(view)
            await hosted.settle()
            let field = try #require(hosted.all(UITextField.self).first)
            #expect(field.placeholder == title && field.text == "5")
            field.text = "23"
            field.sendActions(for: .editingChanged)
            #expect(count == 23)
            field.text = "invalid"
            field.sendActions(for: .editingChanged)
            #expect(count == 23)
        }
    }

    @Test func clearingAnOptionalNumericFieldRemovesTheValue() async throws {
        var count: Int?
        let number = Binding(get: { count }, set: { count = $0 })
        let style = IntegerFormatStyle<Int>(locale: Locale(identifier: "en_US"))
        let fields: [TextField<Text>] = [
            .init(value: number, format: style) { Text("Count") },
            .init(key, value: number, format: style),
            .init(resource, value: number, format: style),
            .init(title, value: number, format: style),
        ]
        for view in fields {
            let hosted = Hosted(view)
            await hosted.settle()
            let field = try #require(hosted.all(UITextField.self).first)
            #expect(field.text == "")
            field.text = "28"
            field.sendActions(for: .editingChanged)
            #expect(count == 28)
            field.text = ""
            field.sendActions(for: .editingChanged)
            #expect(count == nil)
        }
    }

    @Test func formattersAndCallbacksReceiveEditingAndReturnEvents() async throws {
        var events: [String] = []
        let editing = { (began: Bool) in events.append(began ? "begin" : "end") }
        let commit = { events.append("commit") }
        let value = Binding.constant(4)
        let text = Binding.constant("4")
        let formatter = NumberFormatter()
        let both = [
            AnyView(TextField(key, text: text, onEditingChanged: editing, onCommit: commit)),
            AnyView(TextField(title, text: text, onEditingChanged: editing, onCommit: commit)),
            AnyView(TextField(key, value: value, formatter: formatter, onEditingChanged: editing, onCommit: commit)),
            AnyView(TextField(title, value: value, formatter: formatter, onEditingChanged: editing, onCommit: commit)),
        ]
        let changes = [
            AnyView(TextField(key, text: text, onEditingChanged: editing)),
            AnyView(TextField(title, text: text, onEditingChanged: editing)),
            AnyView(TextField(key, value: value, formatter: formatter, onEditingChanged: editing)),
            AnyView(TextField(title, value: value, formatter: formatter, onEditingChanged: editing)),
        ]
        let commits = [
            AnyView(TextField(key, text: text, onCommit: commit)),
            AnyView(TextField(title, text: text, onCommit: commit)),
            AnyView(TextField(key, value: value, formatter: formatter, onCommit: commit)),
            AnyView(TextField(title, value: value, formatter: formatter, onCommit: commit)),
            AnyView(SecureField(key, text: text, onCommit: commit)),
            AnyView(SecureField(title, text: text, onCommit: commit)),
        ]
        for (views, expected) in [(both, ["begin", "commit", "end"]), (changes, ["begin", "end"]), (commits, ["commit"])] {
            for view in views {
                events.removeAll()
                let hosted = Hosted(view)
                await hosted.settle()
                let field = try #require(hosted.all(UITextField.self).first)
                let delegate = try #require(field.delegate)
                delegate.textFieldDidBeginEditing(field)
                _ = delegate.textFieldShouldReturn(field)
                delegate.textFieldDidEndEditing(field)
                #expect(events == expected)
            }
        }
    }

    @Test func stepperButtonsApplyStrideAndClampBoundedValues() async throws {
        var count = 5.0
        let value = Binding(get: { count }, set: { count = $0 })
        let style = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US"))
        let add = { count += 2 }
        let subtract = { count -= 2 }
        let ordinary: [SwiftUI.Stepper<Text>] = [
            .init(key, onIncrement: add, onDecrement: subtract),
            .init(resource, onIncrement: add, onDecrement: subtract),
            .init(title, onIncrement: add, onDecrement: subtract),
            .init(key, value: value, step: 2),
            .init(resource, value: value, step: 2),
            .init(title, value: value, step: 2),
            .init(key, value: value, step: 2, format: style),
            .init(resource, value: value, step: 2, format: style),
            .init(title, value: value, step: 2, format: style),
        ]
        let bounded: [SwiftUI.Stepper<Text>] = [
            .init(key, value: value, in: 4...6, step: 2),
            .init(resource, value: value, in: 4...6, step: 2),
            .init(title, value: value, in: 4...6, step: 2),
            .init(key, value: value, in: 4...6, step: 2, format: style),
            .init(resource, value: value, in: 4...6, step: 2, format: style),
            .init(title, value: value, in: 4...6, step: 2, format: style),
        ]
        for (steppers, maximum) in [(ordinary, 7.0), (bounded, 6.0)] {
            for stepper in steppers {
                count = 5
                let hosted = Hosted(stepper)
                await hosted.settle()
                #expect(hosted.texts.contains(title))
                let buttons = hosted.all(_ButtonControl.self)
                try #require(buttons.count == 2)
                buttons[1].sendActions(for: .touchUpInside)
                #expect(count == maximum)
                buttons[0].sendActions(for: .touchUpInside)
                #expect(count == maximum - 2)
            }
        }
    }
}
}
