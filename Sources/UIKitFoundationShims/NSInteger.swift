// Objective-C's word-sized integer names, which iOS's Foundation gives Swift and Android's lacks. As on iOS they're
// `Int` and `UInt` themselves, so an `NSInteger` parameter takes any `Int`.

public typealias NSInteger = Int
public typealias NSUInteger = UInt
