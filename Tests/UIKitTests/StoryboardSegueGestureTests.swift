import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct StoryboardSegueGestureTests {
        @Test func replacingAStoryboardKeepsExistingFactoriesIndependentAndHonorsNewCreators() {
            let previous = Platforms.current
            Platforms.current = HeadlessPlatform()
            let name = "Archive-\(UUID().uuidString)"
            defer {
                UIStoryboard.unregister(name: name, bundle: Bundle.main)
                Platforms.current = previous
            }
            func register(_ title: String) {
                UIStoryboard.register(name: name, bundle: Bundle.main, initialViewControllerIdentifier: "preview") { board in
                    board.viewController("preview") {
                        let preview = UIViewController()
                        preview.title = title
                        return preview
                    }
                }
            }
            register("Original")
            let original = UIStoryboard(name: name, bundle: Bundle.main)
            register("Revised")
            let revised = UIStoryboard(name: name, bundle: Bundle.main)
            let fallback: UIViewController = revised.instantiateViewController(identifier: "preview", creator: { _ in nil })
            #expect(fallback.title == "Revised" && fallback.storyboard === revised)
            #expect(original.instantiateInitialViewController()?.title == "Original")
            let injected: UIViewController = revised.instantiateViewController(identifier: "preview", creator: { coder in
                let controller = UIViewController(coder: coder)
                controller?.title = "Injected"
                return controller
            })
            #expect(injected.title == "Injected" && injected.storyboard === revised)
            #expect(injected !== fallback)
        }

        @Test func aGestureLinkedToACustomSegueWaitsForThePanToEnd() throws {
            let name = "Pan-\(UUID().uuidString)"
            var destinations: [UIViewController] = []
            UIStoryboard.register(name: name, initialViewControllerIdentifier: "start") { board in
                board.viewController("start") { UIViewController() }
                board.viewController("end") { UIViewController() }
                board.segue("advance", from: "start", to: "end", kind: .custom { destinations.append($0.destination) })
            }
            defer { UIStoryboard.unregister(name: name) }
            let storyboard = UIStoryboard(name: name, bundle: nil)
            let source = try #require(storyboard.instantiateInitialViewController())
            let pan = UIPanGestureRecognizer()
            source.view.addGestureRecognizer(pan)
            IBRuntime.connectSegue(pan, key: "advance", from: source)
            let event = UIEvent()
            pan.touchesBegan([], with: event)
            #expect(pan.translation(in: source.view) == .zero)
            pan.state = .began
            pan.state = .changed
            #expect(destinations.isEmpty)
            pan.state = .ended
            #expect(destinations.count == 1 && destinations.first?.storyboard === storyboard)
        }

        @Test func anIncompleteTapAndHoldExpiresAndBecomesReadyForAnotherAttempt() async throws {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
            let recognizer = UILongPressGestureRecognizer()
            recognizer.numberOfTapsRequired = 1
            view.addGestureRecognizer(recognizer)
            let touch = UITouch()
            touch.view = view
            touch._location = CGPoint(x: 40, y: 40)
            let event = UIEvent()
            touch.phase = .began
            recognizer._deliver([touch], event: event)
            touch.phase = .ended
            recognizer._deliver([touch], event: event)
            recognizer._touchesFinished()
            #expect(recognizer._isAwaitingMoreTouches && recognizer._blocksDependents)
            let deadline = Date().addingTimeInterval(10)
            while recognizer._blocksDependents && Date() < deadline {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            #expect(!recognizer._isAwaitingMoreTouches && !recognizer._blocksDependents)
            #expect(recognizer.state == .possible && recognizer.numberOfTouches == 0)
        }

        @Test func aDetachedSplitDelegateStopsRecognizingPansWhenTheContainerIsReleased() {
            let recognizer = UIPanGestureRecognizer()
            let delegate = _SplitGestureDelegate()
            var container: UISplitViewController? = UISplitViewController(style: .doubleColumn)
            delegate.owner = container
            recognizer.delegate = delegate
            #expect(!delegate.gestureRecognizerShouldBegin(recognizer))
            container = nil
            #expect(delegate.owner == nil)
            #expect(!delegate.gestureRecognizerShouldBegin(recognizer))
        }
    }
}
