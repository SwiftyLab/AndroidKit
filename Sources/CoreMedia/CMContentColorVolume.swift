// The content colour volume extension of a video format description: the colour primaries and luminances the
// content stays within, as the bytes CoreMedia keeps them in (a byte of flags saying which parts follow, then
// each part as little-endian 32-bit numbers). Pure Swift.
import Foundation

extension CMFormatDescription.Extensions.Value {
    /// The colours and brightness the content stays within.
    public struct ContentColorVolume: RawRepresentable, Hashable, Sendable {
        public typealias RawValue = CMFormatDescription.Extensions.Value

        /// The green, blue and red primaries' x or y chromaticity coordinates, in units of 0.00002.
        @frozen public struct ColorVolume: Hashable, Sendable {
            public var green: Int32
            public var blue: Int32
            public var red: Int32
            public init(green: Int32, blue: Int32, red: Int32) {
                self.green = green
                self.blue = blue
                self.red = red
            }
        }

        /// The primaries' x and y chromaticity coordinates.
        @frozen public struct ColorPrimaries: Hashable, Sendable {
            public var x: ColorVolume
            public var y: ColorVolume
            public init(x: ColorVolume, y: ColorVolume) {
                self.x = x
                self.y = y
            }
        }

        public var colorPrimaries: ColorPrimaries?
        /// Luminances in units of 0.0000001 candela per square metre.
        public var minimumLuminance: UInt32?
        public var maximumLuminance: UInt32?
        public var averageLuminance: UInt32?

        public init(colorPrimaries: ColorPrimaries? = nil, minimumLuminance: UInt32? = nil, maximumLuminance: UInt32? = nil,
                    averageLuminance: UInt32? = nil) {
            self.colorPrimaries = colorPrimaries
            self.minimumLuminance = minimumLuminance
            self.maximumLuminance = maximumLuminance
            self.averageLuminance = averageLuminance
        }

        private static let primariesFlag: UInt8 = 0x20
        private static let minimumFlag: UInt8 = 0x10
        private static let maximumFlag: UInt8 = 0x08
        private static let averageFlag: UInt8 = 0x04

        /// The volume a value's bytes describe; nil when the value isn't bytes or is shorter than its flags say.
        public init?(rawValue: CMFormatDescription.Extensions.Value) {
            let plist: Any = rawValue.propertyListRepresentation
            let bytes: [UInt8]
            if let d = plist as? NSData { bytes = [UInt8](Data(referencing: d)) } else if let d = plist as? Data { bytes = [UInt8](d) } else { return nil }
            guard let flags = bytes.first else { return nil }
            var at = 1
            func next() -> UInt32? {
                guard at + 4 <= bytes.count else { return nil }
                defer { at += 4 }
                return (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[at + $1]) << (8 * UInt32($1)) }
            }
            if flags & Self.primariesFlag != 0 {
                var v: [Int32] = []
                for _ in 0..<6 {
                    guard let n = next() else { return nil }
                    v.append(Int32(bitPattern: n))
                }
                colorPrimaries = ColorPrimaries(x: ColorVolume(green: v[0], blue: v[1], red: v[2]), y: ColorVolume(green: v[3], blue: v[4], red: v[5]))
            }
            if flags & Self.minimumFlag != 0 {
                guard let n = next() else { return nil }
                minimumLuminance = n
            }
            if flags & Self.maximumFlag != 0 {
                guard let n = next() else { return nil }
                maximumLuminance = n
            }
            if flags & Self.averageFlag != 0 {
                guard let n = next() else { return nil }
                averageLuminance = n
            }
        }

        public var rawValue: CMFormatDescription.Extensions.Value {
            var flags: UInt8 = 0
            var body: [UInt8] = []
            func put(_ v: UInt32) { body += (0..<4).map { UInt8(truncatingIfNeeded: v >> (8 * UInt32($0))) } }
            if let p = colorPrimaries {
                flags |= Self.primariesFlag
                for v in [p.x.green, p.x.blue, p.x.red, p.y.green, p.y.blue, p.y.red] { put(UInt32(bitPattern: v)) }
            }
            if let v = minimumLuminance { flags |= Self.minimumFlag; put(v) }
            if let v = maximumLuminance { flags |= Self.maximumFlag; put(v) }
            if let v = averageLuminance { flags |= Self.averageFlag; put(v) }
            return CMFormatDescription.Extensions.Value(NSData(data: Data([flags] + body)))
        }
    }
}
