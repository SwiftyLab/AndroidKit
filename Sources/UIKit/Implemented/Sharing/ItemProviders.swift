import Foundation
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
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

// UIKit's item provider support: images, attributed strings and colors as item provider objects, and the
// presentation hints UIKit adds to NSItemProvider.

extension NSItemProvider {
    /// How big the item would like to be shown (UIKit stores it on the provider).
    public var preferredPresentationSize: CGSize {
        get { (_extensionValues["UIKit.preferredPresentationSize"] as? CGSize) ?? .zero }
        set { _extensionValues["UIKit.preferredPresentationSize"] = newValue }
    }

    public var preferredPresentationStyle: NSItemProvider.PreferredPresentationStyle {
        get { (_extensionValues["UIKit.preferredPresentationStyle"] as? NSItemProvider.PreferredPresentationStyle) ?? .unspecified }
        set { _extensionValues["UIKit.preferredPresentationStyle"] = newValue }
    }

    public var teamData: Data? {
        get { _extensionValues["UIKit.teamData"] as? Data }
        set { _extensionValues["UIKit.teamData"] = newValue }
    }
}

/// Images as PNG (or JPEG when asked for), read from any image data UIKit decodes.
extension UIImage: NSItemProviderReading, NSItemProviderWriting {
    public static var readableTypeIdentifiersForItemProvider: [String] {
        [UTType.png.identifier, UTType.jpeg.identifier, UTType.image.identifier, UTType.gif.identifier, UTType.bmp.identifier,
         UTType.webP.identifier, UTType.heic.identifier]
    }

    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.png.identifier, UTType.jpeg.identifier] }

    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        guard let image = UIImage(data: data) as? Self else {
            throw NSError(domain: NSItemProviderErrorDomain, code: NSItemProvider.ErrorCode.unexpectedValueClassError.rawValue,
                          userInfo: [NSLocalizedDescriptionKey: "The data isn't an image UIKit can decode"])
        }
        return image
    }

    @discardableResult
    public func loadData(withTypeIdentifier typeIdentifier: String,
                         forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        let jpeg = typeIdentifier == UTType.jpeg.identifier
        if let data = jpeg ? jpegData(compressionQuality: 0.9) : pngData() {
            completionHandler(data, nil)
        } else {
            completionHandler(nil, NSError(domain: NSItemProviderErrorDomain, code: NSItemProvider.ErrorCode.unavailableCoercionError.rawValue))
        }
        return nil
    }
}

/// Attributed strings as their plain text (Android has no shared rich text format).
extension NSAttributedString: NSItemProviderReading, NSItemProviderWriting {
    public static var readableTypeIdentifiersForItemProvider: [String] {
        [UTType.utf8PlainText.identifier, UTType.plainText.identifier, UTType.text.identifier]
    }

    public static var writableTypeIdentifiersForItemProvider: [String] { [UTType.utf8PlainText.identifier] }

    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        guard let text = String(data: data, encoding: .utf8) else {
            throw NSError(domain: NSItemProviderErrorDomain, code: NSItemProvider.ErrorCode.unexpectedValueClassError.rawValue)
        }
        if let made = NSMutableAttributedString(string: text) as? Self { return made }
        if let made = NSAttributedString(string: text) as? Self { return made }
        throw NSError(domain: NSItemProviderErrorDomain, code: NSItemProvider.ErrorCode.unexpectedValueClassError.rawValue)
    }

    @discardableResult
    public func loadData(withTypeIdentifier typeIdentifier: String,
                         forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        completionHandler(Data(string.utf8), nil)
        return nil
    }
}

/// Colors as `com.apple.uikit.color`: sRGB components as text ("r g b a").
extension UIColor: NSItemProviderReading, NSItemProviderWriting {
    public static var readableTypeIdentifiersForItemProvider: [String] { ["com.apple.uikit.color"] }
    public static var writableTypeIdentifiersForItemProvider: [String] { ["com.apple.uikit.color"] }

    public static func object(withItemProviderData data: Data, typeIdentifier: String) throws -> Self {
        let parts = String(decoding: data, as: UTF8.self).split(separator: " ").compactMap { Double($0) }
        guard parts.count == 4, let color = UIColor(red: parts[0], green: parts[1], blue: parts[2], alpha: parts[3]) as? Self else {
            throw NSError(domain: NSItemProviderErrorDomain, code: NSItemProvider.ErrorCode.unexpectedValueClassError.rawValue)
        }
        return color
    }

    @discardableResult
    public func loadData(withTypeIdentifier typeIdentifier: String,
                         forItemProviderCompletionHandler completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) -> Progress? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        completionHandler(Data("\(r) \(g) \(b) \(a)".utf8), nil)
        return nil
    }
}
