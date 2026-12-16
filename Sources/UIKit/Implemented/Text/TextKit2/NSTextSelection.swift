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

/// A selection: one or more ranges (sorted, overlapping ones merged), with how it was made.
open class NSTextSelection: NSObject {
    let _ranges: [NSTextRange]
    let _affinity: NSTextSelection.Affinity
    let _granularity: NSTextSelection.Granularity
    var _isLogical = true
    var _isTransient = false
    var _anchorPositionOffset: CGFloat = 0
    var _secondaryLocation: (any NSTextLocation)?
    var _typingAttributes: [NSAttributedString.Key: Any] = [:]
    /// Which end stays put when the selection is extended: the start (it grows at its end) or the end.
    var _anchorAtStart = true

    public init(_ textRanges: [NSTextRange], affinity: NSTextSelection.Affinity, granularity: NSTextSelection.Granularity) {
        _ranges = Self._normalized(textRanges)
        _affinity = affinity
        _granularity = granularity
        super.init()
    }

    public convenience init(range: NSTextRange, affinity: NSTextSelection.Affinity, granularity: NSTextSelection.Granularity) {
        self.init([range], affinity: affinity, granularity: granularity)
    }

    /// An insertion point at `location`.
    public convenience init(_ location: any NSTextLocation, affinity: NSTextSelection.Affinity) {
        self.init([NSTextRange(location: location)], affinity: affinity, granularity: .character)
    }

    public override convenience init() {
        self.init([], affinity: .downstream, granularity: .character)
    }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder: NSCoder) { return nil }

    open var textRanges: [NSTextRange] { _ranges }
    open var affinity: NSTextSelection.Affinity { _affinity }
    open var granularity: NSTextSelection.Granularity { _granularity }

    /// Whether the ranges follow the text's logical (memory) order rather than its visual order.
    open var isLogical: Bool {
        get { _isLogical }
        set { _isLogical = newValue }
    }

    /// Whether the selection is a temporary one, such as marked text. Selections made here aren't.
    open var isTransient: Bool { _isTransient }

    /// The horizontal position kept across up and down moves, so the caret returns to the same column.
    open var anchorPositionOffset: CGFloat {
        get { _anchorPositionOffset }
        set { _anchorPositionOffset = newValue }
    }

    open var secondarySelectionLocation: (any NSTextLocation)? {
        get { _secondaryLocation }
        set { _secondaryLocation = newValue }
    }

    /// The attributes typed text gets.
    open var typingAttributes: [NSAttributedString.Key: Any] {
        get { _typingAttributes }
        set { _typingAttributes = newValue }
    }

    /// A selection like this one with other ranges.
    open func textSelection(_ textRanges: [NSTextRange]) -> NSTextSelection {
        let s = NSTextSelection(textRanges, affinity: _affinity, granularity: _granularity)
        s._isLogical = _isLogical
        s._typingAttributes = _typingAttributes
        s._anchorPositionOffset = _anchorPositionOffset
        s._secondaryLocation = _secondaryLocation
        s._anchorAtStart = _anchorAtStart
        return s
    }

    open override var description: String {
        "<NSTextSelection \(_ranges.map(\.description).joined(separator: ", ")) affinity=\(_affinity) granularity=\(_granularity)>"
    }

    /// Ranges in order, with overlapping ones merged and empty ones inside others dropped.
    static func _normalized(_ ranges: [NSTextRange]) -> [NSTextRange] {
        let sorted = ranges.sorted { $0.location.compare($1.location) == .orderedAscending }
        var result: [NSTextRange] = []
        for r in sorted {
            if let last = result.last {
                if r.isEmpty && !last.isEmpty && last.contains(r.location) { continue }
                if !r.isEmpty && !last.isEmpty && r.location.compare(last.endLocation) == .orderedAscending {
                    result[result.count - 1] = last.union(r)
                    continue
                }
                if last.isEmpty && !r.isEmpty && r.contains(last.location) { result[result.count - 1] = r; continue }
                if r.isEqual(to: last) { continue }
            }
            result.append(r)
        }
        return result
    }

    // MARK: @generated stubs begin NSTextSelection
    // MARK: @generated stubs end
}
