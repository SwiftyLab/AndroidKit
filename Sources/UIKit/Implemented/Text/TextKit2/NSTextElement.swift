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

/// A piece of a document: a paragraph, a list item, or an app-defined element.
open class NSTextElement: NSObject {
    weak var _textContentManager: NSTextContentManager?
    var _elementRange: NSTextRange?
    weak var _parent: NSTextElement?
    var _children: [NSTextElement] = []

    public init(textContentManager: NSTextContentManager?) {
        _textContentManager = textContentManager
        super.init()
    }

    public override init() { super.init() }

    open var textContentManager: NSTextContentManager? {
        get { _textContentManager }
        set { _textContentManager = newValue }
    }

    open var elementRange: NSTextRange? {
        get { _elementRange }
        set { _elementRange = newValue }
    }

    open var childElements: [NSTextElement] { _children }
    open var parent: NSTextElement? { _parent }

    /// Whether the element stands for content in the backing store: it has a range there.
    open var isRepresentedElement: Bool { _elementRange != nil }

    // MARK: @generated stubs begin NSTextElement
    // MARK: @generated stubs end
}

/// A paragraph: its attributed string, with the separator at the end if it has one.
open class NSTextParagraph: NSTextElement {
    let _attributedString: NSAttributedString

    public init(attributedString: NSAttributedString?) {
        _attributedString = attributedString?._ownImmutableCopy() ?? NSAttributedString(string: "")
        super.init(textContentManager: nil)
    }

    /// Keeps `text` itself rather than a copy, for text nothing else reads.
    init(_own text: NSAttributedString) {
        _attributedString = text
        super.init(textContentManager: nil)
    }

    public override init(textContentManager: NSTextContentManager?) {
        _attributedString = NSAttributedString(string: "")
        super.init(textContentManager: textContentManager)
    }

    public override init() {
        _attributedString = NSAttributedString(string: "")
        super.init()
    }

    open var attributedString: NSAttributedString { _attributedString }

    /// The paragraph's text without its separator.
    open var paragraphContentRange: NSTextRange? {
        guard let range = elementRange else { return nil }
        let length = (attributedString.string as NSString).length
        let content = length - _TK2.separatorLength(attributedString.string)
        guard let end = _TK2.location(textContentManager, range.location, offsetBy: content) else { return nil }
        return NSTextRange(location: range.location, end: end)
    }

    /// The trailing paragraph separator (`\n`, `\r`, `\r\n`, U+2029 or U+0085), or nil without one.
    open var paragraphSeparatorRange: NSTextRange? {
        let separator = _TK2.separatorLength(attributedString.string)
        guard separator > 0, let content = paragraphContentRange else { return nil }
        guard let end = _TK2.location(textContentManager, content.endLocation, offsetBy: separator) else { return nil }
        return NSTextRange(location: content.endLocation, end: end)
    }

    // MARK: @generated stubs begin NSTextParagraph
    // MARK: @generated stubs end
}

/// A list item: a marker from its text list, then its contents, with nested items as children.
open class NSTextListElement: NSTextParagraph {
    let _textList: NSTextList
    let _contents: NSAttributedString?
    let _markerAttributes: [NSAttributedString.Key: Any]?

    public init(parent: NSTextListElement?, textList: NSTextList, contents: NSAttributedString?,
                markerAttributes: [NSAttributedString.Key: Any]? = nil, children: [NSTextListElement]?) {
        _textList = textList
        _contents = contents?._ownImmutableCopy()
        _markerAttributes = markerAttributes
        super.init(attributedString: nil)
        _parent = parent
        _children = children ?? []
        for child in children ?? [] { child._parent = self }
    }

    public convenience init(contents: NSAttributedString, markerAttributes: [NSAttributedString.Key: Any]? = nil,
                            textList: NSTextList, children: [NSTextListElement]?) {
        self.init(parent: nil, textList: textList, contents: contents, markerAttributes: markerAttributes, children: children)
    }

    /// A list level holding `children` and no contents of its own; nil without children.
    public convenience init?(children: [NSTextListElement], textList: NSTextList, nestingLevel: Int) {
        guard !children.isEmpty else { return nil }
        self.init(parent: nil, textList: textList, contents: nil, markerAttributes: nil, children: children)
    }

    public override init(attributedString: NSAttributedString?) {
        _textList = NSTextList(markerFormat: .disc, options: 0)
        _contents = attributedString?._ownImmutableCopy()
        _markerAttributes = nil
        super.init(attributedString: attributedString)
    }

    public override init(textContentManager: NSTextContentManager?) {
        _textList = NSTextList(markerFormat: .disc, options: 0)
        _contents = nil
        _markerAttributes = nil
        super.init(textContentManager: textContentManager)
    }

    public override init() {
        _textList = NSTextList(markerFormat: .disc, options: 0)
        _contents = nil
        _markerAttributes = nil
        super.init()
    }

    open var textList: NSTextList { _textList }
    open var contents: NSAttributedString? { _contents }
    open var markerAttributes: [NSAttributedString.Key: Any]? { _markerAttributes }

    open override var isRepresentedElement: Bool { _contents != nil && super.isRepresentedElement }

    /// The item's number: the list's starting number plus its place among its parent's items of the same list.
    var _itemNumber: Int {
        guard let siblings = (_parent as? NSTextListElement)?._children else { return _textList.startingItemNumber }
        let same = siblings.compactMap { $0 as? NSTextListElement }.filter { $0._textList === _textList && $0._contents != nil }
        return _textList.startingItemNumber + (same.firstIndex { $0 === self } ?? 0)
    }

    /// How deep the item is nested: the number of list items above it that have contents.
    var _depth: Int {
        var depth = 0, p = _parent
        while let e = p as? NSTextListElement { if e._contents != nil { depth += 1 }; p = e._parent }
        return depth
    }

    /// The marker, tab-separated as TextKit writes list markers (`"\t1.\t"`), then the contents.
    open override var attributedString: NSAttributedString {
        guard let contents = _contents else { return NSAttributedString(string: "") }
        let attrs = _markerAttributes ?? (contents.length > 0 ? contents.attributes(at: 0, effectiveRange: nil) : [:])
        var marker = _textList.marker(forItemNumber: _itemNumber)
        if _textList.listOptions.contains(.prependEnclosingMarker), let parent = _parent as? NSTextListElement, parent._contents != nil {
            marker = parent._textList.marker(forItemNumber: parent._itemNumber) + marker
        }
        let result = NSMutableAttributedString(string: String(repeating: "\t", count: _depth + 1) + marker + "\t", attributes: attrs)
        result.append(contents)
        return result
    }

    // MARK: @generated stubs begin NSTextListElement
    // MARK: @generated stubs end
}

extension _TK2 {
    /// The length in UTF-16 units of the paragraph separator `string` ends with, if any.
    static func separatorLength(_ string: String) -> Int {
        let u = string.utf16
        guard let last = u.last else { return 0 }
        switch last {
        case 0x0A:
            return u.count >= 2 && u[u.index(u.endIndex, offsetBy: -2)] == 0x0D ? 2 : 1
        case 0x0D, 0x2029, 0x85: return 1
        default: return 0
        }
    }
}
