// swift-tools-version: 6.0
// FrameworksDemo: a smoke test of AndroidKit's frameworks other than UIKit, as plain iOS code, for an emulator or
// device. `make run EXAMPLE=FrameworksDemo` builds, packages and launches it (see the README's Examples section).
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
            ],
            swiftSettings: [.swiftLanguageMode(.v5)],
            // NativeActivity loads the app as a shared library (libmain.so) and calls its `main`.
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-shared"], .when(platforms: [.android]))]
        ),
    ]
)
