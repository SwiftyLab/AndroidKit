import UIKit
import SwiftUI
import OSLog
import Collections
import VendorAnalytics
#if canImport(CoreBluetooth)
import CoreBluetooth
#endif

public enum Palette {
    public static let greeting = "Hello"
    static let log = Logger(subsystem: "lantern", category: "palette")
    static let recent: Deque<String> = ["welcome"]
}
