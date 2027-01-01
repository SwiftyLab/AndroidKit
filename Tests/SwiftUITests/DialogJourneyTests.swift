import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct SaveFailure: LocalizedError {
    var errorDescription: String? { "Save failed" }
    var recoverySuggestion: String? { "Check the connection" }
}

// Let the alert infer its error type from LocalizedError. An explicitly typed
// binding selects the more general Error overload instead.
private extension LocalizedError where Self == SaveFailure {
    static var failedSave: Self { SaveFailure() }
}

private struct ShortPanel: CustomPresentationDetent {
    static func height(in context: Context) -> CGFloat? {
        context.maxDetentValue / (context.horizontalSizeClass == .regular ? 2 : 3)
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct DialogJourneyTests {
    private let key: LocalizedStringKey = "Review"
    private let resource = LocalizedStringResource("Review")
    private let title = "Review"

    private func choose(_ view: AnyView, style: UIAlertController.Style, title: String?, message: String?,
                        action: String, role: UIAlertAction.Style) async throws {
        let hosted = Hosted(view)
        await hosted.settle()
        await hosted.finishTransitions()
        let alert = try #require(hosted.controller.presentedViewController as? UIAlertController)
        #expect(alert.preferredStyle == style)
        #expect(alert.title == title)
        #expect(alert.message == message)
        if style == .actionSheet {
            #expect(alert.actions.filter { $0.style == .cancel }.count == 1)
        }
        let selected = try #require(alert.actions.first { $0.title == action })
        #expect(selected.style == role)
        alert._perform(selected)
        await hosted.finishTransitions()
        #expect(hosted.controller.presentedViewController == nil)
    }

    @Test func itemDialogsClearTheSelectionBeforeCallingItsAction() async throws {
        var item: String? = "Draft"
        var removed: [String] = []
        let selection = Binding(get: { item }, set: { item = $0 })
        let actions = { (name: String) in
            Button("Remove", role: .destructive) {
                #expect(item == nil)
                removed.append(name)
            }
        }
        let message = { (name: String) in Text(verbatim: name) }
        let base = Text("Editor")
        let alerts = [
            AnyView(base.alert(key, item: selection, actions: actions)),
            AnyView(base.alert(resource, item: selection, actions: actions)),
            AnyView(base.alert(title, item: selection, actions: actions)),
        ]
        let detailedAlerts = [
            AnyView(base.alert(key, item: selection, actions: actions, message: message)),
            AnyView(base.alert(resource, item: selection, actions: actions, message: message)),
            AnyView(base.alert(title, item: selection, actions: actions, message: message)),
        ]
        let hiddenTitles = [
            AnyView(base.confirmationDialog(key, item: selection, actions: actions)),
            AnyView(base.confirmationDialog(resource, item: selection, actions: actions)),
            AnyView(base.confirmationDialog(title, item: selection, actions: actions)),
        ]
        let visibleTitles = [
            AnyView(base.confirmationDialog(key, item: selection, titleVisibility: .visible, actions: actions, message: message)),
            AnyView(base.confirmationDialog(resource, item: selection, titleVisibility: .visible, actions: actions, message: message)),
            AnyView(base.confirmationDialog(title, item: selection, titleVisibility: .visible, actions: actions, message: message)),
        ]
        let cases: [([AnyView], UIAlertController.Style, String?, String?)] = [
            (alerts, .alert, title, nil), (detailedAlerts, .alert, title, "Draft"),
            (hiddenTitles, .actionSheet, nil, nil), (visibleTitles, .actionSheet, title, "Draft"),
        ]
        for (views, style, heading, body) in cases {
            for view in views {
                item = "Draft"
                removed.removeAll()
                try await choose(view, style: style, title: heading, message: body, action: "Remove", role: .destructive)
                #expect(removed == ["Draft"])
                #expect(item == nil)
            }
        }
    }

    @Test func confirmationRequiresDataAndCancelDoesNotInvokeTheAction() async throws {
        var shown = true
        var suppressed = false
        var choice: String?
        let present = Binding(get: { shown }, set: { shown = $0 })
        let suppress = Binding(get: { suppressed }, set: { suppressed = $0 })
        let actions = { (name: String) in Button("Save") { choice = name } }
        let message = { (name: String) in Text(verbatim: name) }
        let base = Text("Editor")
            .dialogIcon(Image(systemName: "folder"))
            .dialogSuppressionToggle(key, isSuppressed: suppress)
            .dialogSuppressionToggle(resource, isSuppressed: suppress)
            .dialogSuppressionToggle(title, isSuppressed: suppress)
            .dialogSuppressionToggle(Text("Skip"), isSuppressed: suppress)
            .dialogSuppressionToggle(isSuppressed: suppress)
        let missing = Hosted(base.confirmationDialog(key, isPresented: present, presenting: nil as String?, actions: actions))
        await missing.settle()
        #expect(missing.controller.presentedViewController == nil)
        let simple = [
            AnyView(base.confirmationDialog(key, isPresented: present, presenting: "Draft", actions: actions)),
            AnyView(base.confirmationDialog(resource, isPresented: present, presenting: "Draft", actions: actions)),
            AnyView(base.confirmationDialog(title, isPresented: present, presenting: "Draft", actions: actions)),
        ]
        let detailed = [
            AnyView(base.confirmationDialog(key, isPresented: present, presenting: "Draft", actions: actions, message: message)),
            AnyView(base.confirmationDialog(resource, isPresented: present, presenting: "Draft", actions: actions, message: message)),
            AnyView(base.confirmationDialog(title, isPresented: present, presenting: "Draft", actions: actions, message: message)),
        ]
        for view in simple {
            shown = true
            try await choose(view, style: .actionSheet, title: nil, message: nil, action: "Cancel", role: .cancel)
            #expect(!shown && choice == nil && !suppressed)
        }
        for view in detailed {
            shown = true
            choice = nil
            try await choose(view, style: .actionSheet, title: nil, message: "Draft", action: "Save", role: .default)
            #expect(!shown && choice == "Draft" && !suppressed)
        }
    }

    @Test func errorAlertsClearTheErrorAndExposeItsRecoverySuggestion() async throws {
        var failure: SaveFailure? = SaveFailure()
        var retries = 0
        let error = Binding(get: { failure }, set: { failure = $0 })
        let base = Text("Save")
        let simple = AnyView(base.alert(error: error) { Button("Retry") { retries += 1 } })
        let detailed = AnyView(base.alert(error: error) { _ in
            Button("Retry") { retries += 1 }
        } message: { reason in
            Text(verbatim: reason.recoverySuggestion ?? "")
        })
        for (view, message) in [(simple, nil as String?), (detailed, "Check the connection")] {
            failure = SaveFailure()
            try await choose(view, style: .alert, title: "Save failed", message: message, action: "Retry", role: .default)
            #expect(failure == nil)
        }
        #expect(retries == 2)
    }

    @Test func inferredLocalizedErrorsDismissBeforeRetrying() async throws {
        var shown = true
        var attempts = 0
        let base = Text("Draft")
        let retry = {
            #expect(!shown)
            attempts += 1
        }
        let short = AnyView(base.alert(error: Binding(
            get: { shown ? .some(.failedSave) : nil }, set: { shown = $0 != nil }
        )) {
            Button("Retry", action: retry)
        })
        let detailed = AnyView(base.alert(error: Binding(
            get: { shown ? .some(.failedSave) : nil }, set: { shown = $0 != nil }
        )) { _ in
            Button("Retry", action: retry)
        } message: { failure in
            Text(verbatim: failure.recoverySuggestion ?? "")
        })
        for (view, message) in [(short, nil as String?), (detailed, "Check the connection")] {
            shown = true
            try await choose(view, style: .alert, title: "Save failed", message: message, action: "Retry", role: .default)
            #expect(!shown)
        }
        #expect(attempts == 2)
    }

    @Test func aProtectedInspectorPromptsOnDismissalAndKeepsTheDraftOnCancel() async throws {
        var shown = true
        var discarded = 0
        let open = Binding(get: { shown }, set: { shown = $0 })
        let actions = { Button("Discard", role: .destructive) { discarded += 1 } }
        let message = { Text("Unsaved changes") }
        let content = VStack {
            Text("Inspector")
                .inspectorColumnWidth(300)
                .presentationDetents([.medium, .large, .height(100), .fraction(0.7), .custom(ShortPanel.self)],
                                     selection: .constant(.medium))
            Text("Draft")
                .inspectorColumnWidth(min: 210, ideal: 300, max: 420)
                .presentationCornerRadius(15)
                .presentationDragIndicator(.visible)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationContentInteraction(.scrolls)
                .presentationCompactAdaptation(.sheet)
                .presentationCompactAdaptation(horizontal: .popover, vertical: .none)
                .presentationPlacement(.leading)
        }
        let simple = [
            AnyView(content.dismissalConfirmationDialog(key, shouldPresent: true, actions: actions)),
            AnyView(content.dismissalConfirmationDialog(resource, shouldPresent: true, actions: actions)),
            AnyView(content.dismissalConfirmationDialog(title, shouldPresent: true, actions: actions)),
        ]
        let detailed = [
            AnyView(content.dismissalConfirmationDialog(key, shouldPresent: true, actions: actions, message: message)),
            AnyView(content.dismissalConfirmationDialog(resource, shouldPresent: true, actions: actions, message: message)),
            AnyView(content.dismissalConfirmationDialog(title, shouldPresent: true, actions: actions, message: message)),
        ]
        for (views, body) in [(simple, nil as String?), (detailed, "Unsaved changes")] {
            for view in views {
                shown = true
                let hosted = Hosted(Text("Editor").inspector(isPresented: open) { view })
                await hosted.settle()
                await hosted.finishTransitions()
                let inspector = try #require(hosted.controller.presentedViewController)
                #expect(inspector.isModalInPresentation)
                let sheet = try #require(inspector.sheetPresentationController)
                #expect(sheet.detents.count == 5)
                #expect(sheet.prefersGrabberVisible && sheet.preferredCornerRadius == 15)
                #expect(!sheet.prefersScrollingExpandsWhenScrolledToEdge)
                #expect(sheet.selectedDetentIdentifier == .medium)
                sheet.delegate?.presentationControllerDidAttemptToDismiss(sheet)
                await hosted.finishTransitions()
                let alert = try #require(inspector.presentedViewController as? UIAlertController)
                #expect(alert.title == title && alert.message == body)
                #expect(alert.actions.map(\.style) == [.destructive, .cancel])
                let cancel = try #require(alert.actions.last)
                alert._perform(cancel)
                await hosted.finishTransitions()
                #expect(inspector.presentedViewController == nil && shown)
                #expect(discarded == 0)
                inspector.dismiss(animated: false)
                await hosted.settle()
            }
        }
    }

    @Test func sheetBackgroundResolvesToTheRequestedColor() async throws {
        let hosted = Hosted(Text("Editor").sheet(isPresented: .constant(true)) {
            Text("Panel").presentationBackground(Color(red: 0, green: 0, blue: 1))
        })
        await hosted.settle()
        await hosted.finishTransitions()
        let sheet = try #require(hosted.controller.presentedViewController)
        let background = try #require(sheet.view.backgroundColor)
        #expect(background.cgColor == UIColor(red: 0, green: 0, blue: 1, alpha: 1).cgColor)
        sheet.dismiss(animated: false)
    }

    @Test func popoversAndCoversClearTheirSourceWhenDismissed() async throws {
        struct Document: Identifiable { let id: Int }
        var selected: Document?
        var visible = false
        var dismissals = 0
        let selection = Binding(get: { selected }, set: { selected = $0 })
        let shown = Binding(get: { visible }, set: { visible = $0 })
        let base = Text("Files")
        let itemViews: [(AnyView, UIModalPresentationStyle)] = [
            (AnyView(base.fullScreenCover(item: selection, onDismiss: { dismissals += 1 }) { Text("File \($0.id)") }), .fullScreen),
            (AnyView(base.popover(item: selection, arrowEdge: .bottom) { Text("File \($0.id)") }), .formSheet),
        ]
        let toggleViews: [(AnyView, UIModalPresentationStyle)] = [
            (AnyView(base.fullScreenCover(isPresented: shown, onDismiss: { dismissals += 1 }) { Text("File 7") }), .fullScreen),
            (AnyView(base.popover(isPresented: shown, attachmentAnchor: .point(.center)) { Text("File 7") }), .formSheet),
        ]
        for (views, byItem) in [(itemViews, true), (toggleViews, false)] {
            for (view, style) in views {
                selected = byItem ? Document(id: 7) : nil
                visible = !byItem
                let hosted = Hosted(view)
                await hosted.settle()
                await hosted.finishTransitions()
                let presented = try #require(hosted.controller.presentedViewController)
                #expect(presented.modalPresentationStyle == style)
                #expect(hosted.frame(of: "File 7") != nil)
                presented.dismiss(animated: true)
                await hosted.finishTransitions()
                #expect(hosted.controller.presentedViewController == nil)
                #expect(!visible && selected == nil)
            }
        }
        #expect(dismissals == 2)
    }
}
}
