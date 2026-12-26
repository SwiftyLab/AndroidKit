import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// When a screen's text field asks to become first responder.
enum FirstResponderRequestStage: Sendable { case didLoad, willAppear, didAppear }

/// A screen whose text field asks to become first responder at one point of its appearance.
@MainActor private final class FieldScreen: UIViewController {
    typealias When = FirstResponderRequestStage
    let when: When
    let field = UITextField()
    init(_ when: When) {
        self.when = when
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        field.frame = CGRect(x: 20, y: 200, width: 300, height: 40)
        field.borderStyle = .roundedRect
        view.addSubview(field)
        if when == .didLoad { field.becomeFirstResponder() }
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if when == .willAppear { field.becomeFirstResponder() }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if when == .didAppear { field.becomeFirstResponder() }
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct FirstResponderOnAppearTests {
    let platform = HeadlessPlatform()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))

    private func install() -> UINavigationController {
        Platforms.current = platform
        _Fonts._collection = nil
        _ = UIResponder._firstResponder?.resignFirstResponder()
        window.isHidden = false
        let nav = UINavigationController(rootViewController: UIViewController())
        window.rootViewController = nav
        window.layoutIfNeeded()
        platform.softKeyboardRequests = []
        return nav
    }

    private func settle() async throws { try await Task.sleep(nanoseconds: 700_000_000) }

    /// As on iOS, a field asked to become first responder as its pushed screen loads or appears is first
    /// responder once the screen shows, and the keyboard was asked for and not hidden after.
    @Test(arguments: [FirstResponderRequestStage.didLoad, .willAppear, .didAppear], [true, false])
    func aFieldMadeFirstResponderWhileAppearingKeepsTheKeyboard(when: FirstResponderRequestStage, animated: Bool) async throws {
        let nav = install()
        let screen = FieldScreen(when)
        nav.pushViewController(screen, animated: animated)
        try await settle()
        window.layoutIfNeeded()
        #expect(nav.topViewController === screen)
        #expect(screen.field.window != nil)
        #expect(screen.field.isFirstResponder)
        #expect(screen.field.isEditing)
        #expect(platform.softKeyboardRequests.last == true)
        _ = screen.field.resignFirstResponder()
    }

    /// Moving a first responder within its window, or into one, keeps it editing; leaving the window ends it.
    @Test func joiningAWindowKeepsTheFirstResponder() {
        _ = install()
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        host.addSubview(field)
        #expect(field.becomeFirstResponder())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        window.addSubview(host)
        #expect(field.isFirstResponder)
        let other = UIView(frame: window.bounds)
        window.addSubview(other)
        other.addSubview(host)
        #expect(field.isFirstResponder)
        let elsewhere = UIWindow(frame: window.bounds)
        elsewhere.addSubview(host)
        #expect(!field.isFirstResponder)
    }
}
}
