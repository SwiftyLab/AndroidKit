import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// The opaque location `NSTextContentStorage` hands out: a UTF-16 offset into its attributed string. Apps
/// only compare locations and do arithmetic through the content manager, as on iOS.
final class _TextKit2Location: NSObject, NSTextLocation {
    let offset: Int

    init(_ offset: Int) { self.offset = offset }

    func compare(_ location: any NSTextLocation) -> ComparisonResult {
        guard let other = location as? _TextKit2Location else { return .orderedSame }
        return offset < other.offset ? .orderedAscending : offset > other.offset ? .orderedDescending : .orderedSame
    }

    override func isEqual(_ object: Any?) -> Bool { (object as? _TextKit2Location)?.offset == offset }
    override var hash: Int { offset.hashValue }
    override var description: String { "\(offset)" }
}

/// A range between two locations, start inclusive and end exclusive.
open class NSTextRange: NSObject {
    private let _location: any NSTextLocation
    private let _end: any NSTextLocation

    // `required` so `union(_:)` and `intersection(_:)` can return the receiver's own class, as on iOS.
    public required init?(location: any NSTextLocation, end endLocation: (any NSTextLocation)?) {
        let end = endLocation ?? location
        guard end.compare(location) != .orderedAscending else { return nil }
        _location = location
        _end = end
        super.init()
    }

    /// An empty range at `location`.
    public convenience init(location: any NSTextLocation) {
        self.init(location: location, end: nil)!
    }

    public override init() {
        _location = _TextKit2Location(0)
        _end = _location
        super.init()
    }

    open var location: any NSTextLocation { _location }
    open var endLocation: any NSTextLocation { _end }
    open var isEmpty: Bool { _location.compare(_end) == .orderedSame }

    /// Whether `location` is in the range: at or after its start and before its end.
    open func contains(_ location: any NSTextLocation) -> Bool {
        location.compare(_location) != .orderedAscending && location.compare(_end) == .orderedAscending
    }

    open func contains(_ textRange: NSTextRange) -> Bool {
        textRange.location.compare(_location) != .orderedAscending && textRange.endLocation.compare(_end) != .orderedDescending
    }

    /// Whether the ranges share a location. An empty range intersects a range it sits inside or at an end of.
    open func intersects(_ textRange: NSTextRange) -> Bool {
        let start = _TK2.later(_location, textRange.location), end = _TK2.earlier(_end, textRange.endLocation)
        let order = start.compare(end)
        if isEmpty || textRange.isEmpty { return order != .orderedDescending }
        return order == .orderedAscending
    }

    open func intersection(_ textRange: NSTextRange) -> Self? {
        guard intersects(textRange) else { return nil }
        return Self.make(_TK2.later(_location, textRange.location), _TK2.earlier(_end, textRange.endLocation))
    }

    open func union(_ textRange: NSTextRange) -> Self {
        Self.make(_TK2.earlier(_location, textRange.location), _TK2.later(_end, textRange.endLocation))
    }

    open func isEqual(to textRange: NSTextRange) -> Bool {
        _location.compare(textRange.location) == .orderedSame && _end.compare(textRange.endLocation) == .orderedSame
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? NSTextRange else { return false }
        return isEqual(to: other)
    }

    open override var hash: Int { _location.hash &* 31 &+ _end.hash }

    open override var description: String { "<NSTextRange \(_location)..<\(_end)>" }

    private static func make(_ start: any NSTextLocation, _ end: any NSTextLocation) -> Self {
        self.init(location: start, end: end) ?? self.init(location: start, end: start)!
    }

    // MARK: @generated stubs begin NSTextRange
    // MARK: @generated stubs end
}

/// TextKit 2 helpers: location order and the location math of a content manager.
enum _TK2 {
    static func earlier(_ a: any NSTextLocation, _ b: any NSTextLocation) -> any NSTextLocation {
        b.compare(a) == .orderedAscending ? b : a
    }

    static func later(_ a: any NSTextLocation, _ b: any NSTextLocation) -> any NSTextLocation {
        b.compare(a) == .orderedDescending ? b : a
    }

    static func range(_ start: any NSTextLocation, _ end: any NSTextLocation) -> NSTextRange {
        NSTextRange(location: earlier(start, end), end: later(start, end))!
    }

    /// The distance between two locations. `NSTextContentStorage` (and its subclasses) answer it; other
    /// content managers' own `offset(from:to:)` can't be reached through the protocol (see docs/uikit/limits.md),
    /// so their locations count only if they are the storage's kind.
    static func offset(_ manager: NSTextContentManager?, from: any NSTextLocation, to: any NSTextLocation) -> Int {
        if let storage = manager as? NSTextContentStorage { return storage.offset(from: from, to: to) }
        if let a = from as? _TextKit2Location, let b = to as? _TextKit2Location { return b.offset - a.offset }
        return 0
    }

    static func location(_ manager: NSTextContentManager?, _ location: any NSTextLocation, offsetBy offset: Int) -> (any NSTextLocation)? {
        if let storage = manager as? NSTextContentStorage { return storage.location(location, offsetBy: offset) }
        if let a = location as? _TextKit2Location, a.offset + offset >= 0 { return _TextKit2Location(a.offset + offset) }
        return offset == 0 ? location : nil
    }
}
