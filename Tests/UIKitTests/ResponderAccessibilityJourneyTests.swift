import Foundation
import Testing
import UIKit

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ResponderAccessibilityJourneyTests {
    init() { useTestFonts() }

    @Test func adjustableElementAnnouncesValueAndRestoresStoredText() {
        let element = UIAccessibilityElement()
        element.isAccessibilityElement = false
        element.isAccessibilityElementBlock = { true }
        element.accessibilityAttributedHint = NSAttributedString(string: "Change quantity")
        element.accessibilityAttributedValue = NSAttributedString(string: "None")
        #expect(element.accessibilityHint == "Change quantity")
        #expect(element.accessibilityValue == "None")
        element.accessibilityTraitsBlock = { .adjustable }
        element.accessibilityLanguageBlock = { "en-US" }
        element.accessibilityHintBlock = { "Swipe up" }
        element.accessibilityAttributedHintBlock = { NSAttributedString(string: "Swipe up") }
        element.accessibilityAttributedLabelBlock = { NSAttributedString(string: "Seats") }
        var count = 1
        element.accessibilityValueBlock = { String(count) }
        element.accessibilityAttributedValueBlock = { NSAttributedString(string: String(count)) }
        element.accessibilityIncrementBlock = { count += 1 }
        element.accessibilityDecrementBlock = { count -= 1 }
        element.accessibilityActivateBlock = { count > 0 }
        element.accessibilityMagicTapBlock = { count = 2; return true }
        element.accessibilityPerformEscapeBlock = { count = 0; return true }
        #expect(element.isAccessibilityElement && element.isAccessibilityElementBlock?() == true)
        #expect(element.accessibilityLanguage == element.accessibilityLanguageBlock?())
        #expect(element.accessibilityTraitsBlock?() == .adjustable && element.accessibilityTraits == .adjustable)
        #expect(element.accessibilityHintBlock?() == element.accessibilityHint)
        #expect(element.accessibilityAttributedHint?.string == element.accessibilityAttributedHintBlock?()?.string)
        #expect(element.accessibilityAttributedLabelBlock?()?.string == "Seats")
        #expect(element.accessibilityAttributedLabel?.string == "Seats")
        element.accessibilityIncrement()
        #expect(element.accessibilityValue == "2" && element.accessibilityValueBlock?() == "2")
        element.accessibilityDecrement()
        #expect(element.accessibilityAttributedValue?.string == "1")
        #expect(element.accessibilityAttributedValueBlock?()?.string == "1")
        #expect(element.accessibilityActivate() && element.accessibilityActivateBlock?() == true)
        #expect(element.accessibilityPerformMagicTap() && count == 2)
        #expect(element.accessibilityPerformEscape() && !element.accessibilityActivate())
        element.accessibilityIncrementBlock?()
        #expect(count == 1)
        element.accessibilityDecrementBlock?()
        #expect(count == 0)
        #expect(element.accessibilityMagicTapBlock?() == true && count == 2)
        #expect(element.accessibilityPerformEscapeBlock?() == true && count == 0)
        element.accessibilityValueBlock = nil
        element.accessibilityAttributedValueBlock = nil
        element.isAccessibilityElementBlock = nil
        #expect(element.accessibilityAttributedValue?.string == "None")
        #expect(!element.isAccessibilityElement)
    }

    @Test func groupedFormProvidesSeparateNavigationAndAutomationOrder() {
        let form = UIView()
        let header = UILabel()
        let first = UITextField()
        let last = UITextField()
        form.accessibilityElements = [first]
        #expect(form.automationElements?.count == 1)
        form.automationElements = [last, first]
        #expect(form.automationElements?.first as? UITextField === last)
        form.automationElementsBlock = { [header, first, last] }
        form.accessibilityElementsBlock = { [first, last] }
        form.accessibilityHeaderElementsBlock = { [header] }
        form.accessibilityShouldGroupAccessibilityChildrenBlock = { true }
        form.accessibilityViewIsModalBlock = { true }
        form.accessibilityElementsHiddenBlock = { false }
        form.accessibilityRespondsToUserInteractionBlock = { true }
        form.accessibilityContainerTypeBlock = { .semanticGroup }
        form.accessibilityNavigationStyleBlock = { .separate }
        form.accessibilityTextualContextBlock = { .messaging }
        #expect(form.accessibilityElementCount() == 2)
        #expect(form.accessibilityElementsBlock?()?.last as? UIView === last)
        #expect(form.automationElementsBlock?()?.count == 3 && form.automationElements?.count == 3)
        #expect(form.accessibilityHeaderElementsBlock?()?.first as? UIView === header)
        #expect(form.shouldGroupAccessibilityChildren && form.accessibilityShouldGroupAccessibilityChildrenBlock?() == true)
        #expect(form.accessibilityViewIsModal && form.accessibilityViewIsModalBlock?() == true)
        #expect(!form.accessibilityElementsHidden && form.accessibilityElementsHiddenBlock?() == false)
        #expect(form.accessibilityRespondsToUserInteraction && form.accessibilityRespondsToUserInteractionBlock?() == true)
        #expect(form.accessibilityNavigationStyle == .separate && form.accessibilityNavigationStyleBlock?() == .separate)
        #expect(form.accessibilityContainerType == .semanticGroup && form.accessibilityContainerTypeBlock?() == .semanticGroup)
        #expect(form.accessibilityTextualContext == .messaging && form.accessibilityTextualContextBlock?() == .messaging)
        form.accessibilityTextInputResponder = first
        first.accessibilityNextTextNavigationElement = last
        last.accessibilityPreviousTextNavigationElement = first
        #expect(form.accessibilityTextInputResponder as? UITextField === first)
        #expect(first.accessibilityNextTextNavigationElement as? UIView === last)
        #expect(last.accessibilityPreviousTextNavigationElement as? UIView === first)
        form.accessibilityTextInputResponderBlock = { last }
        first.accessibilityNextTextNavigationElementBlock = { header }
        last.accessibilityPreviousTextNavigationElementBlock = { header }
        #expect(form.accessibilityTextInputResponderBlock?() as? UITextField === last)
        #expect(first.accessibilityNextTextNavigationElementBlock?() as? UIView === header)
        #expect(last.accessibilityPreviousTextNavigationElementBlock?() as? UIView === header)
        #expect(form.accessibilityTextInputResponder as? UITextField === last)
        #expect(first.accessibilityNextTextNavigationElement as? UIView === header)
        #expect(last.accessibilityPreviousTextNavigationElement as? UIView === header)
        first.accessibilityNextTextNavigationElement = nil
        last.accessibilityPreviousTextNavigationElement = nil
    }

    @Test func spatialOverridesControlTouchTargets() {
        let view = UIView()
        let element = UIAccessibilityElement(accessibilityContainer: view)
        let frame = CGRect(x: 4, y: 2, width: 20, height: 10)
        element.accessibilityFrame = frame
        #expect(element.accessibilityFrame == frame)
        let path = UIBezierPath(rect: frame)
        let point = CGPoint(x: 8, y: 6)
        view.accessibilityFrame = frame
        view.accessibilityFrameBlock = { frame.offsetBy(dx: 5, dy: 0) }
        view.accessibilityActivationPointBlock = { point }
        view.accessibilityPathBlock = { path }
        view.accessibilityDirectTouchOptions = [.requiresActivation, .silentOnTouch]
        #expect(view.accessibilityFrame.minX == 9)
        #expect(view.accessibilityFrameBlock?() == view.accessibilityFrame)
        #expect(view.accessibilityActivationPointBlock?() == view.accessibilityActivationPoint)
        #expect(view.accessibilityPathBlock?() === path && view.accessibilityPath === path)
        #expect(view.accessibilityDirectTouchOptions.contains(.requiresActivation))
        #expect(!view.accessibilityZoomIn(at: point) && !view.accessibilityZoomOut(at: point))
        #expect(view.accessibilityAssistiveTechnologyFocusedIdentifiers() == nil)
        let descriptor = UIAccessibilityLocationDescriptor(name: "Handle", point: point, in: view)
        view.accessibilityDragSourceDescriptors = [descriptor, UIAccessibilityLocationDescriptor()]
        #expect(view.accessibilityDragSourceDescriptors?.first?.point == point)
        #expect(UIAccessibility.convertToScreenCoordinates(path, in: view).bounds == UIAccessibility.convertToScreenCoordinates(frame, in: view))
    }

    @Test func voiceCommandsAndRotorActions() {
        let item = UIView()
        let command = NSAttributedString(string: "Move")
        item.accessibilityAttributedUserInputLabels = [command]
        #expect(item.accessibilityUserInputLabels == ["Move"])
        #expect(item.accessibilityAttributedUserInputLabels.first?.string == "Move")
        item.accessibilityUserInputLabelsBlock = { ["Move up"] }
        item.accessibilityAttributedUserInputLabelsBlock = { [command] }
        #expect(item.accessibilityUserInputLabelsBlock?() == item.accessibilityUserInputLabels)
        #expect(item.accessibilityAttributedUserInputLabelsBlock?()?.first?.string == "Move")
        let rotor = UIAccessibilityCustomRotor()
        rotor.name = "Controls"
        #expect(rotor.attributedName.string == "Controls")
        rotor.attributedName = command
        item.accessibilityCustomRotorsBlock = { [rotor] }
        #expect(item.accessibilityCustomRotorsBlock?()?.first === rotor)
        #expect(item.accessibilityCustomRotors?.first?.name == "Move")
        let fallback = UIAccessibilityCustomAction()
        fallback.attributedName = command
        let image = UIImage()
        let selector = Selector("move:")
        let actions = [
            fallback,
            UIAccessibilityCustomAction(attributedName: command) { $0.name == "Move" },
            UIAccessibilityCustomAction(attributedName: command, image: image) { $0.image === image },
            UIAccessibilityCustomAction(attributedName: command, target: item, selector: selector),
            UIAccessibilityCustomAction(attributedName: command, image: image, target: item, selector: selector)
        ]
        item.accessibilityCustomActionsBlock = { actions }
        #expect(item.accessibilityCustomActionsBlock?()?.count == 5)
        #expect(item.accessibilityCustomActions?.map { $0.attributedName.string } == Array(repeating: "Move", count: 5))
        for action in actions[1...2] { #expect(action.actionHandler?(action) == true) }
        for action in actions[3...4] { #expect(action.target === item && action.selector == selector) }
    }
}
}
