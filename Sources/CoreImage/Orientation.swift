// Image I/O's orientation type (declared in CoreGraphics here) applied to images: the typed forms of the EXIF
// orientation methods.
import Foundation
import CoreGraphics

extension CIImage {
    /// The image turned or flipped by an orientation, its extent kept at the origin. `.up` returns the image itself.
    public func oriented(_ orientation: CGImagePropertyOrientation) -> CIImage {
        oriented(forExifOrientation: Int32(orientation.rawValue))
    }

    /// The transform `oriented(_:)` applies: identity for `.up` or an infinite image.
    public func orientationTransform(for orientation: CGImagePropertyOrientation) -> CGAffineTransform {
        orientationTransform(forExifOrientation: Int32(orientation.rawValue))
    }
}
