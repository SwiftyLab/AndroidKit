// Runtime tests for `@SelectorTarget` classes: dispatch by name, casting the sender, overloads, subclasses,
// unknown selectors and `responds(to:)`.
@testable import ObjectiveC
import XCTest

final class Control {}
final class Button {}
final class Gesture {}

@SelectorTarget
class Screen {
    var calls: [String] = []
    var title: String = ""
    var note: String?

    func close() { calls.append("close") }
    func tapped(_ gesture: Gesture) { calls.append("tapped") }
    func refresh(_ sender: Any?) { calls.append("refresh \(sender.map { "\(type(of: $0))" } ?? "nil")") }
    func share(_ sender: Any) { calls.append("share \(type(of: sender))") }
    func pick(_ control: Control?) { calls.append(control == nil ? "pick nil" : "pick control") }
    func move(to button: Button) { calls.append("moveTo") }
    func select(_ button: Button) { calls.append("select button") }
    func select(_ control: Control) { calls.append("select control") }
    func changed(_ sender: Control, forEvent event: Gesture?) { calls.append("changed \(event == nil)") }
    func observe(_ note: Notification) { calls.append("observe \(note.name.rawValue)") }
    func observeLegacy(_ note: NSNotification) { calls.append("legacy \(note.name.rawValue)") }
    @SelectorName("handleIntent:completion:") func handle(_ value: Int, completion: (() -> Void)? = nil) {
        calls.append("handle \(value)")
    }
    private func secret() { calls.append("secret") }
}

@SelectorTarget
class DetailScreen: Screen {
    func done() { calls.append("done") }
    override func close() { calls.append("detail close") }
}

/// No methods of its own: everything goes to the superclass.
@SelectorTarget
final class EmptyDetail: DetailScreen {}

/// A main-actor class declaring its conformance as `@preconcurrency`, as the Swift 6 language mode needs.
@MainActor @SelectorTarget
final class MainActorScreen: @preconcurrency SelectorResponding {
    var count = 0
    func bump() { count += 1 }
}

/// A superclass method named by its bare name, and a subclass overload whose alias would be the same name.
@SelectorTarget
class ReloadingScreen {
    var calls: [String] = []
    func reload() { calls.append("base reload()") }
    var reloadSelector: Selector { #Selector(reload) }
}

@SelectorTarget
class ReloadingDetail: ReloadingScreen {
    func reload(_ sender: Any?) { calls.append("detail reload(_:)") }
    func expand(_ sender: Any?) { calls.append("detail expand(_:)") }
}

protocol Shape {}
struct Square: Shape {}

/// Members `perform` can't call, which must be left out rather than break the class, and main-actor members
/// of a class that isn't.
@SelectorTarget
final class Shapes {
    var calls: [String] = []
    func draw(_ shape: some Shape) { calls.append("draw") }
    func fill(_ sender: Any?, with shape: (some Shape)?) { calls.append("fill") }
    var area: Int { get throws { 0 } }
    var volume: Int { get async { 0 } }
    @available(*, unavailable) func old() {}
    @MainActor func refresh() { calls.append("refresh") }
    @MainActor @discardableResult func update(_ value: Int) -> Int {
        calls.append("update \(value)")
        return value
    }
    @MainActor var mainTitle: String {
        get { calls.first ?? "" }
        set { calls.append("title \(newValue)") }
    }
}

/// Names given with the module-qualified attribute, as a file writes it when another module's `SelectorName` is
/// also in scope. `@SelectorTarget` must still read them after the module's rename.
@SelectorTarget
final class QualifiedNames {
    var calls: [String] = []
    @ObjectiveC.SelectorName("legacyOpen:") func open(_ value: Int) { calls.append("open \(value)") }
    @ObjectiveC.SelectorName(sameAs: "load(data:)") func _forwardLoad(_ data: Data?) { calls.append("load") }
}

final class DispatchTests: XCTestCase {
    var failures: [String] = []

    override func setUp() {
        super.setUp()
        failures = []
        SelectorDispatch.failureHandler = { [unowned self] failure in failures.append(failure.description) }
    }

