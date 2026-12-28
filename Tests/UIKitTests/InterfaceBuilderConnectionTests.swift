import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct InterfaceBuilderConnectionTests {
        @Test func missingArchiveFieldsHaveZeroDefaultsAndRuntimeAttributesKeepTheirNumericTypes() {
            let loader = IBDocumentLoader(owner: nil, bundle: nil)
            let coder = loader.coder(["size": CGFloat(24), "enabled": true, "opacity": Float(0.25)])
            #expect(!coder.decodeBool(forKey: "selected"))
            #expect(coder.decodeInteger(forKey: "lines") == 0)
            #expect(coder.decodeInt32(forKey: "tag") == 0)
            #expect(coder.decodeInt64(forKey: "identifier") == 0)
            #expect(coder.decodeDouble(forKey: "height") == 0)
            #expect(coder.decodeFloat(forKey: "radius") == 0)
            let height: Int = IBRuntime.keyValue(coder.decodeObject(forKey: "size"))
            let count: Double = IBRuntime.keyValue(coder.decodeObject(forKey: "enabled"))
            let alpha: CGFloat = IBRuntime.keyValue(coder.decodeObject(forKey: "opacity"))
            let fallback = loader.color(named: "MissingTintForPreview", fallback: nil)
            #expect(height == 24 && count == 1 && alpha == 0.25)
            #expect(fallback == .clear)
            let invalidOutlet: UILabel? = IBRuntime.cast(UIButton(), connection: "caption")
            #expect(invalidOutlet == nil)
        }

        private final class Source: UIViewController, @preconcurrency SelectorPerforming {
            var events: [String] = []
            var permitsTransition = false
            var senders: [AnyObject] = []

            func perform(_ selector: Selector, with object: Any?) {
                if object is UIGestureRecognizer { events.append(selector.name) }
            }
            override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool {
                if let sender { senders.append(sender as AnyObject) }
                return permitsTransition
            }
        }

        @Test func barAndGestureConnectionsRespectTheSceneGateAndApplyTheModalStyle() throws {
            let prior = UIApplication._shared
            UIApplication._shared = UIApplication()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 620))
            let source = Source()
            window.rootViewController = source
            window.makeKeyAndVisible()
            defer {
                window.isHidden = true
                window.rootViewController = nil
                UIApplication._shared = prior
            }
            let open = UITapGestureRecognizer(target: nil, action: nil)
            let button = UIBarButtonItem(title: "Browse", style: .plain, target: nil, action: nil)
            let modal = IBRuntime.presentation(style: .fullScreen, transition: .crossDissolve, animated: false)
            source.registerSegue(withIdentifier: "browse", kind: modal) { UIViewController() }
            IBRuntime.connectSegue(button, key: "browse", from: source)
            IBRuntime.connectSegue(open, key: "browse", from: source)
            source.view.addGestureRecognizer(open)
            button._fire()
            #expect(source.presentedViewController == nil)
            #expect(source.senders.first === button)
            let inspect = UITapGestureRecognizer(target: nil, action: nil)
            IBRuntime.connect(inspect, action: "inspect:", to: source, call: nil)
            IBRuntime.connect(inspect, action: "unhandled:", to: nil, call: nil)
            inspect.state = .ended
            #expect(source.events.contains("inspect:"))
            source.permitsTransition = true
            open.state = .ended
            let destination = try #require(source.presentedViewController)
            #expect(source.senders.last === open)
            #expect(destination.modalPresentationStyle == .fullScreen)
            #expect(destination.modalTransitionStyle == .crossDissolve)
            source.dismiss(animated: false)
            #expect(source.presentedViewController == nil)
        }
    }
}
