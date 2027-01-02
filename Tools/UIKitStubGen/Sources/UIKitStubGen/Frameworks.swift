import Foundation

/// An AndroidKit module whose iOS counterpart's API the generator fills in with stubs.
struct FrameworkModule {
    /// The AndroidKit module (and iOS module, unless `iosModules` says otherwise).
    var name: String
    /// The iOS modules whose graphs make up its API: SwiftUI's is spread over three.
    var iosModules: [String]

    init(_ name: String, ios: [String]? = nil) {
        self.name = name
        iosModules = ios ?? [name]
    }
}

extension Config {
    /// Every framework module the generator writes `Sources/<Module>/Generated` for, besides UIKit.
    static let frameworkModules: [FrameworkModule] = [
        .init("AdSupport"), .init("AppTrackingTransparency"), .init("UserNotificationsUI"), .init("DeviceCheck"),
        .init("EventKitUI"), .init("ContactsUI"), .init("LinkPresentation"), .init("DeveloperToolsSupport"),
        .init("DeclaredAgeRange"), .init("Compression"), .init("MessageUI"), .init("OSLog"), .init("os"),
        .init("SafariServices"), .init("Messages"), .init("Symbols"), .init("CoreTelephony"), .init("PhotosUI"),
        .init("UserNotifications"), .init("AVKit"), .init("WidgetKit"), .init("Accessibility"), .init("EventKit"),
        .init("CoreLocation"), .init("GLKit"), .init("CoreSpotlight"), .init("Contacts"), .init("Photos"),
        .init("CryptoKit"), .init("CoreImage"), .init("MetricKit"), .init("MapKit"), .init("PassKit"), .init("Security"),
        .init("Combine"), .init("WebKit"), .init("CoreData"), .init("StoreKit"), .init("Network"), .init("Intents"),
        .init("CoreText"), .init("CoreMedia"), .init("AppIntents"), .init("LocalAuthentication"),
        .init("SwiftUI", ios: ["SwiftUI", "SwiftUICore", "CoreTransferable"]),
        .init("AVFoundation"),
    ]

    /// Android SDK modules only the frameworks read: UIKit's stubs were generated without them, and reading them
    /// would change its output.
    static let frameworkOnlyAndroidModules: Set<String> = ["FoundationNetworking", "FoundationXML"]

    /// Targets that are implementation details, never imported by generated files.
    static let internalModules: Set<String> = [
        "Rasterizer", "Compositor", "UIKitPlatform", "VulkanRenderer", "AndroidJNIServices", "NDKPlatform", "TextEngine",
        "OSSubmodules", "CommonCryptoSupport",
    ]
}
