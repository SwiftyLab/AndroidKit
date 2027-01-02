import Foundation

/// A labelled piece of extra information about an accessibility element, such as a photo's date or a product's
/// rating, for content that would make the element's label too long.
///
/// Android has no rotor to list it on demand. SwiftUI's `accessibilityCustomContent` speaks content of `.high`
/// importance with the element's value and adds content of `.default` importance to its hint.
public final class AXCustomContent: NSObject, NSCopying {
    /// When the screen reader speaks the content.
    public enum Importance: UInt, Sendable {
        /// When the user asks for it.
        case `default`
        /// Straight after the element.
        case high
    }

    /// What the content is, such as "Rating".
    public let label: String
    /// The content itself, such as "4 stars".
    public let value: String
    public var importance: Importance = .default

    public init(label: String, value: String) {
        self.label = label
        self.value = value
        super.init()
    }

    public convenience init(attributedLabel label: NSAttributedString, attributedValue value: NSAttributedString) {
        self.init(label: label.string, value: value.string)
    }

    public var attributedLabel: NSAttributedString { NSAttributedString(string: label) }
    public var attributedValue: NSAttributedString { NSAttributedString(string: value) }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXCustomContent(label: label, value: value)
        copy.importance = importance
        return copy
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AXCustomContent else { return false }
        return label == other.label && value == other.value && importance == other.importance
    }

    public override var hash: Int { label.hashValue ^ value.hashValue }
}

/// Gives custom content when it's asked for, for content that's costly to make.
public typealias AXCustomContentReturnBlock = () -> [AXCustomContent]?

/// An object that gives assistive technologies custom content about itself.
public protocol AXCustomContentProvider: AnyObject {
    var accessibilityCustomContent: [AXCustomContent]! { get set }
    /// Optional, as on iOS: a provider that doesn't implement it has no block, and setting one is ignored.
    var accessibilityCustomContentBlock: AXCustomContentReturnBlock? { get set }
}

extension AXCustomContentProvider {
    public var accessibilityCustomContentBlock: AXCustomContentReturnBlock? {
        get { nil }
        set {}
    }
}
