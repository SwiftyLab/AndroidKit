// Foundation's `#bundle` macro and `AutoreleasingUnsafeMutablePointer`, which Android's Foundation and standard
// library don't have.
import Foundation

/// The bundle that holds this module's resources, for `String(localized:bundle:)`, `NSLocalizedString`,
/// `UIImage(named:in:with:)` and SwiftUI's `Image(_:bundle:)`: `Bundle.module` in a SwiftPM target with
/// resources, otherwise `Bundle.main`.
///
/// Differs from iOS: without a SwiftPM resource bundle it's always `Bundle.main`, where the app's resources go
/// on Android (an app is one library, so every module's resources share it; see
/// docs/frameworks/README.md, "Bundle and resources"). iOS would find a framework's own bundle there, and stop the
/// build in a SwiftPM target that has no resources.
@freestanding(expression)
public macro bundle() -> Bundle = #externalMacro(module: "UIKitFoundationShimsMacros", type: "BundleMacro")

/// A pointer to an object reference that the callee may replace, which iOS's APIs use for out-parameters such as
/// `NSAttributedString(data:options:documentAttributes:)`'s. Android has no Objective-C runtime and so no
/// autorelease pool, so this is a plain pointer: code that declares or implements such a parameter compiles, and
/// `pointee` reads and writes what it points to.
///
/// Differs from iOS: `&variable` doesn't convert to it (the compiler does that only for its own type). Pass nil,
/// or make one from an `UnsafeMutablePointer`, as in `withUnsafeMutablePointer(to: &value) { .init($0) }`.
public struct AutoreleasingUnsafeMutablePointer<Pointee>: Hashable {
    /// The pointer this wraps.
    public let _rawValue: UnsafeMutablePointer<Pointee>

    public init(_ from: UnsafeMutablePointer<Pointee>) { _rawValue = from }

    public init?(_ from: UnsafeMutablePointer<Pointee>?) {
        guard let from else { return nil }
        _rawValue = from
    }

    /// The value pointed to. Setting it doesn't need `mutating`, as on iOS.
    public var pointee: Pointee {
        get { _rawValue.pointee }
        nonmutating set { _rawValue.pointee = newValue }
    }

    /// The value `i` places from this one.
    public subscript(i: Int) -> Pointee { _rawValue[i] }
}
