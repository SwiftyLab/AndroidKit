// `import EventKit` brings Foundation along, as on iOS. On Android `URLRequest` and `URLSession` are in
// FoundationNetworking, so that comes too, and UIKitFoundationShims adds what Android's Foundation lacks
// (`String(localized:)`, `Selector`, …). Core Graphics and CoreLocation come as well, as iOS's EventKit brings
// them (a structured location's `geoLocation` is a `CLLocation`).
@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
@_exported import CoreGraphics
@_exported import CoreLocation
