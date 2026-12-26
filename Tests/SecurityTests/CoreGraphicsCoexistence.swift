import CoreGraphics
import Foundation
import Security

// CoreGraphics (which UIKit re-exports) and Security both name CFString, CFDictionary, CFArray and CFTypeRef. They
// alias the same types, so a file that imports both compiles: this file is the check. It doesn't import Testing, as
// Testing with CoreGraphics in one file asks for a cross-import overlay that Android's Swift SDK doesn't have.

/// The sizes of a dictionary and an array built with the shared names.
func coreFoundationNamesWithCoreGraphics() -> (dictionary: Int, array: Int) {
    let name: CFString = CGColorSpace.sRGB
    let query: [CFString: AnyObject] = [kSecClass: kSecClassGenericPassword, kSecAttrLabel: name as NSString]
    let dictionary: CFDictionary = query as CFDictionary
    let object: CFTypeRef = kSecClassGenericPassword
    let array: CFArray = [object]
    return (dictionary.count, array.count)
}
