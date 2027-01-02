// Stand-ins for `#selector` and `@objc` target-action. Android has no Objective-C runtime, so the compiler can't
// make selectors or look methods up by name: `#Selector(...)` names a method the way `#selector` does, and
// `@SelectorTarget` writes the class's `perform(_:with:)`, which every API taking a `Selector` calls.
@_exported import UIKitFoundationShims

/// The selector of a method: `#Selector(handleTap(_:))` is `Selector("handleTap:")`, as `#selector` would
/// name it on iOS. The reference is type-checked, so a typo or a missing method is a compile error.
///
/// Accepts the references `#selector` does: `close`, `self.close`, `Self.handleTap(_:)`,
/// `MyType.update(with:)`, and `as` coercions that pick an overload. A bare name (no labels) gives only the base
/// name, which `@SelectorTarget` classes also accept when one method has that base name; write the labels
/// when you compare selectors.
///
/// Differs from iOS: the name doesn't know whether the method throws, so it never has "AndReturnError:" or
/// "error:" added.
@freestanding(expression)
public macro Selector<T>(_ method: T) -> Selector = #externalMacro(module: "ObjectiveCMacros", type: "SelectorMacro")

/// The selector of a property's getter, which has the property's name. For an instance property named through
/// its type, use a key path: `#Selector(getter: \MyCell.contentView)`.
@freestanding(expression)
public macro Selector<T>(getter property: T) -> Selector = #externalMacro(module: "ObjectiveCMacros", type: "SelectorMacro")

/// The selector of a property's setter: `#Selector(setter: title)` is `Selector("setTitle:")`.
@freestanding(expression)
public macro Selector<T>(setter property: T) -> Selector = #externalMacro(module: "ObjectiveCMacros", type: "SelectorMacro")

/// The key-value coding name of a property, standing in for `#keyPath`, which needs the ObjC runtime:
/// `#KeyPath(\CALayer.opacity)` is "opacity", as `#keyPath(CALayer.opacity)` is on iOS, and
/// `#KeyPath(\UIView.layer.cornerRadius)` is "layer.cornerRadius". Write the iOS argument as a key path with its
/// root type; it's type-checked, so a typo is a compile error.
@freestanding(expression)
public macro KeyPath<Root, Value>(_ keyPath: Swift.KeyPath<Root, Value>) -> String = #externalMacro(module: "ObjectiveCMacros", type: "KeyPathMacro")

/// Makes a class a selector target: writes `perform(_:with:)` and `responds(to:)` from the instance methods and
/// properties declared in its body, and adopts `SelectorPerforming` and `SelectorResponding`. Replace
/// `@objc` on the methods with nothing (and `@objc(name:)` with `@SelectorName("name:")`).
///
/// A method can be performed when it takes nothing, or takes the sender first and nothing else that needs a
/// value (later parameters must be optional or have defaults; they get nil or their default). The sender is
/// cast to the first parameter's type; when it doesn't fit (a non-optional parameter and a nil or other sender)
/// the method isn't called and `SelectorDispatch.failureHandler` hears of it. A setter (`setTitle:`) assigns the
/// sender the same way.
///
/// Left out, as `perform` can't call them: generic, `async`, `throws`, static and unavailable methods; methods
/// whose first parameter is variadic, `inout` or of a `some` type, or with a later parameter that's neither
/// optional nor defaulted; and properties without a type annotation (`var count = 0`), static ones, and those
/// with a `get async` or `get throws`. Such a method gets a warning when it has `@SelectorName` (or
/// `@objc(...)`); otherwise its selector is only reported as unrecognized when it arrives. A member marked
/// `@MainActor` in a class that isn't is called through `MainActor.assumeIsolated`, which stops the app if
/// its selector arrives off the main thread.
///
/// Names come from the Swift spelling, as `#Selector` gives them. An override of a method UIKit declares in
/// Objective-C gets the Swift name too: `touchesBegan(_:with:)` answers "touchesBegan:with:", not iOS's
/// "touchesBegan:withEvent:". Add `@SelectorName("touchesBegan:withEvent:")` when the iOS name has to reach
/// it, such as a selector written as a string.
///
/// When the superclass is a selector target too, the members override its own and pass on selectors they don't
/// know. A bare method name (see `#Selector`) reaches a subclass's method only when the superclass doesn't
/// answer to it. In a root class, unknown selectors go to `SelectorDispatch.failureHandler`.
///
/// Only declarations in the class's body are found: move methods from extensions into it, or give the
/// extension's methods closures instead.
@attached(member, conformances: SelectorPerforming, SelectorResponding, names: named(perform), named(responds))
@attached(extension, conformances: SelectorPerforming, SelectorResponding)
public macro SelectorTarget() = #externalMacro(module: "ObjectiveCMacros", type: "SelectorTargetMacro")

/// `@SelectorTarget` for a main-actor class in the Swift 6 language mode: with `preconcurrency: true` the class
/// adopts `SelectorPerforming` and `SelectorResponding` as `@preconcurrency`, as naming
/// `@preconcurrency SelectorResponding` in its inheritance clause does. Code shared with iOS uses this form, since
/// iOS has no `SelectorResponding` to name.
@attached(member, conformances: SelectorPerforming, SelectorResponding, names: named(perform), named(responds))
@attached(extension, conformances: SelectorPerforming, SelectorResponding)
public macro SelectorTarget(preconcurrency: Bool) = #externalMacro(module: "ObjectiveCMacros", type: "SelectorTargetMacro")

/// Gives a method of a `@SelectorTarget` class the selector name `name`, as `@objc(name)` did on iOS. It adds
/// nothing by itself.
@attached(peer)
public macro SelectorName(_ name: String) = #externalMacro(module: "ObjectiveCMacros", type: "SelectorNameMacro")

/// Gives a method of a `@SelectorTarget` class the selector that the method with the full Swift name
/// `swiftName` (such as "load(data:)") would have: "loadWithData:". For a method that forwards to one declared
/// in an extension, which `@SelectorTarget` can't see. It adds nothing by itself.
@attached(peer)
public macro SelectorName(sameAs swiftName: String) = #externalMacro(module: "ObjectiveCMacros", type: "SelectorNameMacro")

extension SelectorPerforming {
    /// Performs `selector` without a sender.
    ///
    /// Differs from iOS, where it returns `Unmanaged<AnyObject>!`: it returns nothing, since `perform(_:with:)`
    /// can't pass a result back. `_ = target.perform(selector)` compiles either way; code that reads the result
    /// doesn't compile, rather than getting a nil it would crash on.
    public func perform(_ selector: Selector) { perform(selector, with: nil) }
}

/// Whether `object` handles `selector`: true for `SelectorResponding` objects that say so, and for other
/// `SelectorPerforming` ones (which can't tell), false otherwise.
public func selectorTarget(_ object: Any?, responds selector: Selector) -> Bool {
    if let responding = object as? SelectorResponding { return responding.responds(to: selector) }
    return object is SelectorPerforming
}
