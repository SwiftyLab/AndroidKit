import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
/// As on iOS, a button's tap wins over a single-tap recognizer on one of its ancestors.
@MainActor @Suite struct ControlGesturePriorityTests {
    func setUp() -> (container: UIView, button: UIButton, driver: ScrollTouchDriver, taps: () -> Int, presses: () -> Int) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let container = UIView(frame: window.bounds)
        window.addSubview(container)
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 100, y: 100, width: 100, height: 44)
        container.addSubview(button)
        var taps = 0, presses = 0
        container.addGestureRecognizer(UITapGestureRecognizer { _ in taps += 1 })
        button.addAction(UIAction { _ in presses += 1 }, for: .touchUpInside)
        return (container, button, ScrollTouchDriver(window: window), { taps }, { presses })
    }

    @Test func buttonWinsOverAnAncestorsSingleTap() {
        let (_, _, d, taps, presses) = setUp()
        d.tap(CGPoint(x: 150, y: 120))
        #expect(presses() == 1)
        #expect(taps() == 0)
        // Outside the button the ancestor's recognizer still works.
        d.time += 1
        d.tap(CGPoint(x: 300, y: 500))
        #expect(taps() == 1)
        #expect(presses() == 1)
    }

    @Test func disabledButtonsLeaveTheTapToTheAncestor() {
        let (_, button, d, taps, presses) = setUp()
        button.isEnabled = false
        d.tap(CGPoint(x: 150, y: 120))
        #expect(taps() == 1)
        #expect(presses() == 0)
    }

    @Test func otherGesturesOnAncestorsStillRecognize() {
        let (container, _, d, _, presses) = setUp()
        var doubles = 0
        let double = UITapGestureRecognizer { _ in doubles += 1 }
        double.numberOfTapsRequired = 2
        container.addGestureRecognizer(double)
        d.tap(CGPoint(x: 150, y: 120))
        d.time += 0.1
        d.tap(CGPoint(x: 150, y: 120))
        #expect(doubles == 1)
        #expect(presses() == 1)
    }

    @Test func recognizersOnTheButtonItselfStillRecognize() {
        let (_, button, d, taps, _) = setUp()
        var own = 0
        button.addGestureRecognizer(UITapGestureRecognizer { _ in own += 1 })
        d.tap(CGPoint(x: 150, y: 120))
        #expect(own == 1)
        #expect(taps() == 0)
    }

    @Test func plainControlsDoNotBlockAncestors() {
        let (container, _, d, taps, _) = setUp()
        let control = UIControl(frame: CGRect(x: 0, y: 300, width: 100, height: 100))
        container.addSubview(control)
        d.tap(CGPoint(x: 50, y: 350))
        #expect(taps() == 1)
    }

    // MARK: Text input

    /// A screen like a sign-in form: a tap anywhere ends editing, and the field sits in a child view controller's
    /// view, inside a container in a scroll view.
    final class FormController: UIViewController {
        let child = UIViewController()
        let field = UITextField()
        let notes = UITextView()
        var screenTaps = 0
        override func viewDidLoad() {
            super.viewDidLoad()
            let scroll = UIScrollView(frame: view.bounds)
            view.addSubview(scroll)
            let container = UIView(frame: CGRect(x: 16, y: 100, width: 368, height: 48))
            scroll.addSubview(container)
            addChild(child)
            child.view.frame = container.bounds
            container.addSubview(child.view)
            child.didMove(toParent: self)
            let stack = UIStackView(frame: child.view.bounds)
            let prefix = UIButton(type: .custom)
            prefix.setTitle("+1", for: .normal)
            let holder = UIView()
            stack.addArrangedSubview(prefix)
            stack.addArrangedSubview(holder)
            prefix.widthAnchor.constraint(equalToConstant: 80).isActive = true
            child.view.addSubview(stack)
            stack.layoutIfNeeded()
            field.frame = holder.bounds.insetBy(dx: 16, dy: 8)
            field.keyboardType = .phonePad
            field.clearButtonMode = .whileEditing
            holder.addSubview(field)
            notes.frame = CGRect(x: 16, y: 300, width: 368, height: 80)
            scroll.addSubview(notes)
            view.addGestureRecognizer(UITapGestureRecognizer { [unowned self] _ in
                screenTaps += 1
                view.endEditing(true)
            })
        }
    }

    func form() -> (FormController, ScrollTouchDriver) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let controller = FormController()
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        return (controller, ScrollTouchDriver(window: window))
    }

    func center(of view: UIView) -> CGPoint {
        view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    }

    @Test func aTextFieldTakesTheTapFromAnAncestorsSingleTap() {
        let (form, d) = form()
        let ancestorTap = form.view.gestureRecognizers!.first!
        // As on iOS, the field doesn't veto the recognizer itself; its own tap handling wins.
        #expect(form.field.gestureRecognizerShouldBegin(ancestorTap))
        d.tap(center(of: form.field))
        #expect(form.field.isFirstResponder)
        #expect(form.screenTaps == 0)
        form.field.insertText("5551234")
        #expect(form.field.text == "5551234")
        // A tap elsewhere still reaches the ancestor, which ends editing.
        d.time += 1
        d.tap(CGPoint(x: 200, y: 600))
        #expect(form.screenTaps == 1)
        #expect(!form.field.isFirstResponder)
    }

    @Test func aDisabledTextFieldLeavesTheTapToTheAncestor() {
        let (form, d) = form()
        form.field.isEnabled = false
        d.tap(center(of: form.field))
        #expect(!form.field.isFirstResponder)
        #expect(form.screenTaps == 1)
    }

    @Test func anEditableTextViewTakesTheTapFromAnAncestorsSingleTap() {
        let (form, d) = form()
        d.tap(center(of: form.notes))
        #expect(form.notes.isFirstResponder)
        #expect(form.screenTaps == 0)
        form.notes.resignFirstResponder()
        form.notes.isEditable = false
        d.time += 1
        d.tap(center(of: form.notes))
        #expect(!form.notes.isFirstResponder)
        #expect(form.screenTaps == 1)
    }
}
}
