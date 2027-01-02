// What generated stubs call. A stub is UIKit API that exists so code compiles, but isn't implemented on
// Android yet: calling it stops the app with the member's name, so the gap is obvious.

@inline(never)
func _unimplemented(_ symbol: StaticString, file: StaticString = #fileID, line: UInt = #line) -> Never {
    fatalError("UIKit: \(symbol) is not implemented on Android", file: file, line: line)
}

/// The default of an optional protocol requirement that returns a value nobody can make up (a `Bool`,
/// a count, a configuration). iOS asks `respondsToSelector:` before calling those; UIKit here calls them
/// through `_OptionalRequirement.probe`, and this default tells the probe the conformer lacks it.
/// Called outside a probe, it stops the app.
@inline(never)
func _optionalRequirementDefault<T>(_ symbol: StaticString, file: StaticString = #fileID, line: UInt = #line) -> T {
    guard _OptionalRequirement.probing else {
        fatalError("UIKit: optional requirement \(symbol) has no default on Android; implement it in your conforming type",
                   file: file, line: line)
    }
    _OptionalRequirement.missing = true
    // The probe throws the result away. All-zero bits are a valid value for plain data and a null
    // reference for classes, which ARC ignores.
    precondition(_isPOD(T.self) || T.self is AnyObject.Type, "UIKit: can't probe \(symbol)")
    let p = UnsafeMutableRawPointer.allocate(byteCount: max(MemoryLayout<T>.size, 1), alignment: MemoryLayout<T>.alignment)
    defer { p.deallocate() }
    p.initializeMemory(as: UInt8.self, repeating: 0, count: max(MemoryLayout<T>.size, 1))
    return p.load(as: T.self)
}

/// The default of an optional requirement that returns nothing but that UIKit must tell apart from an
/// implementation, because iOS calls something else when the conformer lacks it. Inside
/// `_OptionalRequirement.probe` it marks the requirement missing; outside one it does nothing.
@inline(never)
func _optionalRequirementSkipped() {
    if _OptionalRequirement.probing { _OptionalRequirement.missing = true }
}

/// Calls an optional protocol requirement only if the conformer implements it, like iOS's
/// `respondsToSelector:` check: `_OptionalRequirement.probe { delegate.foo() }` is nil when it doesn't.
public enum _OptionalRequirement {
    /// Per thread, as TextKit asks its delegates on whichever thread lays out.
    static var probing: Bool {
        get { _ThreadState.current.isProbing }
        set { _ThreadState.current.isProbing = newValue }
    }
    static var missing: Bool {
        get { _ThreadState.current.isMissing }
        set { _ThreadState.current.isMissing = newValue }
    }

    public static func probe<R>(_ call: () throws -> R) rethrows -> R? {
        let state = _ThreadState.current
        let wasProbing = state.isProbing, wasMissing = state.isMissing
        state.isProbing = true
        state.isMissing = false
        defer { state.isProbing = wasProbing; state.isMissing = wasMissing }
        let result = try call()
        return state.isMissing ? nil : result
    }
}

/// The first stored property of every UIKit class whose instances go into attributed strings (UIColor,
/// UIFont, UIImage, NSParagraphStyle, NSShadow).
///
/// Foundation on Linux and Android keeps attributes in CoreFoundation dictionaries, and `CFEqual` decides
/// whether a value is a Swift object from the CF type ID in bits 8–17 of the word just past the object's
/// header. Swift's `NSObject` has no CF header, so CF reads the subclass's first stored property there;
/// when those bits are zero (`UIColor.red`'s 1.0 is `0x3FF0…`), it takes the object for a CF type and halts in
/// `CFBasicHashesAreEqual`. This word holds a type ID that no CF class is registered for, so CF always
/// hands such objects to Swift's `isEqual`/`hash`. App-defined `NSObject` attribute values need the same.
let _cfSwiftObjectHeader: UInt64 = 0x3FF << 8
