// swift-tools-version: 6.0
// Rewrites an iOS app's Swift so it compiles without Objective-C interop, against AndroidKit's ObjectiveC:
// `@objc`, `#selector`, `@objc` protocols with optional requirements, outlets and the selector-taking APIs. Runs
// on macOS and Linux, on the host; kept out of the main package so Android builds don't build it.
import PackageDescription

let package = Package(
    name: "ObjCMigrate",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "objc-migrate", targets: ["objc-migrate"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "600.0.0"..<"700.0.0"),
        // Outlets are rewritten as `ibcodegen strip-outlets` does, so the code IBCodegen generates can set them.
        .package(path: "../IBCodegen"),
    ],
    targets: [
        .target(
            name: "ObjCMigrateCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "IBCodegenCore", package: "IBCodegen"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(name: "objc-migrate", dependencies: ["ObjCMigrateCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "ObjCMigrateTests",
            // `objc-migrate` too, so that its options can be tested on the built tool.
            dependencies: ["ObjCMigrateCore", "objc-migrate", .product(name: "SwiftParser", package: "swift-syntax")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
