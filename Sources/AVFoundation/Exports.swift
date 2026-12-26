// `import AVFoundation` brings Core Media's time types along, as on iOS.
@_exported import CoreMedia
// And, as on iOS, Foundation (with FoundationNetworking and UIKitFoundationShims, as UIKit has them here),
// Core Graphics, QuartzCore's layers (`AVPlayerLayer` is one) and UTType, but not UIKit.
@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims
@_exported import CoreGraphics
@_exported import QuartzCore
@_exported import UniformTypeIdentifiers
