import Foundation
import Testing
import UIKit

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ResponderChainJourneyTests {
    init() { useTestFonts() }

    final class Receiver: UIView {
        var received: [String] = []
        override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent?) { received.append("changed") }
        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { received.append("cancelled") }
        override func motionBegan(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
            if motion == .motionShake { received.append("shake") }
        }
        override func motionCancelled(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { received.append("cancel") }
        override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { received.append("end") }
        override func remoteControlReceived(with event: UIEvent?) { received.append("remote") }
    }

    @Test func intermediateViewForwardsPressMotionAndMediaEvents() {
        let parent = Receiver()
        let container = UIView()
        let leaf = UIView()
        parent.addSubview(container)
        container.addSubview(leaf)
        leaf.pressesChanged([], with: nil)
        leaf.pressesCancelled([], with: nil)
        leaf.motionBegan(.motionShake, with: nil)
        leaf.motionCancelled(.motionShake, with: nil)
        leaf.motionBegan(.motionShake, with: nil)
        leaf.motionEnded(.motionShake, with: nil)
        leaf.remoteControlReceived(with: nil)
        leaf.touchesEstimatedPropertiesUpdated([])
        #expect(parent.received == ["changed", "cancelled", "shake", "cancel", "shake", "end", "remote"])
        container.removeFromSuperview()
        leaf.remoteControlReceived(with: nil)
        #expect(parent.received.count == 7)
    }

    @Test func nonEditingResponderDoesNotOfferOrPerformEditCommands() {
        let target = UIResponder()
        let activity = NSUserActivity(activityType: "example.read")
        target.prepareForInterfaceBuilder()
        target.restoreUserActivityState(activity)
        #expect(!target.canBecomeFirstResponder && !target.becomeFirstResponder())
        #expect(target.textInputContextIdentifier == nil && target.editingInteractionConfiguration == .default)
        let commands: [(String, (Any?) -> Void)] = [
            ("cut:", target.cut), ("copy:", target.copy), ("paste:", target.paste(_:)),
            ("select:", target.select), ("selectAll:", target.selectAll), ("delete:", target.delete),
            ("toggleBoldface:", target.toggleBoldface), ("toggleItalics:", target.toggleItalics),
            ("toggleUnderline:", target.toggleUnderline), ("increaseSize:", target.increaseSize),
            ("decreaseSize:", target.decreaseSize), ("alignLeft:", target.alignLeft),
            ("alignCenter:", target.alignCenter), ("alignRight:", target.alignRight),
            ("alignJustified:", target.alignJustified)
        ]
        for (name, apply) in commands {
            #expect(!target.canPerformAction(Selector(name), withSender: nil))
            apply(nil)
        }
        var converted = false
        target.updateTextAttributes { attributes in
            converted = true
            return attributes
        }
        let deferred = UIDeferredMenuElement { finish in finish([]) }
        #expect(target.provider(for: deferred) == nil)
        #expect(!target.canPaste([]))
        target.paste(itemProviders: [])
        target.updateUserActivityState(activity)
        #expect(!converted && !target.isFirstResponder && target.userActivity == nil)
    }

    @Test func controlsHonorExplicitAccessibilityOverrides() {
        let controls: [UIView] = [UIActivityIndicatorView(style: .medium), UIProgressView(progressViewStyle: .default),
                                  UISegmentedControl(items: ["One", "Two"]), UIStepper(), UIDatePicker()]
        for control in controls {
            let initial = control.isAccessibilityElement
            control.isAccessibilityElement = !initial
            #expect(control.isAccessibilityElement != initial)
            control.isAccessibilityElement = initial
            #expect(control.isAccessibilityElement == initial)
        }
    }
}
}
