import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// An image or a view inside text, at a U+FFFC character with the `.attachment` attribute.
open class NSTextAttachment: NSObject, NSTextAttachmentLayout, NSTextAttachmentContainer, UIAccessibilityContentSizeCategoryImageAdjusting {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader

    private static let _providerClasses = _Locked<[String: AnyClass]>([:])
    private static let _warnedFileTypes = _Locked<Set<String>>([])

    /// The decoded contents: threads that draw the same attributed string share its attachments.
    private let _contentsImage = _Locked<UIImage??>(nil)
    /// The view provider a text view made for this attachment and hosts the view of.
    var _hostedProvider: NSTextAttachmentViewProvider?

    public override init() { super.init() }

    public init(data contentData: Data?, ofType uti: String?) {
        contents = contentData
        fileType = uti
        super.init()
    }

    public init(image: UIImage) {
        self.image = image
        super.init()
    }

    public required init?(coder: NSCoder) { super.init() }

    /// The attachment character, U+FFFC OBJECT REPLACEMENT CHARACTER.
    public class var character: Int { 0xFFFC }

    open var image: UIImage?
    open var contents: Data? { didSet { _contentsImage.value = nil } }
    open var fileType: String?
    /// Kept for the app; `FileWrapper` has no contents on Android, so it isn't read.
    open var fileWrapper: FileWrapper?
    /// The attachment's frame relative to the baseline (y up), or zero for the image's size.
    open var bounds: CGRect = .zero
    /// Space added to the attachment's left and right in a line.
    open var lineLayoutPadding: CGFloat = 0
    open var allowsTextAttachmentView = true
    /// Whether a view provider's view shows the attachment.
    open var usesTextAttachmentView: Bool { _hostedProvider != nil }
    /// Scales the image's natural size by the content size category's body text scale.
    @preconcurrency @MainActor open var adjustsImageSizeForAccessibilityContentSizeCategory: Bool {
        get { _adjustsImageSize }
        set { _adjustsImageSize = newValue }
    }
    /// Read by layout, which may run off the main thread (measuring attributed strings).
    nonisolated(unsafe) private var _adjustsImageSize = false

    /// The image the contents decode to, when there's no `image`.
    var _displayImage: UIImage? {
        if let image { return image }
        if let cached = _contentsImage.value { return cached }
        let decoded = contents.flatMap { UIImage(data: $0) }
        _contentsImage.value = .some(decoded)
        return decoded
    }

    open class func registerViewProviderClass(_ textAttachmentViewProviderClass: AnyClass, forFileType fileType: String) {
        _providerClasses.withLock { $0[fileType] = textAttachmentViewProviderClass }
    }

    open class func textAttachmentViewProviderClass(forFileType fileType: String) -> AnyClass? { _providerClasses.value[fileType] }

    // MARK: TextKit 1

    open func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect, glyphPosition position: CGPoint,
                               characterIndex charIndex: Int) -> CGRect {
        if let provider = _hostedProvider {
            return provider.attachmentBounds(for: [:], location: _TextKit2Location(charIndex), textContainer: textContainer,
                                             proposedLineFragment: lineFrag, position: position)
        }
        return _naturalBounds
    }

    /// `bounds`, or the image's size sitting on the baseline.
    var _naturalBounds: CGRect {
        if bounds != .zero { return bounds }
        guard let image = _displayImage else { return .zero }
        var size = image.size
        if _adjustsImageSize {
            let scale = UIFontMetrics.default.scaledValue(for: 100) / 100
            size = CGSize(width: size.width * scale, height: size.height * scale)
        }
        return CGRect(origin: .zero, size: size)
    }

    open func image(forBounds imageBounds: CGRect, textContainer: NSTextContainer?, characterIndex charIndex: Int) -> UIImage? {
        _displayImage
    }

    // MARK: TextKit 2

    open func attachmentBounds(for attributes: [NSAttributedString.Key: Any], location: any NSTextLocation, textContainer: NSTextContainer?,
                               proposedLineFragment: CGRect, position: CGPoint) -> CGRect {
        attachmentBounds(for: textContainer, proposedLineFragment: proposedLineFragment, glyphPosition: position,
                         characterIndex: (location as? _TextKit2Location)?.offset ?? 0)
    }

    open func image(for bounds: CGRect, attributes: [NSAttributedString.Key: Any], location: any NSTextLocation, textContainer: NSTextContainer?) -> UIImage? {
        image(forBounds: bounds, textContainer: textContainer, characterIndex: (location as? _TextKit2Location)?.offset ?? 0)
    }

    /// The provider whose view shows this attachment, or nil to draw the image. Subclasses return their own
    /// provider. A class registered with `registerViewProviderClass(_:forFileType:)` can't be made without the
    /// Objective-C runtime, so for those this logs a warning and returns nil.
    open func viewProvider(for parentView: UIView?, location: any NSTextLocation, textContainer: NSTextContainer?) -> NSTextAttachmentViewProvider? {
        guard allowsTextAttachmentView, let type = fileType, Self._providerClasses.value[type] != nil else { return nil }
        if Self._warnedFileTypes.withLock({ $0.insert(type).inserted }) {
            Platforms.current?.log(.warning, "UIKit: NSTextAttachment can't create the view provider registered for \(type) "
                                   + "on Android; override viewProvider(for:location:textContainer:) to return it")
        }
        return nil
    }

    // MARK: @generated stubs begin NSTextAttachment
    // MARK: @generated stubs end
}

