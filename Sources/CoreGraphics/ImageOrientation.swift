import Foundation

/// An EXIF orientation: how an image's stored pixels are turned or flipped from the way it's meant to be seen.
/// Image I/O's type on iOS; declared here so that Core Image, Photos and AVFoundation share it (AndroidKit has no
/// Image I/O module). The raw values are EXIF's, 1 to 8.
@frozen public enum CGImagePropertyOrientation: UInt32, Sendable, Hashable {
    case up = 1
    case upMirrored = 2
    case down = 3
    case downMirrored = 4
    case leftMirrored = 5
    case right = 6
    case rightMirrored = 7
    case left = 8
}
