import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private struct NoWindowApp: App {
    var body: some Scene { SceneBuilder.buildOptional(nil) }
}

private final class CapturingApplication: UIApplication {
    var opened: [URL] = []

    override func open(_ url: URL, options: [UIApplication.OpenExternalURLOptionsKey: Any] = [:],
                       completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        opened.append(url)
        completion?(url.scheme == "sample")
    }
}

private struct NotebookFailure: LocalizedError {}

private extension LocalizedError where Self == NotebookFailure {
    static var notebookFailure: Self { NotebookFailure() }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct SceneRecoveryMountedEdgeTests {
        @Test func noAvailableSceneLeavesAnEmptyHostAndPhaseObserversAreReleased() async {
            let host = Hosted(_AppRootView(app: _AppBox(app: NoWindowApp())))
            await host.settle()
            #expect(host.texts.isEmpty)
            weak var observed: _ScenePhaseModel?
            do {
                let model = _ScenePhaseModel()
                observed = model
                NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
                #expect(model.phase == .background)
                NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
                #expect(model.phase == .active)
            }
            #expect(observed == nil)
            await host.settle()
            #expect(host.texts.isEmpty)
        }

        @Test func systemActionForwardsTheOriginalURLAndReportsTheApplicationResult() throws {
            let previous = UIApplication._shared
            defer { UIApplication._shared = previous }
            let app = CapturingApplication()
            UIApplication._shared = app
            let first = try #require(URL(string: "sample://note/5"))
            let second = try #require(URL(string: "unknown://note/7"))
            let action = OpenURLAction { _ in .systemAction }
            var results: [Bool] = []
            action(first)
            action(second) { results.append($0) }
            let redirect = OpenURLAction { _ in .systemAction(first) }
            redirect(second) { results.append($0) }
            #expect(app.opened == [first, second, first])
            #expect(results == [false, true])
        }

        @Test func unmountedStorageWritesToTheStandardDomainAndReadsExternalUpdates() {
            let key = "test.unmounted." + UUID().uuidString
            defer { UserDefaults.standard.removeObject(forKey: key) }
            let value = AppStorage(wrappedValue: 3, key)
            #expect(value.wrappedValue == 3)
            value.wrappedValue = 7
            #expect(UserDefaults.standard.integer(forKey: key) == 7)
            UserDefaults.standard.set(9, forKey: key)
            #expect(value.wrappedValue == 9)
        }

        @Test func absentErrorsAndDocumentDoNotTriggerPresentation() async {
            var failed = false
            var events: [String] = []
            let base = Text("Notebook")
            let simple = base.alert(error: Binding(
                get: { failed ? .some(.notebookFailure) : nil }, set: { failed = $0 != nil }
            )) {
                Button("Retry") { events.append("retry") }
            }
            let detailed = base.alert(error: Binding(
                get: { failed ? .some(.notebookFailure) : nil }, set: { failed = $0 != nil }
            )) { _ in
                Button("Retry") { events.append("retry") }
            } message: { _ in Text("Check the file") }
            let mover = base.fileMover(isPresented: .constant(false), file: nil as URL?) { _ in
                events.append("moved")
            } onCancellation: {
                events.append("cancelled")
            }
            for content in [AnyView(simple), AnyView(detailed), AnyView(mover)] {
                let host = Hosted(content)
                await host.settle()
                #expect(host.texts == ["Notebook"])
                #expect(host.controller.presentedViewController == nil)
            }
            #expect(!failed && events.isEmpty)
        }

        @Test func errorWithoutCustomDescriptionUsesLocalizedTitleAndAnEmptyAlertGetsOneAction() async throws {
            let problem = NSError(domain: "Notebook", code: 3, userInfo: [NSLocalizedDescriptionKey: "Read only"])
            var shown = true
            let host = Hosted(Text("Notes").alert(isPresented: Binding(get: { shown }, set: { shown = $0 })) {
                Alert(title: Text(verbatim: Text._errorTitle(problem)))
            })
            await host.finishTransitions()
            let alert = try #require(host.controller.presentedViewController as? UIAlertController)
            #expect(alert.title == "Read only")
            #expect(alert.actions.map(\.title) == ["OK"])
            let accept = try #require(alert.actions.first)
            alert._perform(accept)
            await host.finishTransitions()
            #expect(!shown && host.controller.presentedViewController == nil)
        }

        @Test func coarseOffsetsUpdateAtDayBoundariesAndRespectZeroSign() {
            let anchor = Date(timeIntervalSinceReferenceDate: 12_000)
            let style = SystemFormatStyle.DateOffset(to: anchor, allowedFields: [.year], sign: .always(includingZero: true))
            #expect(style.discreteInput(after: anchor) == anchor.addingTimeInterval(86_400))
            #expect(style.discreteInput(before: anchor) == anchor.addingTimeInterval(-86_400))
            #expect(String(style.format(anchor).characters).hasPrefix("+"))
            #expect(String(style.format(anchor.addingTimeInterval(86_400)).characters).hasPrefix("+"))
        }
    }
}
