/// Core Text's paragraph alignments, with CoreText's raw values. UIKit converts an `NSTextAlignment` to one.
public enum CTTextAlignment: UInt8, Sendable {
    case left = 0
    case right = 1
    case center = 2
    case justified = 3
    case natural = 4
}
