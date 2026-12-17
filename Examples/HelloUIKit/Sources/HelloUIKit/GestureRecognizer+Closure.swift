#if !os(Android)
import ObjectiveC
import UIKit

/// The closure-based gesture recognizers AndroidKit adds, for iOS, so the demos share their code.
extension UIGestureRecognizer {
    private final class Target: NSObject {
        let handler: (UIGestureRecognizer) -> Void
        init(_ handler: @escaping (UIGestureRecognizer) -> Void) { self.handler = handler }
        @objc func fire(_ recognizer: UIGestureRecognizer) { handler(recognizer) }
    }

    private static var targetKey: UInt8 = 0

    convenience init(_ handler: @escaping (UIGestureRecognizer) -> Void) {
        let target = Target(handler)
        self.init(target: target, action: #selector(Target.fire(_:)))
        objc_setAssociatedObject(self, &Self.targetKey, target, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}
#endif
