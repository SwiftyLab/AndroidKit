// swift-tools-version: 6.0
// FrameworksDemo: a smoke test of AndroidKit's frameworks other than UIKit (linking every one of them), as plain iOS code, for an emulator or
// device. `make run EXAMPLE=FrameworksDemo` builds, packages and launches it (see docs/examples.md).
import PackageDescription

let package = Package(
    name: "FrameworksDemo",
    dependencies: [.package(name: "AndroidKit", path: "../..")],
    targets: [
        .executableTarget(
            name: "FrameworksDemo",
            dependencies: [
                .product(name: "UIKit", package: "AndroidKit"),
                .product(name: "OSLog", package: "AndroidKit"),
                .product(name: "CryptoKit", package: "AndroidKit"),
                .product(name: "CommonCrypto", package: "AndroidKit"),
                .product(name: "Security", package: "AndroidKit"),
                .product(name: "CoreLocation", package: "AndroidKit"),
                .product(name: "MapKit", package: "AndroidKit"),
                .product(name: "UserNotifications", package: "AndroidKit"),
                .product(name: "WebKit", package: "AndroidKit"),
                .product(name: "SafariServices", package: "AndroidKit"),
                .product(name: "SwiftUI", package: "AndroidKit"),
                .product(name: "Photos", package: "AndroidKit"),
                .product(name: "PhotosUI", package: "AndroidKit"),
                .product(name: "AVFoundation", package: "AndroidKit"),
                .product(name: "AVKit", package: "AndroidKit"),
                .product(name: "Network", package: "AndroidKit"),
                // The rest, so a release build links every framework (see LinkedFrameworks.swift).
                .product(name: "UIKitThemes", package: "AndroidKit"),
                .product(name: "Combine", package: "AndroidKit"),
                .product(name: "ObjectiveC", package: "AndroidKit"),
                .product(name: "zlib", package: "AndroidKit"),
                .product(name: "Compression", package: "AndroidKit"),
                .product(name: "OpenGLES", package: "AndroidKit"),
                .product(name: "GLKit", package: "AndroidKit"),
                .product(name: "AppIntents", package: "AndroidKit"),
                .product(name: "Intents", package: "AndroidKit"),
                .product(name: "WidgetKit", package: "AndroidKit"),
                .product(name: "CoreSpotlight", package: "AndroidKit"),
                .product(name: "Messages", package: "AndroidKit"),
                .product(name: "UserNotificationsUI", package: "AndroidKit"),
                .product(name: "LocalAuthentication", package: "AndroidKit"),
                .product(name: "PassKit", package: "AndroidKit"),
                .product(name: "MessageUI", package: "AndroidKit"),
                .product(name: "StoreKit", package: "AndroidKit"),
                .product(name: "Contacts", package: "AndroidKit"),
                .product(name: "ContactsUI", package: "AndroidKit"),
                .product(name: "EventKit", package: "AndroidKit"),
                .product(name: "EventKitUI", package: "AndroidKit"),
                .product(name: "CoreImage", package: "AndroidKit"),
                .product(name: "CoreMedia", package: "AndroidKit"),
                .product(name: "CoreTelephony", package: "AndroidKit"),
                .product(name: "DeviceCheck", package: "AndroidKit"),
                .product(name: "AppTrackingTransparency", package: "AndroidKit"),
                .product(name: "AdSupport", package: "AndroidKit"),
                .product(name: "MetricKit", package: "AndroidKit"),
                .product(name: "DeclaredAgeRange", package: "AndroidKit"),
                .product(name: "Accessibility", package: "AndroidKit"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)],
            // NativeActivity loads the app as a shared library (libmain.so) and calls its `main`.
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-shared"], .when(platforms: [.android]))]
        ),
    ]
)
