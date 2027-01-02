// swift-tools-version: 6.0
// Packs an app's iOS resources (Info.plist, .lproj folders, asset catalogs and other files) into the APK's assets,
// where AndroidKit's UIKit and `Bundle.main` find them on Android. Scripts/package-gradle.sh runs it in the build
// container. Kept out of the main package, as it runs on the build machine, not on Android.
import PackageDescription

let package = Package(
    name: "BundlePacker",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "BundlePacker", targets: ["BundlePacker"]),
        // For Fuzz/, which fuzzes its string-table readers.
        .library(name: "BundlePackerCore", targets: ["BundlePackerCore"]),
    ],
    targets: [
        .target(name: "BundlePackerCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "BundlePacker", dependencies: ["BundlePackerCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "BundlePackerTests", dependencies: ["BundlePackerCore"]),
    ]
)
