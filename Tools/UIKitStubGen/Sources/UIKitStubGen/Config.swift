import Foundation

/// Where a type UIKit refers to, but Android doesn't have, gets declared.
struct Placeholder {
    enum Kind { case `class`, `struct`, `protocol`, `enum`, `typealias`(String) }
    var name: String
    var kind: Kind
    var module: String
    var inherits: [String] = []
    /// Static constants UIKit's default arguments use, e.g. `SymbolEffectOptions.default`.
    var staticMembers: [String] = []
    /// Declared by hand in its module (with real API), so no placeholder is written; still known by name.
    var handWritten = false
}

/// Hand-maintained knowledge the symbol graphs don't carry.
struct Config {
    /// Types UIKit refers to that neither UIKit nor Android's Foundation declares. Each module here is
    /// a generated target; `CoreGraphics` and `QuartzCore` are hand-written and only listed for name lookup.
    var placeholders: [Placeholder] = [
        // Foundation API missing from swift-corelibs-foundation; re-exported by UIKit.
        .init(name: "NSItemProvider", kind: .class, module: "UIKitFoundationShims", handWritten: true),
        .init(name: "NSItemProviderReading", kind: .protocol, module: "UIKitFoundationShims", handWritten: true),
        .init(name: "NSItemProviderWriting", kind: .protocol, module: "UIKitFoundationShims", handWritten: true),
        .init(name: "LocalizedStringResource", kind: .struct, module: "UIKitFoundationShims", handWritten: true),
        .init(name: "FileWrapper", kind: .class, module: "UIKitFoundationShims"),
        .init(name: "NSExtensionContext", kind: .class, module: "UIKitFoundationShims"),
        .init(name: "CFTimeInterval", kind: .typealias("Double"), module: "UIKitFoundationShims"),
        .init(name: "CFIndex", kind: .typealias("Int"), module: "UIKitFoundationShims"),
        // Other frameworks: each gets an Android module of its own, so `import X` keeps compiling.
        .init(name: "CIImage", kind: .class, module: "CoreImage", handWritten: true),
        .init(name: "CIColor", kind: .class, module: "CoreImage", handWritten: true),
        .init(name: "NSManagedObjectContext", kind: .class, module: "CoreData", handWritten: true),
        .init(name: "NSManagedObjectModel", kind: .class, module: "CoreData", handWritten: true),
        .init(name: "CLRegion", kind: .class, module: "CoreLocation", handWritten: true),
        .init(name: "CTTextAlignment", kind: .enum, module: "CoreText", handWritten: true),
        .init(name: "LPLinkMetadata", kind: .class, module: "LinkPresentation", handWritten: true),
        .init(name: "UTType", kind: .struct, module: "UniformTypeIdentifiers", handWritten: true),
        .init(name: "UNNotificationResponse", kind: .class, module: "UserNotifications", handWritten: true),
        .init(name: "SymbolEffect", kind: .protocol, module: "Symbols", handWritten: true),
        .init(name: "DiscreteSymbolEffect", kind: .protocol, module: "Symbols", inherits: ["SymbolEffect"], handWritten: true),
        .init(name: "IndefiniteSymbolEffect", kind: .protocol, module: "Symbols", inherits: ["SymbolEffect"], handWritten: true),
        .init(name: "TransitionSymbolEffect", kind: .protocol, module: "Symbols", inherits: ["SymbolEffect"], handWritten: true),
        .init(name: "ContentTransitionSymbolEffect", kind: .protocol, module: "Symbols", inherits: ["SymbolEffect"], handWritten: true),
        .init(name: "SymbolEffectOptions", kind: .struct, module: "Symbols", staticMembers: ["`default`"], handWritten: true),
    ]

    /// Declared in the hand-written CoreGraphics and QuartzCore modules (Android only).
    var handWrittenTypeNames: Set<String> = [
        "CGVector", "CGAffineTransform", "CGGlyph", "CGContext", "CGBlendMode", "CGImage", "CGColor",
        "CGColorSpace", "CGPath", "CGMutablePath", "CGLineCap", "CGLineJoin", "CGPathFillRule", "CGGradient",
        "CGInterpolationQuality", "CGFont",
        "CALayer", "CATransform3D", "CADisplayLink", "CALayerCornerCurve", "CAFrameRateRange",
        "CAMediaTimingFunction", "CAAnimation", "CALayerDelegate", "CACornerMask", "CAShapeLayer",
        "CAGradientLayer", "CATextLayer", "CAMediaTimingFunctionName", "CALayerContentsGravity",
        "CAAction", "CAMetalLayer", "CAEmitterLayer", "CATransaction",
        "Selector", "NSUserActivity", "UndoManager", "ColorResource", "ImageResource",
    ]

    /// Superclasses that are generic in Swift, which the symbol graph records without arguments.
    var genericSuperclasses: [String: String] = [
        "NSLayoutXAxisAnchor": "NSLayoutAnchor<NSLayoutXAxisAnchor>",
        "NSLayoutYAxisAnchor": "NSLayoutAnchor<NSLayoutYAxisAnchor>",
        "NSLayoutDimension": "NSLayoutAnchor<NSLayoutDimension>",
    ]

    /// UIKit API left out entirely, e.g. Xcode previews (macros) and things Android can't express.
    var droppedPaths: Set<String> = [
        "UIKIT_HAS_UIFOUNDATION_SYMBOLS", "NSLAYOUTCONSTRAINT_H", "NSLAYOUTANCHOR_H",
    ]

    /// Swift spellings that need no declaration.
    var builtinNames: Set<String> = [
        "Self", "Any", "AnyObject", "Never", "Void", "AnyClass", "Sendable", "Copyable", "Escapable",
        "Error", "Task", "MainActor", "AsyncStream", "AsyncSequence", "AsyncIteratorProtocol",
        "CheckedContinuation", "UnsafeContinuation", "TaskPriority", "CancellationError", "Actor",
        "AnyActor", "SendableMetatype", "BitwiseCopyable", "Protocol",
        "URLRequest",  // FoundationNetworking
    ]

    /// Standard protocols kept in a type's conformance list (the rest come from NSObject or are ObjC-only).
    var keptStandardConformances: Set<String> = [
        "Equatable", "Hashable", "Sendable", "OptionSet", "RawRepresentable", "CaseIterable", "Error",
        "Comparable", "Identifiable", "ExpressibleByIntegerLiteral", "ExpressibleByFloatLiteral",
        "ExpressibleByStringLiteral", "ExpressibleByArrayLiteral",
    ]

    /// Modules each generated UIKit file imports.
    var imports = [
        "Foundation", "FoundationNetworking", "CoreGraphics", "QuartzCore", "UIKitFoundationShims", "CoreImage", "CoreData",
        "CoreLocation", "CoreText", "LinkPresentation", "UniformTypeIdentifiers", "UserNotifications",
        "Symbols", "DeveloperToolsSupport",
    ]

    var placeholderModules: [String] {
        Array(Set(placeholders.map(\.module))).sorted()
    }
}
