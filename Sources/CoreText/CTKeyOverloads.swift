import CoreGraphics
import Foundation

// Core Text's key constants are `NSString` here (they double as attributed string keys), while `CFString` is Swift's
// `String`. These overloads let code pass the constants straight in, as it does on iOS.

@discardableResult
public func CTFontCopyName(_ font: CTFont, _ nameKey: NSString) -> CFString? { CTFontCopyName(font, nameKey as String) }

@discardableResult
public func CTFontCopyLocalizedName(_ font: CTFont, _ nameKey: NSString,
                                    _ actualLanguage: UnsafeMutablePointer<Unmanaged<NSString>?>?) -> CFString? {
    CTFontCopyLocalizedName(font, nameKey as String, actualLanguage)
}

@discardableResult
public func CTFontCopyAttribute(_ font: CTFont, _ attribute: NSString) -> CFTypeRef? { CTFontCopyAttribute(font, attribute as String) }

@discardableResult
public func CTFontCollectionCopyFontAttribute(_ collection: CTFontCollection, _ attributeName: NSString,
                                              _ options: CTFontCollectionCopyOptions) -> CFArray {
    CTFontCollectionCopyFontAttribute(collection, attributeName as String, options)
}

@discardableResult
public func CTFontDescriptorCopyAttribute(_ descriptor: CTFontDescriptor, _ attribute: NSString) -> CFTypeRef? {
    CTFontDescriptorCopyAttribute(descriptor, attribute as String)
}

@discardableResult
public func CTFontDescriptorCopyLocalizedAttribute(_ descriptor: CTFontDescriptor, _ attribute: NSString,
                                                   _ language: UnsafeMutablePointer<Unmanaged<NSString>?>?) -> CFTypeRef? {
    CTFontDescriptorCopyLocalizedAttribute(descriptor, attribute as String, language)
}
