// Asset catalog resources, as Xcode's generated asset symbols name them: `UIColor(resource: .accent)` and
// `UIImage(resource: .logo)` find the catalog color or image set of that name in the app's assets.
import Foundation

public struct ColorResource: Hashable, @unchecked Sendable {
    public let name: String
    public let bundle: Bundle

    public init(name: String, bundle: Bundle) {
        self.name = name
        self.bundle = bundle
    }

    /// The same name in the same bundle.
    public static func == (a: ColorResource, b: ColorResource) -> Bool {
        a.name == b.name && a.bundle == b.bundle
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(bundle)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public struct ImageResource: Hashable, @unchecked Sendable {
    public let name: String
    public let bundle: Bundle

    public init(name: String, bundle: Bundle) {
        self.name = name
        self.bundle = bundle
    }

    /// The same name in the same bundle.
    public static func == (a: ImageResource, b: ImageResource) -> Bool {
        a.name == b.name && a.bundle == b.bundle
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(bundle)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}
