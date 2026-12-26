// `import LinkPresentation` brings Foundation along, as on iOS. On Android `URLRequest` and `URLSession` are in
// FoundationNetworking, so that comes too, and UIKitFoundationShims adds what Android's Foundation lacks
// (`String(localized:)`, `Selector`, …). Core Graphics comes as well, as iOS's LinkPresentation brings it.
@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
@_exported import CoreGraphics
