import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

// MARK: - Transformers

// `UIConfigurationColorTransformer` lives with `UIBackgroundConfiguration` (Lists/UIBackgroundConfiguration.swift).

/// Changes the text attributes a configuration resolves for its title or subtitle.
public struct UIConfigurationTextAttributesTransformer {
    public let transform: (AttributeContainer) -> AttributeContainer

    public init(_ transform: @escaping (AttributeContainer) -> AttributeContainer) { self.transform = transform }

    public func callAsFunction(_ input: AttributeContainer) -> AttributeContainer { transform(input) }
}

// MARK: - UIKit's attribute scope

extension AttributeScopes {
    /// UIKit's attributes for `AttributedString` and `AttributeContainer` (`container.font = …`,
    /// `container.foregroundColor = …`), named as the matching `NSAttributedString.Key`s.
    public struct UIKitAttributes: AttributeScope {
        public let font: AttributeScopes.UIKitAttributes.FontAttribute
        public let foregroundColor: AttributeScopes.UIKitAttributes.ForegroundColorAttribute
        public let backgroundColor: AttributeScopes.UIKitAttributes.BackgroundColorAttribute
        public let paragraphStyle: AttributeScopes.UIKitAttributes.ParagraphStyleAttribute
        public let kern: AttributeScopes.UIKitAttributes.KernAttribute
        public let tracking: AttributeScopes.UIKitAttributes.TrackingAttribute
        public let baselineOffset: AttributeScopes.UIKitAttributes.BaselineOffsetAttribute
        public let underlineColor: AttributeScopes.UIKitAttributes.UnderlineColorAttribute
        public let strikethroughColor: AttributeScopes.UIKitAttributes.StrikethroughColorAttribute
        public let shadow: AttributeScopes.UIKitAttributes.ShadowAttribute
        public let foundation: AttributeScopes.FoundationAttributes
    }

    public var uiKit: AttributeScopes.UIKitAttributes.Type { AttributeScopes.UIKitAttributes.self }
}

extension AttributeScopes.UIKitAttributes {
    public enum FontAttribute: AttributedStringKey {
        public typealias Value = UIFont
        public static let name = NSAttributedString.Key.font.rawValue
    }
    public enum ForegroundColorAttribute: AttributedStringKey {
        public typealias Value = UIColor
        public static let name = NSAttributedString.Key.foregroundColor.rawValue
    }
    public enum BackgroundColorAttribute: AttributedStringKey {
        public typealias Value = UIColor
        public static let name = NSAttributedString.Key.backgroundColor.rawValue
    }
    public enum ParagraphStyleAttribute: AttributedStringKey {
        public typealias Value = NSParagraphStyle
        public static let name = NSAttributedString.Key.paragraphStyle.rawValue
    }
    public enum KernAttribute: AttributedStringKey {
        public typealias Value = CGFloat
        public static let name = NSAttributedString.Key.kern.rawValue
    }
    public enum TrackingAttribute: AttributedStringKey {
        public typealias Value = CGFloat
        public static let name = NSAttributedString.Key.tracking.rawValue
    }
    public enum BaselineOffsetAttribute: AttributedStringKey {
        public typealias Value = CGFloat
        public static let name = NSAttributedString.Key.baselineOffset.rawValue
    }
    public enum UnderlineColorAttribute: AttributedStringKey {
        public typealias Value = UIColor
        public static let name = NSAttributedString.Key.underlineColor.rawValue
    }
    public enum StrikethroughColorAttribute: AttributedStringKey {
        public typealias Value = UIColor
        public static let name = NSAttributedString.Key.strikethroughColor.rawValue
    }
    public enum ShadowAttribute: AttributedStringKey {
        public typealias Value = NSShadow
        public static let name = NSAttributedString.Key.shadow.rawValue
    }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.UIKitAttributes, T>) -> T {
        self[T.self]
    }
}

/// Converts between `AttributedString` (UIKit's scope) and the `NSAttributedString` labels draw.
enum _UIKitAttributedText {
    /// The UIKit attributes in `container`, as `NSAttributedString` attributes.
    static func attributes(_ container: AttributeContainer) -> [NSAttributedString.Key: Any] {
        typealias A = AttributeScopes.UIKitAttributes
        var result: [NSAttributedString.Key: Any] = [:]
        if let v = container[A.FontAttribute.self] { result[.font] = v }
        if let v = container[A.ForegroundColorAttribute.self] { result[.foregroundColor] = v }
        if let v = container[A.BackgroundColorAttribute.self] { result[.backgroundColor] = v }
        if let v = container[A.ParagraphStyleAttribute.self] { result[.paragraphStyle] = v }
        if let v = container[A.KernAttribute.self] { result[.kern] = v }
        if let v = container[A.TrackingAttribute.self] { result[.tracking] = v }
        if let v = container[A.BaselineOffsetAttribute.self] { result[.baselineOffset] = v }
        if let v = container[A.UnderlineColorAttribute.self] { result[.underlineColor] = v }
        if let v = container[A.StrikethroughColorAttribute.self] { result[.strikethroughColor] = v }
        if let v = container[A.ShadowAttribute.self] { result[.shadow] = v }
        return result
    }

    /// A container holding `attributes`' UIKit attributes.
    static func container(_ attributes: [NSAttributedString.Key: Any]) -> AttributeContainer {
        typealias A = AttributeScopes.UIKitAttributes
        var c = AttributeContainer()
        if let v = attributes[.font] as? UIFont { c[A.FontAttribute.self] = v }
        if let v = attributes[.foregroundColor] as? UIColor { c[A.ForegroundColorAttribute.self] = v }
        if let v = attributes[.backgroundColor] as? UIColor { c[A.BackgroundColorAttribute.self] = v }
        if let v = attributes[.paragraphStyle] as? NSParagraphStyle { c[A.ParagraphStyleAttribute.self] = v }
        if let v = attributes[.kern] as? CGFloat { c[A.KernAttribute.self] = v }
        if let v = attributes[.shadow] as? NSShadow { c[A.ShadowAttribute.self] = v }
        return c
    }

    /// `text` as an `NSAttributedString`, each run's UIKit attributes over `defaults`.
    static func nsAttributedString(_ text: AttributedString, defaults: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let result = NSMutableAttributedString(string: "")
        for run in text.runs {
            var attributes = defaults
            attributes.merge(Self.attributes(run.attributes)) { $1 }
            result.append(NSAttributedString(string: String(text.characters[run.range]), attributes: attributes))
        }
        return result
    }
}
