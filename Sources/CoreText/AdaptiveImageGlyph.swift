// AttributedString's adaptive image glyph: an image that sits in text as a glyph, kept as its image data.
import Foundation

extension AttributedString {
    /// An image in text as a glyph, made from its image data.
    public struct AdaptiveImageGlyph: Codable, Hashable, Sendable {
        /// The image's data, as it was given.
        public let imageContent: Data

        public init(imageContent: Data) { self.imageContent = imageContent }

        /// A stable identifier made from the image data. iOS reads one from the image's metadata, which Android's
        /// decoders don't expose; the same data always gives the same identifier.
        public var contentIdentifier: String {
            var a: UInt64 = 0xcbf29ce484222325, b: UInt64 = 0x84222325cbf29ce4
            for byte in imageContent {
                a = (a ^ UInt64(byte)) &* 0x100000001b3
                b = (b &+ UInt64(byte)) &* 0x9E3779B97F4A7C15
            }
            return String(a, radix: 16) + String(b, radix: 16)
        }

        /// The image's description from its metadata: empty, as Android's decoders don't expose it.
        public var contentDescription: String { "" }

        public init(from decoder: any Decoder) throws {
            imageContent = try decoder.singleValueContainer().decode(Data.self)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(imageContent)
        }
    }
}
