import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct DocumentTitleKey: FocusedValueKey {
    typealias Value = Binding<String>
}

extension FocusedValues {
    fileprivate var editableTitle: Binding<String>? {
        get { self[DocumentTitleKey.self] }
        set { self[DocumentTitleKey.self] = newValue }
    }
}

private struct EditorCommandBar: View {
    @FocusedBinding(\.editableTitle) var title
    @FocusedObject var counter: LegacyModel?
    @FocusedValue(Model.self) var document
    var body: some View {
        VStack {
            Text(verbatim: "\(title ?? "-") \(counter?.value ?? 0) \(document?.name ?? "-")")
            Button("Rename") {
                title = "Draft"
                $counter?.value.wrappedValue = 3
            }
            Button("Save") {
                $title.wrappedValue = "Final"
                $title.wrappedValue = nil
            }
        }
    }
}

private struct FocusSnapshot: View {
    @Environment(\.self) var values
    let capture: (EnvironmentValues) -> Void
    var body: some View {
        let _ = capture(values)
        Text(values.isFocused ? "Editing" : "Reading")
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct EditorFocusJourneyTests {
    @Test(arguments: [true, false])
    func visibleEditorPublishesBindingsAndModelsForCommands(scene: Bool) async {
        let title = State(initialValue: "Notes")
        let model = Model()
        model.name = "Session"
        let legacy = LegacyModel()
        let absent: LegacyModel? = nil
        let noTitle: Binding<String>? = nil
        let empty = _FocusedValuesStore.shared.values
        let editor = Hosted(VStack {
            if scene {
                Text("Scene").focusedSceneObject(legacy).focusedSceneObject(absent)
                    .focusedSceneValue(model).focusedSceneValue(\.editableTitle, title.projectedValue)
                    .focusedSceneValue(\.editableTitle, noTitle)
            } else {
                Text("Field").focusedObject(legacy).focusedObject(absent).focusedValue(model)
                    .focusedValue(\.editableTitle, Optional(title.projectedValue))
            }
            EditorCommandBar()
        })
        await editor.settle()
        #expect(_FocusedValuesStore.shared.values != empty)
        #expect(editor.texts.contains("Notes 1 Session"))
        await editor.tap(text: "Rename")
        #expect(title.wrappedValue == "Draft" && legacy.value == 3)
        await editor.tap(text: "Save")
        #expect(title.wrappedValue == "Final")
    }

    @Test func focusLinksPropagateChangesBetweenFieldsAndKeyboardFocusState() async throws {
        let enabled = FocusState<Bool>()
        let selected = FocusState<String?>()
        let next = FocusState<Int?>()
        enabled.wrappedValue = true
        selected.projectedValue.projectedValue.wrappedValue = "title"
        var first = EnvironmentValues(), second = EnvironmentValues()
        let host = Hosted(VStack {
            FocusSnapshot { first = $0 }.focused(enabled.projectedValue)
                .focusable(true, interactions: .automatic).focusEffectDisabled()
            FocusSnapshot { second = $0 }.focused(selected.projectedValue, equals: "notes")
                .defaultFocus(next.projectedValue, 2, priority: .userInitiated)
        })
        await host.settle(until: { next.wrappedValue == 2 })
        #expect(host.texts == ["Editing", "Reading"])
        #expect(!first.isFocusEffectEnabled && next.projectedValue.wrappedValue == 2)
        let current = try #require(first.focusLink)
        let destination = try #require(second.focusLink)
        current.set(false)
        destination.set(true)
        #expect(!enabled.wrappedValue && selected.wrappedValue == "notes")
        #expect(FocusInteractions(rawValue: 3) == .automatic)
    }

    @Test func textEntryPoliciesReachUIKitAndEditingChangesFlowBack() throws {
        let name = State(initialValue: "Studio")
        let email = State(initialValue: "hello@example.invalid")
        let host = Hosted(VStack {
            TextField("Name", text: name.projectedValue)
                .textFieldStyle(.automatic).autocapitalization(.words).disableAutocorrection(false)
            TextField("Address", text: email.projectedValue)
                .textFieldStyle(.plain).textInputAutocapitalization(.never)
                .autocorrectionDisabled().textContentType(.emailAddress)
        })
        let fields = host.all(UITextField.self)
        try #require(fields.count == 2)
        #expect(fields[0].autocapitalizationType == .words && fields[0].autocorrectionType == .yes)
        #expect(fields[1].autocapitalizationType == .none && fields[1].autocorrectionType == .no)
        #expect(fields[1].textContentType == .emailAddress)
        fields[1].text = "updated@example.invalid"
        fields[1].sendActions(for: .editingChanged)
        #expect(email.wrappedValue == "updated@example.invalid" && name.wrappedValue == "Studio")
    }

    @Test func activityContinuationOnlyRunsForTheMountedDocument() async throws {
        let type = "org.example.document." + UUID().uuidString
        var opened: [String] = []
        let document = Text("Open")
            .userActivity(type, element: Optional("Draft")) { title, activity in activity.title = title }
            .onContinueUserActivity(type) { activity in opened.append(activity.title ?? "") }
            .onOpenURL(prefersInApp: true)
            .handlesExternalEvents(preferring: [type], allowing: [type])
        let host = Hosted(AnyView(Text("Closed")))
        #expect(host.controller.userActivity == nil)
        host.controller.rootView = AnyView(document)
        await host.settle()
        let activity = try #require(host.controller.userActivity)
        #expect(activity.title == "Draft" && activity.activityType == type)
        #expect(_UserActivityHandlers.handle(activity))
        #expect(opened == ["Draft"])
        host.controller.rootView = AnyView(Text("Closed").userActivity(type, isActive: false) { _ in
            Issue.record("Inactive documents should not publish an activity")
        })
        await host.settle()
        #expect(host.controller.userActivity == nil)
        #expect(!_UserActivityHandlers.handle(NSUserActivity(activityType: type)))
        #expect(opened == ["Draft"])
    }
}
}
