// What the migration takes and gives back: options, the files, what changed in each, and what it couldn't migrate.

/// How the rewritten code is meant to be built.
public enum MigrationMode: String, Sendable, CaseIterable {
    /// The same files build for iOS and Android: what only iOS needs (`@objc`, `#selector`, `@IBOutlet`) is kept
    /// inside `#if _runtime(_ObjC)`, and what only Android needs (`@SelectorTarget`, `#Selector`) inside
    /// `#if !_runtime(_ObjC)`. `import ObjectiveC` needs no `#if`: iOS has the module too.
    case shared
    /// A copy that only the Android build uses: what only iOS needs is removed, with no `#if`.
    case android
}

public struct MigrationOptions: Sendable {
    public var mode: MigrationMode
    /// Writes `@SelectorTarget(preconcurrency: true)` on main-actor classes (those deriving from UIKit's views,
    /// controllers and other main-actor classes), which the Swift 6 language mode needs. On by default.
    public var preconcurrencyTargets: Bool
    /// Adds `import ObjectiveC` to the files that need it. Off for a target that imports the module for all its
    /// files, with the compiler's `-import-module` flag. On by default.
    public var addsImports: Bool

    public init(mode: MigrationMode = .shared, preconcurrencyTargets: Bool = true, addsImports: Bool = true) {
        self.mode = mode
        self.preconcurrencyTargets = preconcurrencyTargets
        self.addsImports = addsImports
    }
}

/// A Swift file to migrate.
public struct SourceFile: Sendable {
    /// Its path, used in the report and to tell which declarations share a file.
    public var path: String
    public var text: String

    public init(path: String, text: String) {
        self.path = path
        self.text = text
    }
}

/// A construct that was left for a person to migrate.
public struct Finding: Sendable, Equatable, CustomStringConvertible {
    public enum Kind: String, Sendable, CaseIterable {
        /// `method_exchangeImplementations` and the other runtime calls that replace methods.
        case swizzle
        /// `class_copyPropertyList`, `NSClassFromString` and the other runtime introspection.
        case introspection
        /// An `@objc dynamic` property that Android's key-value observing can't hear of by itself.
        case dynamicKVO
        /// A `#selector` or `#keyPath` that can't be rewritten where it is.
        case selector
        /// A selector target declared in an extension that the class's `@SelectorTarget` can't reach.
        case extensionTarget
        /// An optional requirement that has no source-compatible plain-Swift form, or a use of one.
        case optionalRequirement
        /// A superclass's default for an optional requirement hides a subclass's implementation.
        case shadowedOptionalRequirement
        /// Code that uses the result of `perform(_:)`, which returns nothing on Android.
        case performResult
        /// `@convention(block)`, `@NSManaged` and other features that need the ObjC runtime.
        case runtimeFeature
    }

    public var kind: Kind
    public var path: String
    public var line: Int
    public var message: String

    public init(kind: Kind, path: String, line: Int, message: String) {
        self.kind = kind
        self.path = path
        self.line = line
        self.message = message
    }

    public var description: String { "\(path):\(line): \(kind.rawValue): \(message)" }
}

/// What the migration did to one kind of construct.
public enum Change: String, Sendable, CaseIterable, Comparable {
    case objcAttribute = "@objc attributes"
    case selector = "#selector and #keyPath expressions"
    case selectorTarget = "@SelectorTarget classes"
    case widenedAccess = "nested private targets made fileprivate"
    case forwarder = "forwarders to extension methods"
    case objcProtocol = "@objc protocols"
    case optionalRequirement = "optional requirements"
    case optionalCall = "optional requirement calls"
    case outlet = "outlets"
    case action = "@IBAction attributes"
    case madeInternal = "declarations made internal"
    case kvoAnnouncement = "key-value observing announcements"
    case runtimeCondition = "canImport(ObjectiveC) conditions made _runtime(_ObjC)"
    case delegateInitializer = "app and scene delegates' init(coder:) made to call init()"
    case importAdded = "imports of ObjectiveC"

    public static func < (lhs: Change, rhs: Change) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

/// One migrated file.
public struct FileResult: Sendable {
    public var path: String
    public var original: String
    public var migrated: String
    public var changes: [Change: Int]
    public var findings: [Finding]

    public var changed: Bool { original != migrated }
}
