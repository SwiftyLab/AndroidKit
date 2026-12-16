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
}

public struct ImageResource: Hashable, @unchecked Sendable {
    public let name: String
    public let bundle: Bundle

    public init(name: String, bundle: Bundle) {
        self.name = name
        self.bundle = bundle
    }
}
