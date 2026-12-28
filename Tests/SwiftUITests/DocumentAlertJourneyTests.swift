import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct PendingFile: Identifiable {
    let id: String
}

private struct RestoreError: LocalizedError {
    var errorDescription: String? { "Missing file" }
    var recoverySuggestion: String? { "Try again" }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct DocumentAlertJourneyTests {
    private func choose(_ screen: AnyView, style: UIAlertController.Style, title: String?, message: String?,
                        button: String, role: UIAlertAction.Style = .default) async throws {
        let host = Hosted(screen)
        await host.finishTransitions()
        let alert = try #require(host.controller.presentedViewController as? UIAlertController)
        #expect(alert.preferredStyle == style)
        #expect(alert.title == title && alert.message == message)
        let action = try #require(alert.actions.first { $0.title == button })
        #expect(action.style == role)
        alert._perform(action)
        await host.finishTransitions()
        #expect(host.controller.presentedViewController == nil)
    }

    @Test func simpleAndDataDrivenAlertsDismissBeforeTheirHandlersRun() async throws {
        let row = Text("File")
        let title = "Export"
        let key: LocalizedStringKey = "Export"
        let shown = State(initialValue: true)
        let binding = shown.projectedValue
        var names: [String] = []
        let action = { Button("Save") { names.append(shown.wrappedValue ? "Still visible" : "Draft") } }
        let save = { (file: PendingFile) in Button("Save") { names.append(file.id) } }
        let message = { (file: PendingFile) in Text(file.id) }
        let file = PendingFile(id: "Draft")
        let simple = [
            AnyView(row.alert(Text(title), isPresented: binding, actions: action)),
            AnyView(row.alert(key, isPresented: binding, actions: action)),
            AnyView(row.alert(title, isPresented: binding, actions: action)),
            AnyView(row.alert(key, isPresented: binding, presenting: file, actions: save))
        ]
        let detailed = [
            AnyView(row.alert(title, isPresented: binding, actions: action, message: { Text("Draft") })),
            AnyView(row.alert(key, isPresented: binding, presenting: file, actions: save, message: message)),
            AnyView(row.alert(title, isPresented: binding, presenting: file, actions: save, message: message))
        ]
        for (views, detail) in [(simple, nil as String?), (detailed, "Draft")] {
            for view in views {
                names.removeAll()
                binding.wrappedValue = true
                try await choose(view, style: .alert, title: title, message: detail, button: "Save")
                #expect(names == ["Draft"] && !shown.wrappedValue)
            }
        }
        binding.wrappedValue = true
        let host = Hosted(row.alert(key, isPresented: binding, presenting: nil as PendingFile?, actions: save))
        await host.finishTransitions()
        #expect(host.controller.presentedViewController == nil)
    }

    @Test func confirmationVisibilityKeepsOptionalTitlesOutOfTheActionSheet() async throws {
        let row = Text("Options")
        let key: LocalizedStringKey = "Export"
        let title = "Export"
        let binding = State(initialValue: true).projectedValue
        var calls = 0
        let save = { Button("Save") { calls += 1 } }
        let hidden = [
            AnyView(row.confirmationDialog(key, isPresented: binding, actions: save)),
            AnyView(row.confirmationDialog(title, isPresented: binding, titleVisibility: .hidden, actions: save))
        ]
        for screen in hidden {
            binding.wrappedValue = true
            try await choose(screen, style: .actionSheet, title: nil, message: nil, button: "Save")
            #expect(!binding.wrappedValue)
        }
        binding.wrappedValue = true
        let visible = row.confirmationDialog(key, isPresented: binding, titleVisibility: .visible,
                                             actions: save, message: { Text("Draft") })
        try await choose(AnyView(visible), style: .actionSheet, title: title, message: "Draft", button: "Save")
        #expect(!binding.wrappedValue && calls == 3)
        #expect(DialogSeverity.critical != .standard)
        #expect(Set([PresentationPlacement.leading, .trailing, .center, .automatic, .leading]).count == 4)
    }

    @Test func legacyItemAndBooleanDialogsApplyButtonRolesAndClearState() async throws {
        let row = Text("Review")
        let chosen = State<PendingFile?>(initialValue: PendingFile(id: "Draft")).projectedValue
        let presented = State(initialValue: true).projectedValue
        var events: [String] = []
        let simple = row.alert(isPresented: presented) {
            Alert(title: Text("Export"), message: Text("Draft"), dismissButton: .default(Text("Done")) { events.append("Done") })
        }
        try await choose(AnyView(simple), style: .alert, title: "Export", message: "Draft", button: "Done")
        #expect(!presented.wrappedValue)
        let prompt = row.alert(item: chosen) { file in
            Alert(title: Text("Delete"), message: Text(file.id),
                  primaryButton: .destructive(Text("Remove")) { events.append(file.id) },
                  secondaryButton: .cancel(Text("Keep")) { events.append("Keep") })
        }
        try await choose(AnyView(prompt), style: .alert, title: "Delete", message: "Draft", button: "Remove", role: .destructive)
        #expect(chosen.wrappedValue == nil)
        presented.wrappedValue = true
        let menu = row.actionSheet(isPresented: presented) {
            ActionSheet(title: Text("Share"), buttons: [.cancel { events.append("Cancel") }])
        }
        try await choose(AnyView(menu), style: .actionSheet, title: "Share", message: nil, button: "Cancel", role: .cancel)
        #expect(!presented.wrappedValue)
        chosen.wrappedValue = PendingFile(id: "Copy")
        let item = row.actionSheet(item: chosen) { file in
            ActionSheet(title: Text(file.id), buttons: [.cancel(Text("Back")) { events.append("Back") }])
        }
        try await choose(AnyView(item), style: .actionSheet, title: "Copy", message: nil, button: "Back", role: .cancel)
        #expect(chosen.wrappedValue == nil)
        #expect(events == ["Done", "Draft", "Cancel", "Back"])
    }

    @Test func recoveryAlertsPublishTheirSuggestionAndClearThePresentation() async throws {
        let row = Text("Restore")
        let error = RestoreError()
        let presented = State(initialValue: true).projectedValue
        var retried = 0
        let retry = { Button("Retry") { retried += 1 } }
        let screens = [
            AnyView(row.alert(isPresented: presented, error: error, actions: retry)),
            AnyView(row.alert(isPresented: presented, error: error, actions: { _ in retry() },
                              message: { Text($0.recoverySuggestion ?? "") }))
        ]
        for screen in screens {
            presented.wrappedValue = true
            try await choose(screen, style: .alert, title: "Missing file", message: "Try again", button: "Retry")
            #expect(!presented.wrappedValue)
        }
        #expect(retried == 2)
    }
}
}
