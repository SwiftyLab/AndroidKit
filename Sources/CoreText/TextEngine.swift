// As on iOS, CoreText brings CoreGraphics along (`CGPoint`, `CGContext`, `CGPath` in its signatures). CoreGraphics
// depends on an empty `_Testing_CoreGraphics`, so a test file can import `Testing` beside it.
@_exported import CoreGraphics
import Foundation

// CoreText's text is set by UIKit's text engine (the one UILabel and TextKit use), which lives above this module.
// UIKit installs it when the app starts and when it makes a font, through `_CTTextEngines`.

/// One laid-out line, in the coordinates of the text's top-left corner with y down.
public struct _CTLineLayout {
    /// The characters it holds (UTF-16), including a paragraph's terminator.
    public var range: NSRange
    /// Where its glyphs start: the indent or alignment offset, and the line's top.
    public var origin: CGPoint
    public var width: CGFloat
    public var ascent: CGFloat
    public var descent: CGFloat
    public var leading: CGFloat
    /// The line's whole height, line spacing included: where the next line starts.
    public var advance: CGFloat
    /// The horizontal offset (from the line's origin) of each character boundary the engine reported.
    public var carets: [(index: Int, x: CGFloat)]
    public var runs: [_CTRunLayout]

    public init(range: NSRange, origin: CGPoint, width: CGFloat, ascent: CGFloat, descent: CGFloat, leading: CGFloat,
                advance: CGFloat, carets: [(index: Int, x: CGFloat)], runs: [_CTRunLayout]) {
        self.range = range
        self.origin = origin
        self.width = width
        self.ascent = ascent
        self.descent = descent
        self.leading = leading
        self.advance = advance
        self.carets = carets
        self.runs = runs
    }
}

/// A span of a line with one set of attributes.
public struct _CTRunLayout {
    public var range: NSRange
    public var attributes: [NSAttributedString.Key: Any]
    /// From the line's origin.
    public var x: CGFloat
    public var width: CGFloat
    public var ascent: CGFloat
    public var descent: CGFloat
    public var leading: CGFloat
    public var glyphCount: Int

    public init(range: NSRange, attributes: [NSAttributedString.Key: Any], x: CGFloat, width: CGFloat, ascent: CGFloat,
                descent: CGFloat, leading: CGFloat, glyphCount: Int) {
        self.range = range
        self.attributes = attributes
        self.x = x
        self.width = width
        self.ascent = ascent
        self.descent = descent
        self.leading = leading
        self.glyphCount = glyphCount
    }
}

/// How a text layer's text is fitted to its bounds.
public struct _CTTextBoxStyle {
    public var wrapped: Bool
    /// 0 none, 1 start, 2 end, 3 middle.
    public var truncation: Int
    /// 0 natural, 1 left, 2 right, 3 center, 4 justified.
    public var alignment: Int

    public init(wrapped: Bool, truncation: Int, alignment: Int) {
        self.wrapped = wrapped
        self.truncation = truncation
        self.alignment = alignment
    }
}

/// The text engine CoreText and `CATextLayer` use. UIKit provides it.
public protocol _CTTextEngine: AnyObject, Sendable {
    /// Lays `string` out in lines `width` wide (infinite: one line per paragraph), with CoreText's defaults for
    /// characters that have no font or color.
    func lines(of string: NSAttributedString, width: CGFloat) -> [_CTLineLayout]
    /// Draws the characters `range` of `string` as one line with its top-left at `origin`, in a context whose user
    /// space has y down.
    func drawLine(_ string: NSAttributedString, range: NSRange, at origin: CGPoint, in ctx: CGContext)
    /// The attributes of a text layer's plain string: `font` is a font object, a font name or nil.
    func attributes(font: Any?, fontSize: CGFloat, color: CGColor?) -> [NSAttributedString.Key: Any]
    /// Draws a text layer's text in `bounds` (y down).
    func drawText(_ string: NSAttributedString, in bounds: CGRect, style: _CTTextBoxStyle, in ctx: CGContext)
    /// The engine's own font for a CoreText font spec (UIKit's `UIFont`, which is a `CTFont`), or nil to keep a
    /// plain `CTFont`.
    func font(for spec: _CTFontSpec) -> CTFont?
}

extension _CTTextEngine {
    public func font(for spec: _CTFontSpec) -> CTFont? { nil }
}

/// Something that knows the text engine: UIKit's fonts do, so text with a font finds the engine before an app starts.
public protocol _CTTextEngineCarrying {
    var _ctTextEngine: any _CTTextEngine { get }
}

public enum _CTTextEngines {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var installed: (any _CTTextEngine)?

    /// The engine UIKit installed, if it has.
    public static var current: (any _CTTextEngine)? {
        get { lock.lock(); defer { lock.unlock() }; return installed }
        set { lock.lock(); installed = newValue; lock.unlock() }
    }

    /// The installed engine, or the one a font in `string` carries.
    public static func engine(for string: NSAttributedString?) -> (any _CTTextEngine)? {
        if let current { return current }
        guard let string, string.length > 0 else { return nil }
        var found: (any _CTTextEngine)?
        string.enumerateAttribute(NSAttributedString.Key("NSFont"), in: NSRange(location: 0, length: string.length)) { value, _, stop in
            if let carrier = value as? _CTTextEngineCarrying {
                found = carrier._ctTextEngine
                stop.pointee = true
            }
        }
        if let found { current = found }
        return found
    }

    /// The engine, found through a font object (a `CATextLayer`'s `font`).
    public static func engine(forFont font: Any?) -> (any _CTTextEngine)? {
        if let current { return current }
        guard let carrier = font as? _CTTextEngineCarrying else { return nil }
        current = carrier._ctTextEngine
        return current
    }
}
