// swift-tools-version: 6.0
// HelloUIKit: plain UIKit code, built for Android against AndroidKit. `make apk` packages it.
import PackageDescription

let package = Package(
    name: "HelloUIKit",
    dependencies: [.package(name: "AndroidKit", path: "../..")],
    targets: [
        .executableTarget(
            name: "HelloUIKit",
            dependencies: [
                .product(name: "UIKit", package: "AndroidKit"),
                .product(name: "UIKitThemes", package: "AndroidKit"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)],
            // NativeActivity loads the app as a shared library (libmain.so) and calls its `main`.
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-shared"], .when(platforms: [.android]))]
        ),
    ]
)
