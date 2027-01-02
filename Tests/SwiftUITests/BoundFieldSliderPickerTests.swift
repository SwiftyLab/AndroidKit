import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private final class MissingFieldFormat: Formatter, @unchecked Sendable {
    override func string(for obj: Any?) -> String? { nil }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct BoundFieldSliderPickerTests {
    @Test func fieldsWithoutAnExplicitPromptShareTheEditingAndSubmissionFlow() throws {
        let stored = State(initialValue: "draft")
        let text = stored.projectedValue
        let key = LocalizedStringKey("Title")
        let title = String("Title")
        let resource = LocalizedStringResource("Title")
        let fields: [(AnyView, String, Bool)] = [
            (AnyView(TextField(key, text: text)), title, false),
            (AnyView(TextField(title, text: text)), title, false),
            (AnyView(TextField(key, text: text, prompt: nil)), title, false),
            (AnyView(TextField(key, text: text, axis: .vertical)), title, false),
            (AnyView(TextField(title, text: text, axis: .vertical)), title, false),
            (AnyView(TextField(text: text) { Text(title) }), "", false),
            (AnyView(TextField(text: text, axis: .horizontal) { Text(title) }), "", false),
            (AnyView(TextField(resource, text: text, prompt: nil, axis: .horizontal)), title, false),
            (AnyView(TextField(title, text: text, prompt: nil, axis: .vertical)), title, false),
            (AnyView(SecureField(key, text: text, prompt: nil)), title, true),
            (AnyView(SecureField(title, text: text, prompt: nil)), title, true),
            (AnyView(SecureField(text: text) { Text(title) }), "", true)
        ]
        var submissions: [String] = []
        for (index, entry) in fields.enumerated() {
            let host = Hosted(entry.0.onSubmit { submissions.append(stored.wrappedValue) })
            let field = try #require(host.all(UITextField.self).first)
            let delegate = try #require(field.delegate)
            #expect(field.placeholder == entry.1 && field.isSecureTextEntry == entry.2)
            #expect(field.text == stored.wrappedValue)
            delegate.textFieldDidBeginEditing(field)
            let edited = "revision \(index)"
            field.text = edited
            field.sendActions(for: .editingChanged)
            #expect(stored.wrappedValue == edited)
            #expect(delegate.textFieldShouldReturn(field))
            delegate.textFieldDidEndEditing(field)
            #expect(submissions.last == edited)
        }
        #expect(submissions.count == fields.count)
        let fallback = Hosted(TextField(String("Count"), value: .constant(2), formatter: MissingFieldFormat()))
        let input = try #require(fallback.all(UITextField.self).first)
        #expect(input.text?.isEmpty == true)
    }

    @Test func sliderDefaultLabelsAndTrackingHandlersStillCommitValues() throws {
        let stored = State(initialValue: 0.0)
        let value = stored.projectedValue
        let bounds = 0.0...12.0
        let name = { Text("Size") }
        let minimum = { Text("Small") }
        let maximum = { Text("Large") }
        let sliders: [(AnyView, Double)] = [
            (AnyView(Slider(value: value, in: bounds)), 4.75),
            (AnyView(Slider(value: value, in: bounds, step: 3)), 6),
            (AnyView(Slider(value: value, in: bounds, label: name)), 4.75),
            (AnyView(Slider(value: value, in: bounds, step: 3, label: name)), 6),
            (AnyView(Slider(value: value, in: bounds, label: name,
                            minimumValueLabel: minimum, maximumValueLabel: maximum)), 4.75),
            (AnyView(Slider(value: value, in: bounds, step: 3, label: name,
                            minimumValueLabel: minimum, maximumValueLabel: maximum)), 6),
            (AnyView(Slider(value: value, in: bounds,
                            minimumValueLabel: minimum(), maximumValueLabel: maximum(), label: name)), 4.75),
            (AnyView(Slider(value: value, in: bounds, step: 3,
                            minimumValueLabel: minimum(), maximumValueLabel: maximum(), label: name)), 6),
            (AnyView(Slider<Text, EmptyView>(value: value, in: bounds, neutralValue: 2,
                                            enabledBounds: 2...4, label: name)), 4),
            (AnyView(Slider<Text, EmptyView>(value: value, in: bounds, step: 3, neutralValue: 3,
                                            enabledBounds: 3...9, label: name)), 6)
        ]
        for (view, expected) in sliders {
            stored.wrappedValue = 3
            let hosted = Hosted(view)
            let control = try #require(hosted.all(UISlider.self).first)
            #expect(control.value == 3)
            control.sendActions(for: .touchDown)
            control.value = 4.75
            control.sendActions(for: .valueChanged)
            control.sendActions(for: .touchUpOutside)
            #expect(stored.wrappedValue == expected)
        }
    }

    @Test func missingSelectionLeavesPickerBlankUntilTheUserPicksAnItem() throws {
        let selection = State(initialValue: 99)
        let picker = Picker("Size", selection: selection.projectedValue) {
            Text("Small").tag(1)
            Text("Large").tag(2)
        }
        let host = Hosted(picker)
        let label = try #require(host.all(_MenuButton.self).first)
        let actions = try #require(label.menu?.children.compactMap { $0 as? UIAction })
        try #require(actions.count == 2)
        #expect(actions.map(\.title) == ["Small", "Large"])
        #expect(!host.texts.contains("Large"))
        actions[1]._handler(actions[1])
        #expect(selection.wrappedValue == 2)
        selection.wrappedValue = 99
        let segmented = Hosted(picker.pickerStyle(.segmented))
        let control = try #require(segmented.all(UISegmentedControl.self).first)
        #expect(control.selectedSegmentIndex == -1)
        control.selectedSegmentIndex = 0
        control.sendActions(for: .valueChanged)
        #expect(selection.wrappedValue == 1)
    }
}
}
