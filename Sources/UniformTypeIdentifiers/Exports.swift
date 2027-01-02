// `import UniformTypeIdentifiers` brings Foundation along, as on iOS. On Android `URLRequest` and `URLSession`
// are in FoundationNetworking, so that comes too. (UIKitFoundationShims depends on this module, so it can't come.)
@_exported import Foundation
@_exported import FoundationNetworking
