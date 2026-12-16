import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport


// UILayoutPriority's arithmetic and ordering, as in UIKit's Swift overlay.
extension UILayoutPriority {
    public static func + (lhs: Self, rhs: Self.RawValue) -> Self { UILayoutPriority(lhs.rawValue + rhs) }
    public static func + (lhs: Self.RawValue, rhs: Self) -> Self { UILayoutPriority(lhs + rhs.rawValue) }
    public static func += (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs + rhs }
    public static func - (lhs: Self, rhs: Self) -> Self.RawValue { lhs.rawValue - rhs.rawValue }
    public static func - (lhs: Self, rhs: Self.RawValue) -> Self { UILayoutPriority(lhs.rawValue - rhs) }
    public static func -= (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs - rhs }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

// iOS declares the conformance; `<` above and Equatable make it.
extension UILayoutPriority: Comparable {}
