// `import AppTrackingTransparency` brings Foundation along, as on iOS. On Android `URLRequest` and `URLSession` are in
// FoundationNetworking, so that comes too, and UIKitFoundationShims adds what Android's Foundation lacks
// (`String(localized:)`, `Selector`, …).
@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
