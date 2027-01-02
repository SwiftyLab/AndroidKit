// swift-tools-version: 6.0
// Reads an iOS app's Xcode project and writes the app's Android/ folder: the Swift package, the scripts that migrate
// and generate its sources, the manifest and the Makefile (see docs/porting-an-app.md). Runs on the Mac, on the host;
// Scripts/setup-app.sh runs it. Kept out of the main package so Android builds don't build it.
import PackageDescription

let package = Package(
    name: "AppSetup",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "app-setup", targets: ["app-setup"]),
    ],
    targets: [
        .target(name: "AppSetupCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "app-setup", dependencies: ["AppSetupCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "AppSetupTests", dependencies: ["AppSetupCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
