// swift-tools-version: 6.0
// HelloUIKit: plain UIKit code, built for Android against AndroidKit. `make apk` packages it.
// HELLOUIKIT_SWIFT_JAVA=1 (`make apk SWIFT_JAVA=1`) also builds the System demo's swift-java section, which calls
// Android's Java API through swift-java's generated-style wrappers (see docs/frameworks/README.md, "swift-java").
import PackageDescription

let swiftJava = Context.environment["HELLOUIKIT_SWIFT_JAVA"] == "1"

let package = Package(
    name: "HelloUIKit",
    dependencies: [.package(name: "AndroidKit", path: "../..")] + (swiftJava ? [
        // Pinned to the commit tried with Swift 6.4.3 for Android.
        .package(url: "https://github.com/swiftlang/swift-java", revision: "727f56ac2246c463edf1cbe727d20bd85a6b60e8"),
    ] : []),
    targets: [
        .executableTarget(
            name: "HelloUIKit",
            dependencies: [
                .product(name: "UIKit", package: "AndroidKit"),
                .product(name: "UIKitThemes", package: "AndroidKit"),
                // The other frameworks, for the Frameworks screen's demos.
                .product(name: "OSLog", package: "AndroidKit"),
                .product(name: "CryptoKit", package: "AndroidKit"),
                .product(name: "Combine", package: "AndroidKit"),
                .product(name: "ObjectiveC", package: "AndroidKit"),
                .product(name: "CommonCrypto", package: "AndroidKit"),
                .product(name: "zlib", package: "AndroidKit"),
                .product(name: "Compression", package: "AndroidKit"),
                .product(name: "GLKit", package: "AndroidKit"),
                .product(name: "OpenGLES", package: "AndroidKit"),
                .product(name: "CoreLocation", package: "AndroidKit"),
                .product(name: "MapKit", package: "AndroidKit"),
                .product(name: "UserNotifications", package: "AndroidKit"),
                .product(name: "SwiftUI", package: "AndroidKit"),
                .product(name: "AppIntents", package: "AndroidKit"),
                .product(name: "Intents", package: "AndroidKit"),
                .product(name: "WidgetKit", package: "AndroidKit"),
                .product(name: "CoreSpotlight", package: "AndroidKit"),
                .product(name: "Messages", package: "AndroidKit"),
                .product(name: "UserNotificationsUI", package: "AndroidKit"),
                .product(name: "Security", package: "AndroidKit"),
                .product(name: "LocalAuthentication", package: "AndroidKit"),
                .product(name: "WebKit", package: "AndroidKit"),
                .product(name: "SafariServices", package: "AndroidKit"),
                .product(name: "PassKit", package: "AndroidKit"),
                .product(name: "MessageUI", package: "AndroidKit"),
                .product(name: "StoreKit", package: "AndroidKit"),
                .product(name: "Contacts", package: "AndroidKit"),
                .product(name: "ContactsUI", package: "AndroidKit"),
                .product(name: "EventKit", package: "AndroidKit"),
                .product(name: "EventKitUI", package: "AndroidKit"),
                .product(name: "CoreImage", package: "AndroidKit"),
                .product(name: "CoreMedia", package: "AndroidKit"),
                .product(name: "AVFoundation", package: "AndroidKit"),
                .product(name: "AVKit", package: "AndroidKit"),
                .product(name: "Photos", package: "AndroidKit"),
                .product(name: "PhotosUI", package: "AndroidKit"),
                .product(name: "Network", package: "AndroidKit"),
                .product(name: "CoreTelephony", package: "AndroidKit"),
                .product(name: "DeviceCheck", package: "AndroidKit"),
                .product(name: "AppTrackingTransparency", package: "AndroidKit"),
                .product(name: "AdSupport", package: "AndroidKit"),
                .product(name: "MetricKit", package: "AndroidKit"),
                .product(name: "DeclaredAgeRange", package: "AndroidKit"),
                .product(name: "Accessibility", package: "AndroidKit"),
            ] + (swiftJava ? [
                // Linked into libmain.so, as collect-libs.sh packages only the Swift SDK's and the NDK's libraries.
                .product(name: "SwiftJavaStatic", package: "swift-java", condition: .when(platforms: [.android])),
            ] : []),
            swiftSettings: [.swiftLanguageMode(.v5)],
            // NativeActivity loads the app as a shared library (libmain.so) and calls its `main`.
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-shared"], .when(platforms: [.android]))]
        ),
    ]
)
