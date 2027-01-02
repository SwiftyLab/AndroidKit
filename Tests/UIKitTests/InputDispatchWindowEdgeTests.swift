import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

private final class EventDestination: UIWindow {
    var deliveries: [UIEvent] = []
    override func sendEvent(_ event: UIEvent) { deliveries.append(event) }
}

private final class TouchlessEvent: UIEvent {
    override var allTouches: Set<UITouch>? { nil }
}

private final class RecognizedPress: UIPress {
    var recipients: [UIGestureRecognizer] = []
    override var gestureRecognizers: [UIGestureRecognizer]? { recipients }
}

@MainActor private final class PressGate: NSObject, UIGestureRecognizerDelegate {
    var received: [UIPress] = []
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
        received.append(press)
        return press.key?.keyCode != .keyboardErrorUndefined
    }
}

extension SharedStateTests {
    @MainActor @Suite struct InputDispatchWindowEdgeTests {
        @Test func eachParticipatingWindowGetsOneCopyAndDetachedTouchesAreIgnored() {
            let app = UIApplication()
            let a = EventDestination(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            let b = EventDestination(frame: a.frame)
            let panel = UIView(frame: a.bounds)
            a.addSubview(panel)
            let event = UIEvent()
            let touches = (0..<4).map { UITouch(id: $0) }
            event._touches = touches
            touches[0].window = a
            touches[0].view = panel
            touches[1].window = a
            touches[2].window = b
            touches[2].view = b
            #expect(event.touches(for: panel) == [touches[0]])
            #expect(event.touches(for: a) == [touches[0], touches[1]])
            app.sendEvent(TouchlessEvent())
            app.beginIgnoringInteractionEvents()
            app.sendEvent(event)
            app.endIgnoringInteractionEvents()
            #expect(a.deliveries.isEmpty && b.deliveries.isEmpty)
            app.sendEvent(event)
            #expect(a.deliveries.count == 1 && a.deliveries.first === event)
            #expect(b.deliveries.count == 1 && b.deliveries.first === event)
        }

        @Test func hardwarePressFilteringSeparatesUnknownCodesFromAssignedRecognizers() {
            let key = UIKey(PlatformKey(code: 99_000, isDown: true, characters: "?", modifiers: 1, timestamp: 4))
            #expect(key.keyCode == .keyboardErrorUndefined && key.characters == "?")
            let unknown = UIPress(phase: .began, type: .select, timestamp: 4, key: key, responder: nil, window: nil)
            let known = UIKey(PlatformKey(code: 29, isDown: true, characters: "a", modifiers: 0, timestamp: 5))
            let press = RecognizedPress(phase: .began, type: .select, timestamp: 5, key: known, responder: nil, window: nil)
            let tap = UITapGestureRecognizer()
            tap.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
            let gate = PressGate()
            tap.delegate = gate
            #expect(!tap._shouldReceive(unknown))
            #expect(tap._shouldReceive(press))
            #expect(gate.received == [unknown, press])
            press.recipients = [tap]
            let event = UIPressesEvent()
            event._presses = [unknown, press]
            #expect(event.presses(for: tap) == [press])
            #expect(event.presses(for: UIPanGestureRecognizer()).isEmpty)
        }

        @Test func multidirectionalSwipeTakesTheLargestAllowedDisplacement() {
            let source = UIView()
            let swipe = UISwipeGestureRecognizer()
            swipe.direction = [.right, .left, .down]
            source.addGestureRecognizer(swipe)
            let touch = UITouch()
            let event = UIEvent()
            event._touches = [touch]
            swipe._touches = [touch]
            touch._location = CGPoint(x: 75, y: 40)
            swipe.touchesBegan([touch], with: event)
            touch.phase = .moved
            event.timestamp = 0.12
            touch._location = CGPoint(x: 12, y: 45)
            swipe.touchesMoved([touch], with: event)
            #expect(swipe.state == .recognized)
        }

        @Test func activeScenesAndTheirActivationRequestsRespectSessionAndOptionIdentity() {
            let app = UIApplication()
            let first = UISceneSession()
            let second = UISceneSession()
            app._scenes = [UIWindowScene(session: first, connectionOptions: .init()),
                           UIWindowScene(session: second, connectionOptions: .init())]
            #expect(app.openSessions == [first, second])
            let options = UIScene.ActivationRequestOptions()
            let a = UISceneSessionActivationRequest(session: first, options: options)
            let b = UISceneSessionActivationRequest(session: first, options: options)
            let c = UISceneSessionActivationRequest(session: first, options: .init())
            #expect(Set([a, b, c]).count == 2)
            app._scenes.removeFirst()
            #expect(app.openSessions == [second])
        }

        @Test func unknownContentSizeCategoriesSortBelowSupportedCategories() {
            let unknown = UIContentSizeCategory(rawValue: "custom.small")
            let other = UIContentSizeCategory(rawValue: "custom.large")
            #expect(!unknown.isAccessibilityCategory)
            #expect(unknown <= other && other >= unknown)
            #expect(!(unknown > other) && !(other < unknown))
            #expect(unknown < .extraSmall && .extraSmall > unknown)
            #expect(unknown <= .large && .large >= unknown)
        }
    }
}

private final class DeferredTap: UITapGestureRecognizer {
    weak var preferred: UIGestureRecognizer?
    var resets = 0

