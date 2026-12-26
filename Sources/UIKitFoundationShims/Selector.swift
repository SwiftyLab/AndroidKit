// Foundation API that UIKit's interface mentions but swift-corelibs-foundation lacks on Android.
// Placeholders for most of it are generated (Generated/Placeholders.swift); this file is hand-written.
@_exported import Foundation

/// A method name, as in ObjC. Android has no ObjC runtime, so `#selector(...)` doesn't compile there and
/// nothing can look a method up by name: target-action APIs taking a Selector only work when the target
/// adopts `SelectorPerforming`. Prefer the closure-based APIs (`UIAction`, `addAction(_:for:)`).
public struct Selector: Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let name: String
    public init(_ name: String) { self.name = name }
    public init(stringLiteral value: String) { name = value }
    public var description: String { name }
}

public func NSSelectorFromString(_ name: String) -> Selector { Selector(name) }
public func NSStringFromSelector(_ selector: Selector) -> String { selector.name }

/// A target that can run a selector, standing in for ObjC's dynamic dispatch:
///
///     extension MyViewController: SelectorPerforming {
///         func perform(_ selector: Selector, with sender: Any?) {
///             if selector == "handleTap:" { handleTap(sender) }
///         }
///     }
public protocol SelectorPerforming: AnyObject {
    func perform(_ selector: Selector, with sender: Any?)
}

/// A selector target that can say which selectors it handles. `@SelectorTarget` classes adopt it, and
/// `responds(to:)` on any `NSObject` asks it. (Declared here, below ObjectiveC, so UIKit can ask too.)
public protocol SelectorResponding: SelectorPerforming {
    /// Whether `perform(_:with:)` handles `selector`.
    func responds(to selector: Selector) -> Bool
}