/// Makes the view an attachment shows inline in a text view.
open class NSTextAttachmentViewProvider: NSObject {
    private weak var _attachment: NSTextAttachment?
    private weak var _textLayoutManager: NSTextLayoutManager?
    private let _location: any NSTextLocation
    weak var _parentView: UIView?

    public init(textAttachment: NSTextAttachment, parentView: UIView?, textLayoutManager: NSTextLayoutManager?, location: any NSTextLocation) {
        _attachment = textAttachment
        _parentView = parentView
        _textLayoutManager = textLayoutManager
        _location = location
        super.init()
    }

    public override init() {
        _location = _TextKit2Location(0)
        super.init()
    }

    open var textAttachment: NSTextAttachment? { _attachment }
    open var textLayoutManager: NSTextLayoutManager? { _textLayoutManager }
    open var location: any NSTextLocation { _location }
    open var view: UIView?
    /// With this on, the attachment is the view's size (its bottom on the baseline) rather than its bounds.
    open var tracksTextAttachmentViewBounds = false

    /// Subclasses set `view` here; it's called when the view is first needed.
    open func loadView() {}

    open func attachmentBounds(for attributes: [NSAttributedString.Key: Any], location: any NSTextLocation, textContainer: NSTextContainer?,
                               proposedLineFragment: CGRect, position: CGPoint) -> CGRect {
        if tracksTextAttachmentViewBounds, let view {
            let size = MainActor.assumeIsolated { view.bounds.size }
            return CGRect(origin: .zero, size: size)
        }
        if let attachment = _attachment, attachment.bounds != .zero { return attachment.bounds }
        if let view {
            let size = MainActor.assumeIsolated { view.bounds.size }
            if size != .zero { return CGRect(origin: .zero, size: size) }
        }
        return _attachment?._naturalBounds ?? .zero
    }

    // MARK: @generated stubs begin NSTextAttachmentViewProvider
    // MARK: @generated stubs end
}

/// An inline image that scales with the text (a Genmoji, a sticker). Its image is decoded with the platform's
/// decoder and drawn a line tall.
open class NSAdaptiveImageGlyph: NSObject {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    private let _data: Data
    private let _image = _Locked<UIImage??>(nil)

    public init(imageContent: Data) {
        _data = imageContent
        super.init()
    }

    public override init() {
        _data = Data()
        super.init()
    }

    public required init(coder: NSCoder) {
        _data = Data()
        super.init()
    }

    open var imageContent: Data { _data }

    /// A stable identifier made from the image data (iOS reads one from the image's metadata, which
    /// Android's decoders don't expose).
    open var contentIdentifier: String {
        var a: UInt64 = 0xcbf29ce484222325, b: UInt64 = 0x84222325cbf29ce4
        for byte in _data {
            a = (a ^ UInt64(byte)) &* 0x100000001b3
            b = (b &+ UInt64(byte)) &* 0x9E3779B97F4A7C15
        }
        return String(a, radix: 16) + String(b, radix: 16)
    }

    /// The image's description from its metadata: empty, as Android's decoders don't expose it.
    open var contentDescription: String { "" }

    open class var contentType: UTType { .heic }

    var _imageValue: UIImage? {
        if let cached = _image.value { return cached }
        let decoded = UIImage(data: _data)
        _image.value = .some(decoded)
        return decoded
    }

    open override func isEqual(_ object: Any?) -> Bool { (object as? NSAdaptiveImageGlyph)?._data == _data }
    open override var hash: Int { _data.hashValue }

    // MARK: @generated stubs begin NSAdaptiveImageGlyph
    // MARK: @generated stubs end
}

extension NSAttributedString {
    /// U+FFFC with the attachment.
    public convenience init(attachment: NSTextAttachment) {
        self.init(string: "\u{FFFC}", attributes: [.attachment: attachment])
    }

    public convenience init(attachment: NSTextAttachment, attributes: [NSAttributedString.Key: Any] = [:]) {
        var attrs = attributes
        attrs[.attachment] = attachment
        self.init(string: "\u{FFFC}", attributes: attrs)
    }

    public convenience init(adaptiveImageGlyph: NSAdaptiveImageGlyph, attributes: [NSAttributedString.Key: Any] = [:]) {
        var attrs = attributes
        attrs[.adaptiveImageGlyph] = adaptiveImageGlyph
        self.init(string: "\u{FFFC}", attributes: attrs)
    }

    /// Whether any character in `range` has an attachment.
    public func containsAttachments(in range: NSRange) -> Bool {
        let r = NSIntersectionRange(range, NSRange(location: 0, length: length))
        guard r.length > 0 else { return false }
        return _runs.contains { $0.attributes[.attachment] is NSTextAttachment && NSIntersectionRange($0.range, r).length > 0 }
    }

    /// RTFD is the format that keeps attachments, so it's preferred when there are any.
    public func prefersRTFD(in range: NSRange) -> Bool { containsAttachments(in: range) }
}
