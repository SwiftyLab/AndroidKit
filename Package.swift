// swift-tools-version: 6.0
// AndroidKit: iOS APIs for Swift on Android, starting with UIKit. Builds for Android (and Linux, for tests) only; on a
// Mac, run everything through the Makefile, which uses the Android build container (see README).
import PackageDescription

/// Frameworks whose types UIKit's API mentions but Android lacks: modules of placeholder types, generated.
let placeholderModules = [
    "CoreImage", "CoreData", "CoreLocation", "CoreText", "LinkPresentation", "UniformTypeIdentifiers",
    "UserNotifications", "Symbols", "DeveloperToolsSupport",
]

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]
/// The CPU drawing code (paths, glyphs, color emoji, the software compositor) takes seconds a frame unoptimized.
/// The Makefile sets ANDROIDKIT_OPTIMIZE_DEBUG=1 to compile it with -O in debug builds too. Without it the
/// manifest has no unsafeFlags, which SwiftPM refuses in remote (URL) dependencies.
let optimizedInDebug: [SwiftSetting] = Context.environment["ANDROIDKIT_OPTIMIZE_DEBUG"] == "1"
    ? [.unsafeFlags(["-O"], .when(configuration: .debug))] : []

let package = Package(
    name: "AndroidKit",
    products: [
        .library(name: "UIKit", targets: ["UIKit"]),
        // Themes after phone makers' own looks.
        .library(name: "UIKitThemes", targets: ["UIKitThemes"]),
    ],
    targets: [
        .target(name: "Rasterizer", swiftSettings: optimizedInDebug),
        .target(
            name: "CFreeType",
            exclude: ["freetype/src", "LICENSE.TXT", "FTL.TXT", "README.md"],
            cSettings: [.define("FT2_BUILD_LIBRARY")]
        ),
        .target(
            name: "CAndroidNDK",
            linkerSettings: [
                .linkedLibrary("android", .when(platforms: [.android])),
                .linkedLibrary("log", .when(platforms: [.android])),
                .linkedLibrary("jnigraphics", .when(platforms: [.android])),
            ]
        ),
        .target(name: "CVulkan", linkerSettings: [.linkedLibrary("vulkan", .when(platforms: [.android]))]),
        .target(
            name: "CHarfBuzz",
            exclude: ["harfbuzz", "COPYING", "README.md"],
            cxxSettings: [
                .headerSearchPath("harfbuzz"),
                // Map font files rather than reading the whole of each into memory.
                .define("HAVE_MMAP"), .define("HAVE_SYS_MMAN_H"), .define("HAVE_UNISTD_H"),
            ]
        ),
        .target(name: "Compositor", dependencies: ["Rasterizer"], swiftSettings: optimizedInDebug),
        .target(name: "UIKitPlatform", dependencies: ["Compositor", "Rasterizer"], swiftSettings: swift5),
        .target(name: "VulkanRenderer", dependencies: ["CVulkan", "CAndroidNDK", "Compositor", "Rasterizer"], swiftSettings: swift5),
        // Services that need Android's Java APIs (insets, key characters, clipboard, accessibility), through JNI.
        .target(name: "AndroidJNIServices", dependencies: ["UIKitPlatform", "CAndroidNDK"], swiftSettings: swift5),
        .target(
            name: "NDKPlatform",
            dependencies: [
                "UIKitPlatform", "CAndroidNDK", "Compositor", "Rasterizer",
                .target(name: "VulkanRenderer", condition: .when(platforms: [.android])),
                .target(name: "AndroidJNIServices", condition: .when(platforms: [.android])),
            ],
            swiftSettings: swift5
        ),
        .target(name: "TextEngine", dependencies: ["CFreeType", "CHarfBuzz", "Rasterizer"], swiftSettings: optimizedInDebug),
        .target(name: "CoreGraphics", dependencies: ["Rasterizer"], swiftSettings: swift5 + optimizedInDebug),
        .target(name: "UIKitFoundationShims", dependencies: ["UniformTypeIdentifiers"], swiftSettings: swift5),
        .target(name: "QuartzCore", dependencies: ["CoreGraphics", "UIKitFoundationShims", "Compositor"], swiftSettings: swift5),
        .target(
            name: "UIKit",
            dependencies: [
                "CoreGraphics", "QuartzCore", "UIKitFoundationShims", "UIKitPlatform", "Compositor", "Rasterizer", "TextEngine",
                .target(name: "NDKPlatform", condition: .when(platforms: [.android])),
            ] + placeholderModules.map { .target(name: $0) },
            swiftSettings: swift5
        ),
        .target(name: "UIKitThemes", dependencies: ["UIKit"], swiftSettings: swift5),
        .testTarget(name: "RasterizerTests", dependencies: ["Rasterizer"]),
        .testTarget(name: "CompositorTests", dependencies: ["Compositor"]),
        .testTarget(name: "TextEngineTests", dependencies: ["TextEngine"]),
        .testTarget(name: "UIKitTests", dependencies: ["UIKit", "UIKitThemes"], swiftSettings: swift5),
    ] + placeholderModules.map { .target(name: $0, path: "Sources/\($0)", swiftSettings: swift5) },
    cxxLanguageStandard: .cxx17
)
