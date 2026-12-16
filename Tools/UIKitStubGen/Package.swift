// swift-tools-version: 6.0
// Generates the UIKit API surface for Android from the iOS SDK's symbol graphs. macOS only: it needs
// Xcode's iOS SDK. Kept out of the main package so Android builds don't fetch swift-syntax.
import PackageDescription

let package = Package(
    name: "UIKitStubGen",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "600.0.0"..<"700.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "UIKitStubGen",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "UIKitStubGenTests", dependencies: ["UIKitStubGen"]),
    ]
)
