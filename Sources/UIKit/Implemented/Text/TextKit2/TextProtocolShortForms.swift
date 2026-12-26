import Foundation

// The calls that leave out a protocol requirement's trailing options or completion, which iOS's Objective-C import
// gives default values.

extension NSTextElementProvider {
    /// Enumerates with no options: forward from `textLocation`.
    @discardableResult
    public func enumerateTextElements(
        from textLocation: (any NSTextLocation)?, using block: (NSTextElement) -> Bool
    ) -> (any NSTextLocation)? {
        enumerateTextElements(from: textLocation, options: [], using: block)
    }

    /// Writes pending element changes back without waiting to hear how it went.
    public func synchronizeToBackingStore() {
        synchronizeToBackingStore(nil)
    }
}

extension NSTextSelectionDataSource {
    /// Enumerates with no options.
    public func enumerateSubstrings(
        from location: any NSTextLocation,
        using block: (String?, NSTextRange, NSTextRange?, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {
        enumerateSubstrings(from: location, options: [], using: block)
    }
}

extension NSTextAttachmentLayout {
    /// The image with no extra attributes.
    public func image(for bounds: CGRect, location: any NSTextLocation, textContainer: NSTextContainer?) -> UIImage? {
        image(for: bounds, attributes: [:], location: location, textContainer: textContainer)
    }
}
