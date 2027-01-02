// `import UIKit` brings these along on iOS too: Foundation, CoreGraphics' geometry and drawing, QuartzCore's
// layers, and Security's keychain calls (which iOS's Foundation exposes). UIKitFoundationShims adds what Android's
// Foundation lacks (`Selector`, …).
@_exported import Foundation
@_exported import CoreGraphics
@_exported import QuartzCore
// CoreText's fonts, lines and frames, which iOS's UIKit brings along through its text headers (`UIFont` is a
// `CTFont`).
@_exported import CoreText
@_exported import Security
@_exported import UIKitFoundationShims
// Foundation brings Combine and Observation along on iOS, so files that import only UIKit see `ObservableObject`,
// `@Published` and `@Observable` there; they come through UIKit here.
@_exported import Combine
@_exported import Observation
// `URLRequest`, `URLSession` and the rest of Foundation's networking, which Android's Foundation keeps in
// FoundationNetworking.
@_exported import FoundationNetworking
// iOS's UIKit brings these frameworks along too: locations, notifications and Core Image (Core Text is above).
@_exported import CoreLocation
@_exported import UserNotifications
@_exported import CoreImage
// As on iOS: the preview types (`Preview`, `PreviewTrait`) and the asset symbols' `ColorResource` and `ImageResource`.
@_exported import DeveloperToolsSupport