    override func tearDown() {
        SelectorDispatch.failureHandler = SelectorDispatch.defaultFailureHandler
        super.tearDown()
    }

    func testDefaultReporterLeavesInstalledHandlerInPlace() {
        let failure = SelectorDispatch.Failure.unsupported("unknown action")
        SelectorDispatch.defaultFailureHandler(failure)
        XCTAssertTrue(failures.isEmpty)
        SelectorDispatch.report(failure)
        XCTAssertEqual(failures, ["ObjectiveC: unknown action"])
    }

    func testDispatchesByName() {
        let screen = Screen()
        screen.perform(#Selector(screen.close))
        screen.perform(#Selector(screen.tapped(_:)), with: Gesture())
        screen.perform(#Selector(screen.move(to:)), with: Button())
        screen.perform(Selector("handleIntent:completion:"), with: 7)
        screen.perform(Selector("secret"))
        XCTAssertEqual(screen.calls, ["close", "tapped", "moveTo", "handle 7", "secret"])
        XCTAssertEqual(failures, [])
    }

    func testBareNamesReachTheOnlyMethodWithThatBaseName() {
        let screen = Screen()
        screen.perform(#Selector(screen.tapped), with: Gesture())
        screen.perform(Selector("move"), with: Button())
        XCTAssertEqual(screen.calls, ["tapped", "moveTo"])
    }

    func testCastsTheSender() {
        let screen = Screen()
        screen.perform(Selector("refresh:"), with: Button())
        screen.perform(Selector("refresh:"), with: nil)
        screen.perform(Selector("share:"), with: Button())
        screen.perform(Selector("pick:"), with: Control())
        screen.perform(Selector("pick:"), with: nil)
        screen.perform(Selector("changed:forEvent:"), with: Control())
        XCTAssertEqual(screen.calls, [
            "refresh Button", "refresh nil", "share Button", "pick control", "pick nil", "changed true",
        ])
        XCTAssertEqual(failures, [])
    }

    func testMismatchedSendersAreReportedNotCalled() {
        let screen = Screen()
        screen.perform(Selector("tapped:"), with: Button())
        screen.perform(Selector("tapped:"), with: nil)
        screen.perform(Selector("pick:"), with: Button())
        XCTAssertEqual(screen.calls, [])
        XCTAssertEqual(failures.count, 3)
        XCTAssertTrue(failures[0].contains("tapped:"), failures[0])
        XCTAssertTrue(failures[0].contains("Button"), failures[0])
    }

    func testOverloadsBySenderType() {
        let screen = Screen()
        screen.perform(Selector("select:"), with: Button())
        screen.perform(Selector("select:"), with: Control())
        screen.perform(Selector("select:"), with: Gesture())
        XCTAssertEqual(screen.calls, ["select button", "select control"])
        XCTAssertEqual(failures.count, 1)
    }

    func testNotificationsConvertForEitherParameterType() {
        let screen = Screen()
        let name = Notification.Name("ObjectiveCTests.converted")
        screen.perform(Selector("observe:"), with: Notification(name: name))
        screen.perform(Selector("observe:"), with: NSNotification(name: name, object: nil))
        screen.perform(Selector("observeLegacy:"), with: Notification(name: name))
        XCTAssertEqual(screen.calls, ["observe \(name.rawValue)", "observe \(name.rawValue)", "legacy \(name.rawValue)"])
    }

    func testSetters() {
        let screen = Screen()
        screen.perform(#Selector(setter: screen.title), with: "Hello")
        screen.perform(#Selector(setter: screen.note), with: "Note")
        XCTAssertEqual(screen.title, "Hello")
        XCTAssertEqual(screen.note, "Note")
        screen.perform(Selector("setNote:"), with: nil)
        XCTAssertNil(screen.note)
        screen.perform(Selector("setTitle:"), with: 3)
        XCTAssertEqual(screen.title, "Hello")
        XCTAssertEqual(failures.count, 1)
    }

    func testUnknownSelectorsAreReported() {
        let screen = Screen()
        screen.perform(Selector("missing:"), with: nil)
        XCTAssertEqual(failures, ["ObjectiveC: Screen doesn't respond to missing:"])
    }

    func testSubclassesOverrideAndChain() {
        let detail = DetailScreen()
        detail.perform(Selector("done"))
        detail.perform(Selector("close"))
        detail.perform(Selector("tapped:"), with: Gesture())
        detail.perform(Selector("missing"))
        XCTAssertEqual(detail.calls, ["done", "detail close", "tapped"])
        XCTAssertEqual(failures, ["ObjectiveC: DetailScreen doesn't respond to missing"])

        let empty = EmptyDetail()
        let performer: SelectorPerforming = empty
        performer.perform(Selector("done"), with: nil)
        performer.perform(Selector("close"), with: nil)
        XCTAssertEqual(empty.calls, ["done", "detail close"])
    }

    func testSubclassAliasesDontShadowTheSuperclass() {
        let detail = ReloadingDetail()
        // The superclass's own "reload" still reaches reload(); the subclass's method has "reload:".
        detail.perform(detail.reloadSelector, with: nil)
        detail.perform(Selector("reload:"), with: nil)
        // An alias the superclass doesn't have still works.
        detail.perform(Selector("expand"), with: nil)
        XCTAssertEqual(detail.calls, ["base reload()", "detail reload(_:)", "detail expand(_:)"])
        XCTAssertTrue(detail.responds(to: Selector("reload")))
        XCTAssertTrue(detail.responds(to: Selector("expand")))
        XCTAssertEqual(failures, [])
    }

    func testUncallableMembersAreLeftOut() {
        let shapes = Shapes()
        for name in ["draw:", "fill:with:", "area", "volume", "old"] {
            XCTAssertFalse(shapes.responds(to: Selector(name)), name)
        }
        shapes.perform(Selector("draw:"), with: Square())
        XCTAssertEqual(shapes.calls, [])
        XCTAssertEqual(failures.count, 1)
    }

    func testMainActorMembersOfANonisolatedClass() {
        // XCTest runs tests on the main thread.
        let shapes = Shapes()
        shapes.perform(Selector("refresh"))
        shapes.perform(Selector("update:"), with: 4)
        shapes.perform(Selector("setMainTitle:"), with: "new")
        shapes.perform(Selector("mainTitle"))
        XCTAssertEqual(shapes.calls, ["refresh", "update 4", "title new"])
        XCTAssertEqual(failures, [])
    }

    func testRespondsTo() {
        let detail = DetailScreen()
        XCTAssertTrue(detail.responds(to: #Selector(detail.done)))
        XCTAssertTrue(detail.responds(to: #Selector(detail.tapped(_:))))
        XCTAssertTrue(detail.responds(to: #Selector(getter: \Screen.title)))
        XCTAssertTrue(detail.responds(to: Selector("setTitle:")))
        XCTAssertFalse(detail.responds(to: Selector("missing")))
        XCTAssertFalse(Screen().responds(to: Selector("done")))
        XCTAssertTrue(selectorTarget(detail, responds: Selector("done")))
        XCTAssertFalse(selectorTarget(Button(), responds: Selector("done")))
    }

    func testMainActorClasses() {
        // XCTest runs tests on the main thread.
        MainActor.assumeIsolated {
            let screen = MainActorScreen()
            screen.perform(#Selector(screen.bump))
            (screen as SelectorPerforming).perform(Selector("bump"), with: nil)
            XCTAssertEqual(screen.count, 2)
            XCTAssertTrue(screen.responds(to: Selector("bump")))
        }
    }

    func testModuleQualifiedSelectorNames() {
        let target = QualifiedNames()
        XCTAssertTrue(target.responds(to: Selector("legacyOpen:")))
        XCTAssertTrue(target.responds(to: Selector("loadWithData:")))
        target.perform(Selector("legacyOpen:"), with: 3)
        target.perform(Selector("loadWithData:"), with: nil)
        XCTAssertEqual(target.calls, ["open 3", "load"])
        XCTAssertEqual(failures, [])
    }
}
