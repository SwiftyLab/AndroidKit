import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A link, text attachment or tagged range in a text view, which the text view's delegate gives actions and
/// menus for.
@preconcurrency @MainActor open class UITextItem: NSObject {
    private let _content: UITextItem.Content
    private let _range: NSRange

    init(content: UITextItem.Content, range: NSRange) {
        _content = content
        _range = range
        super.init()
    }

    public var content: UITextItem.Content { _content }
    open var range: NSRange { _range }

    /// The item for the attributes at a character: a link, an attachment, or a `.textItemTag`.
    static func _item(in string: NSAttributedString, at index: Int) -> UITextItem? {
        guard index >= 0, index < string.length else { return nil }
        var range = NSRange(location: 0, length: 0)
        let attributes = string.attributes(at: index, longestEffectiveRange: &range, in: NSRange(location: 0, length: string.length))
        if let url = attributes[.link] as? URL { return UITextItem(content: .link(url), range: range) }
        if let url = attributes[.link] as? NSURL { return UITextItem(content: .link(url as URL), range: range) }
        if let link = attributes[.link] as? String, let url = URL(string: link) { return UITextItem(content: .link(url), range: range) }
        if let attachment = attributes[.attachment] as? NSTextAttachment { return UITextItem(content: .textAttachment(attachment), range: range) }
        if let tag = attributes[.textItemTag] as? String { return UITextItem(content: .tag(tag), range: range) }
        return nil
    }

    // MARK: @generated stubs begin UITextItem
    // MARK: @generated stubs end
}

extension UITextItem {
    /// The menu for an item, with the preview it shows above.
    @preconcurrency @MainActor open class MenuConfiguration: NSObject {
        let preview: UITextItem.MenuConfiguration.Preview?
        let menu: UIMenu

        init(_preview preview: UITextItem.MenuConfiguration.Preview?, menu: UIMenu) {
            self.preview = preview
            self.menu = menu
            super.init()
        }

        @preconcurrency @MainActor public convenience init(preview: UITextItem.MenuConfiguration.Preview? = .default, menu: UIMenu) {
            self.init(_preview: preview, menu: menu)
        }

        // MARK: @generated stubs begin UITextItem.MenuConfiguration
        // MARK: @generated stubs end
    }
}
