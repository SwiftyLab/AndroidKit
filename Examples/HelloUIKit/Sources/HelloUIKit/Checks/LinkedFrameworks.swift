import Accessibility
import AdSupport
import AppIntents
import AppTrackingTransparency
import Combine
import Compression
import Contacts
import ContactsUI
import CoreImage
import CoreMedia
import CoreSpotlight
import CoreTelephony
import DeclaredAgeRange
import DeviceCheck
import EventKit
import EventKitUI
import GLKit
import Intents
import LocalAuthentication
import MessageUI
import Messages
import MetricKit
import ObjectiveC
import OpenGLES
import PassKit
import StoreKit
import UIKit
import UIKitThemes
import UserNotificationsUI
import WidgetKit
import zlib

/// Every framework AndroidKit ships, linked into one release build: at launch each names one of its types (and zlib
/// computes a checksum), so a library missing from the APK or failing to load shows up as a crash here rather than in
/// an app. `make smoke-run` launches the release APK and waits for this line.
enum LinkedFrameworks {
    static let types: [Any.Type] = [
        AXCustomContent.self, ASIdentifierManager.self, IntentDialog.self, ATTrackingManager.self,
        PassthroughSubject<Int, Never>.self, Algorithm.self, CNContactStore.self, CNContactPickerViewController.self,
        CIContext.self, CMTime.self, CSSearchableIndex.self, CTTelephonyNetworkInfo.self, AgeRangeService.self,
        DCDevice.self, EKEventStore.self, EKEventEditViewController.self, GLKView.self, INInteraction.self,
        LAContext.self, MFMailComposeViewController.self, MSMessage.self, MXMetricManager.self, EAGLContext.self,
        PKPassLibrary.self, AppStore.self, (any UNNotificationContentExtension).self, WidgetCenter.self,
    ]

    private static var key: UInt8 = 0

    static func check() {
        let checksum = crc32(0, nil, 0)
        let associated = objc_getAssociatedObject(NSObject(), &key) == nil
        let theme = UITheme.matchingDevice
        let ok = types.count == 27 && checksum == 0 && associated
        Smoke.log("linked", ok ? .pass : .fail, "\(types.count) framework types, zlib, ObjectiveC and theme \(type(of: theme)) linked")
    }
}
