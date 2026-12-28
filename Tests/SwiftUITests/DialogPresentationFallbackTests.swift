import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct DraftSelection: Hashable, Identifiable {
    let id: Int
    let title: String
}

private struct MissingSummary: LocalizedError {}

private struct SmallDraftPanel: CustomPresentationDetent {
    static func height(in context: Context) -> CGFloat? { context.maxDetentValue / 4 }
}

@MainActor private final class DismissObserver: NSObject, UIAdaptivePresentationControllerDelegate {
    var dismissed: UIViewController?
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        dismissed = presentationController.presentedViewController
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct DialogPresentationFallbackTests {
        private func root<V: View, N: ViewNode>(_ host: Hosted<V>, as type: N.Type) throws -> N {
            let view = try #require(host.view as? _UIHostingView<V>)
            return try #require(view.host.root as? N)
        }

        private func inactiveSpec<V: View>(_ view: V) throws -> _AlertSpec {
            let host = Hosted(view)
            let node = try root(host, as: AlertNode.self)
            #expect(!node.modifier.isPresented.wrappedValue)
            #expect(host.controller.presentedViewController == nil)
            return node.modifier.spec(node.environment)
        }

        @Test func dialogsWithoutTheirRequiredSelectionStayHiddenAndDoNotBuildStaleActions() throws {
            let source = Text("Drafts")
            let absent: DraftSelection? = nil
            let selection = Binding.constant(absent)
            let show = Binding.constant(true)
            let title = Text("Remove?")
            let actions = { (draft: DraftSelection) in Button(draft.title) { Issue.record("Unexpected action") } }
            let message = { (draft: DraftSelection) in Text(draft.title) }
            let alert = try inactiveSpec(source.alert(title, isPresented: show, presenting: absent, actions: actions, message: message))
            let dialog = try inactiveSpec(source.confirmationDialog(title, isPresented: show, presenting: absent,
                                                                     actions: actions, message: message))
            let brief = try inactiveSpec(source.confirmationDialog(title, isPresented: show, presenting: absent, actions: actions))
            let item = try inactiveSpec(source.alert(title, item: selection, actions: actions))
            let legacy = try inactiveSpec(source.alert(item: selection) { Alert(title: Text($0.title)) })
            let sheet = try inactiveSpec(source.actionSheet(item: selection) { ActionSheet(title: Text($0.title)) })
            for spec in [alert, dialog, brief, item, legacy, sheet] {
                #expect(spec.message == nil)
                #expect(spec.buttons.isEmpty)
            }
            #expect(alert.title == "Remove?" && item.title == "Remove?")
            #expect(legacy.title.isEmpty && sheet.title.isEmpty)
        }

        @Test func missingErrorMetadataFallsBackToDismissalAndDoesNotRunActions() async throws {
            let shown = State(initialValue: true)
            let missing: MissingSummary? = nil
            let view = Text("Editor")
            let host = Hosted(AnyView(view.alert(isPresented: shown.projectedValue, error: MissingSummary()) { EmptyView() }))
            await host.finishTransitions()
            let alert = try #require(host.controller.presentedViewController as? UIAlertController)
            #expect(alert.title == nil)
            let button = try #require(alert.actions.first)
            #expect(button.title == "OK" && button.style == .cancel)
            alert._perform(button)
            await host.finishTransitions()
            #expect(!shown.wrappedValue)
            #expect(host.controller.presentedViewController == nil)
            let fallback = try inactiveSpec(view.alert(isPresented: .constant(true), error: missing,
                                                       actions: { _ in Button("Retry") {} },
                                                       message: { _ in Text("Offline") }))
            #expect(fallback.title.isEmpty && fallback.buttons.isEmpty)
            let absent = Binding.constant(missing)
            let short = try inactiveSpec(view.alert(error: absent) { Button("OK") {} })
            let long = try inactiveSpec(view.alert(error: absent) { _ in Button("Retry") {} } message: { _ in Text("Offline") })
            #expect(short.title.isEmpty && long.title.isEmpty)
            #expect(short.buttons.map(\.title) == ["OK"] && long.buttons.isEmpty)
        }

        @Test func sheetPopoverAndNavigationResolveTheCurrentItemWhenContentIsRequested() throws {
            let item = State<DraftSelection?>(initialValue: nil)
            func check<V: View>(_ view: V) throws {
                let host = Hosted(view)
                let node = try root(host, as: PresentationNode.self)
                #expect(node.modifier.content().view is EmptyView)
                item.wrappedValue = DraftSelection(id: 4, title: "Saved")
                #expect(node.modifier.isPresented.wrappedValue)
                #expect(ViewInspection.text(in: node.modifier.content()) == "Saved")
                node.modifier.isPresented.wrappedValue = false
                #expect(item.wrappedValue == nil)
                #expect(node.modifier.content().view is EmptyView)
            }
            let base = Text("Editor")
            try check(base.sheet(item: item.projectedValue) { Text($0.title) })
            try check(base.popover(item: item.projectedValue) { Text($0.title) })
            try check(base.fullScreenCover(item: item.projectedValue) { Text($0.title) })
            let host = Hosted(base.navigationDestination(item: item.projectedValue) { Text($0.title) })
            let node = try root(host, as: NavigationPresentedNode.self)
            item.wrappedValue = DraftSelection(id: 5, title: "Latest")
            #expect(ViewInspection.text(in: node.modifier.destination()) == "Latest")
            item.wrappedValue = nil
            #expect(node.modifier.destination().view is EmptyView)
        }

        @Test func dismissalDelegateForwardsConfirmationAndDismissalToTheCorrectOwner() async throws {
            var events: [String] = []
            let source = Text("Draft").dismissalConfirmationDialog(Text("Discard changes?"), shouldPresent: true) {
                Button("Remove", role: .destructive) { events.append("removed") }
            }
            let host = Hosted(source)
            let node = try root(host, as: DismissalConfirmationNode.self)
            let delegate = _DismissalConfirmationDelegate()
            let observer = DismissObserver()
            delegate.node = node
            delegate.previous = observer
            let presentation = UIPresentationController(presentedViewController: host.controller, presenting: nil)
            delegate.presentationControllerDidAttemptToDismiss(presentation)
            await host.finishTransitions()
            let dialog = try #require(host.controller.presentedViewController as? UIAlertController)
            let action = try #require(dialog.actions.first { $0.style == .destructive })
            #expect(action.title == "Remove")
            dialog._perform(action)
            await host.finishTransitions()
            #expect(events == ["removed"])
            delegate.presentationControllerDidDismiss(presentation)
            #expect(observer.dismissed === host.controller)
            let detents: Set<PresentationDetent> = [.custom(SmallDraftPanel.self), .custom(SmallDraftPanel.self)]
            #expect(detents.count == 1)
        }
    }
}
