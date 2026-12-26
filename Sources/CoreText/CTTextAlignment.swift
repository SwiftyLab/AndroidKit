/// Core Text's paragraph alignments, with CoreText's raw values. UIKit converts an `NSTextAlignment` to one.
public enum CTTextAlignment: UInt8, Sendable {
    case left = 0
    case right = 1
    case center = 2
    case justified = 3
    case natural = 4

    @available(*, deprecated, renamed: "left")
    public static var kCTLeftTextAlignment: CTTextAlignment { .left }
    @available(*, deprecated, renamed: "right")
    public static var kCTRightTextAlignment: CTTextAlignment { .right }
    @available(*, deprecated, renamed: "center")
    public static var kCTCenterTextAlignment: CTTextAlignment { .center }
    @available(*, deprecated, renamed: "justified")
    public static var kCTJustifiedTextAlignment: CTTextAlignment { .justified }
    @available(*, deprecated, renamed: "natural")
    public static var kCTNaturalTextAlignment: CTTextAlignment { .natural }
}
