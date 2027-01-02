// swift-tools-version: 6.0
// Compiles Interface Builder documents (.xib, .storyboard) into Swift that builds the same objects with
// AndroidKit's UIKit, as Android has no nib loader or ObjC runtime. Runs on macOS and Linux, at build time on
// the host; kept out of the main package so Android builds don't build it.
import PackageDescription

let package = Package(
    name: "IBCodegen",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ibcodegen", targets: ["ibcodegen"]),
        // For Tools/ObjCMigrate, which rewrites outlets the same way.
        .library(name: "IBCodegenCore", targets: ["IBCodegenCore"]),
    ],
    targets: [
        .target(name: "IBCodegenCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "ibcodegen", dependencies: ["IBCodegenCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "IBCodegenTests", dependencies: ["IBCodegenCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