    override func shouldRequireFailure(of otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer === preferred
    }

    override func reset() {
        resets += 1
        super.reset()
    }
}

extension SharedStateTests.InputDispatchWindowEdgeTests {
    @Test func recognizersOnDifferentFingersRemainIndependentUntilTheyShareATouch() {
        let primary = UITapGestureRecognizer()
        let lower = UITapGestureRecognizer()
        lower.require(toFail: primary)
        let a = UITouch(id: 1)
        let b = UITouch(id: 2)
        primary._touches = [a]
        lower._touches = [b]
        primary.state = .ended
        #expect(lower.state == .possible && lower.numberOfTouches == 1)
        primary._touchesFinished()
        primary._touches = [b]
        primary.state = .ended
        #expect(lower.state == .failed)
        b.phase = .cancelled
        lower._touchesFinished()
        #expect(lower.state == .possible && lower.numberOfTouches == 0)
    }

    @Test func aDynamicFailureRequirementDefersRecognitionThenResetsAnEndedTouch() {
        let touch = UITouch()
        let primary = UITapGestureRecognizer()
        let secondary = DeferredTap()
        var activations = 0
        secondary.addTarget { _ in activations += 1 }
        primary._touches = [touch]
        secondary._touches = [touch]
        secondary.preferred = primary
        touch._gestureRecognizers = [primary, secondary]
        touch.phase = .ended
        secondary.state = .ended
        #expect(secondary.state == .possible && activations == 0)
        // End delivery to the second recognizer before the primary resolves.
        touch._gestureRecognizers = [primary]
        primary.state = .ended
        #expect(secondary.resets == 1 && secondary.numberOfTouches == 0)
        #expect(activations == 0)
        let next = UITouch()
        secondary._touches = [next]
        secondary.state = .ended
        #expect(activations == 1)
    }

    @Test func multiTouchTapWaitsForEveryFingerAndRetainsItsIntermediateTap() {
        let recognizer = UITapGestureRecognizer()
        recognizer.numberOfTouchesRequired = 2
        recognizer.numberOfTapsRequired = 2
        let event = UIEvent()
        var taps = 0
        recognizer.addTarget { _ in taps += 1 }
        for index in 0..<2 {
            let a = UITouch(id: 10 + index)
            let b = UITouch(id: 20 + index)
            recognizer._touches = [a, b]
            event._touches = [a, b]
            recognizer.touchesBegan([a, b], with: event)
            a.phase = .ended
            recognizer.touchesEnded([a], with: event)
            #expect(taps == 0)
            b.phase = .ended
            recognizer.touchesEnded([b], with: event)
            recognizer._touchesFinished()
            #expect(recognizer._blocksDependents == (index == 0))
        }
        #expect(taps == 1)
    }
}
