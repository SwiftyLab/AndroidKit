// swift-tools-version: 6.0
// AndroidKit: iOS APIs for Swift on Android, starting with UIKit. Builds for Android (and Linux, for tests) only; on a
// Mac, run everything through the Makefile, which uses the Android build container (see docs/getting-started.md).
import CompilerPluginSupport
import PackageDescription

/// Frameworks whose types UIKit's API mentions but Android lacks: modules of placeholder types, generated.
let placeholderModules = [
    "CoreData", "CoreLocation", "CoreText", "LinkPresentation", "UniformTypeIdentifiers",
    "UserNotifications", "Symbols", "DeveloperToolsSupport",
]
/// What the placeholder modules that are implemented by hand need.
let placeholderDependencies: [String: [Target.Dependency]] = [
    // The platform's location services (UIKitPlatform's LocationServices.swift), not UIKit, and Contacts for
    // placemarks' `postalAddress`.
    "CoreLocation": ["Contacts", "UIKitPlatform", "UIKitFoundationShims"],
    "UserNotifications": ["CoreLocation", "UniformTypeIdentifiers", "UIKitPlatform", "UIKitFoundationShims"],
    "LinkPresentation": ["UIKitFoundationShims", "CoreGraphics"],
    // They re-export Foundation and UIKitFoundationShims, as iOS's re-export Foundation.
    "CoreData": ["UIKitFoundationShims", "Combine"],
    "Symbols": ["UIKitFoundationShims"],
    // The plugin of the `#Preview` macros that UIKit, SwiftUI and WidgetKit declare over this module's types.
    "DeveloperToolsSupport": ["DeveloperToolsSupportMacros"],
    // Lines and frames in CoreGraphics' geometry; UIKit installs the text engine that sets them.
    // Fonts on TextEngine (FreeType and HarfBuzz) and the platform's font files.
    "CoreText": ["CoreGraphics", "TextEngine", "UIKitPlatform"],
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
        // Frameworks below UIKit that apps import: unified logging, hashing and reactive streams.
        .library(name: "OSLog", targets: ["OSLog", "os"]),
        .library(name: "CryptoKit", targets: ["CryptoKit"]),
        .library(name: "Combine", targets: ["Combine"]),
        // Stand-ins for `#selector` and `@objc` target-action, which need the Objective-C runtime.
        .library(name: "ObjectiveC", targets: ["ObjectiveC"]),
        // C libraries apps import on iOS: CommonCrypto's ciphers and digests (on swift-crypto), and the system zlib.
        .library(name: "CommonCrypto", targets: ["CommonCrypto"]),
        .library(name: "zlib", targets: ["zlib"]),
        // Apple's Compression library's C API (zlib's raw DEFLATE).
        .library(name: "Compression", targets: ["Compression"]),
        // OpenGL ES 3.0 over EGL (EAGLContext and the GL calls), and GLKit's math, views and texture loading on it.
        .library(name: "OpenGLES", targets: ["OpenGLES"]),
        .library(name: "GLKit", targets: ["GLKit"]),
        // Location, geocoding and region monitoring on android.location.
        .library(name: "CoreLocation", targets: ["CoreLocation"]),
        // Maps: MapKit's geometry, a map view on raster tiles, and snapshots of it.
        .library(name: "MapKit", targets: ["MapKit"]),
        // Local notifications over Android's, and a hook for a push service.
        .library(name: "UserNotifications", targets: ["UserNotifications", "UserNotificationsUI"]),
        // Declarative UI on top of UIKit and QuartzCore.
        .library(name: "SwiftUI", targets: ["SwiftUI"]),
        // App extension and system integration frameworks Android has no counterpart for: they compile, and do
        // nothing (see docs/frameworks/app-extensions.md).
        .library(name: "AppIntents", targets: ["AppIntents"]),
        .library(name: "Intents", targets: ["Intents"]),
        .library(name: "WidgetKit", targets: ["WidgetKit"]),
        .library(name: "CoreSpotlight", targets: ["CoreSpotlight"]),
        .library(name: "Messages", targets: ["Messages"]),
        .library(name: "UserNotificationsUI", targets: ["UserNotificationsUI"]),
        // Keychain items (SecItem) encrypted with an Android Keystore key, and secure random bytes.
        .library(name: "Security", targets: ["Security"]),
        // Whether the device can authenticate its owner, and the context Security and CryptoKit keys take.
        .library(name: "LocalAuthentication", targets: ["LocalAuthentication"]),
        // Web pages: web views, and the browser's in-app tab. Both build on UIKit.
        .library(name: "WebKit", targets: ["WebKit"]),
        .library(name: "SafariServices", targets: ["SafariServices"]),
        // System apps and services, on Android's intents and providers: payments, mail and messages, reviews,
        // contacts and the calendar.
        .library(name: "PassKit", targets: ["PassKit"]),
        .library(name: "MessageUI", targets: ["MessageUI"]),
        .library(name: "StoreKit", targets: ["StoreKit"]),
        .library(name: "Contacts", targets: ["Contacts"]),
        .library(name: "ContactsUI", targets: ["ContactsUI"]),
        .library(name: "EventKit", targets: ["EventKit"]),
        .library(name: "EventKitUI", targets: ["EventKitUI"]),
        // Media: image filters, time values, playback and capture permission, the photo library and its picker.
        .library(name: "CoreImage", targets: ["CoreImage"]),
        .library(name: "CoreMedia", targets: ["CoreMedia"]),
        .library(name: "AVFoundation", targets: ["AVFoundation"]),
        .library(name: "AVKit", targets: ["AVKit"]),
        .library(name: "Photos", targets: ["Photos"]),
        .library(name: "PhotosUI", targets: ["PhotosUI"]),
        // System frameworks: the network path and carrier, with swappable providers for device attestation,
        // tracking consent, the advertising ID and age ranges, and MetricKit (exit records and daily reports).
        .library(name: "Network", targets: ["Network"]),
        .library(name: "CoreTelephony", targets: ["CoreTelephony"]),
        .library(name: "DeviceCheck", targets: ["DeviceCheck"]),
        .library(name: "AppTrackingTransparency", targets: ["AppTrackingTransparency"]),
        .library(name: "AdSupport", targets: ["AdSupport"]),
        .library(name: "MetricKit", targets: ["MetricKit"]),
        .library(name: "DeclaredAgeRange", targets: ["DeclaredAgeRange"]),
        .library(name: "Accessibility", targets: ["Accessibility"]),
    ],
    dependencies: [
        // Only the macros use it (ObjectiveC's, SwiftUI's, AppIntents' and others'); it's built for the host.
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "600.0.0"..<"700.0.0"),
        // CryptoKit's API on BoringSSL, from Apple; AndroidKit's CryptoKit module re-exports it. Below 5.0: from 5.0,
        // swift-crypto re-exports any `CryptoKit` module it can see (`#if canImport(CryptoKit)`), and AndroidKit's is
        // in the same build folder, so an incremental rebuild of swift-crypto fails with a circular dependency. 4.x
        // always builds its own API on Linux and Android (CRYPTO_IN_SWIFTPM_FORCE_BUILD_API).
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"5.0.0"),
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
        // AAudio and the media codecs, for AVFoundation's audio engine, players, recorder and asset reader and writer.
        .target(
            name: "CAndroidMedia",
            linkerSettings: [
                .linkedLibrary("aaudio", .when(platforms: [.android])),
                .linkedLibrary("mediandk", .when(platforms: [.android])),
            ]
        ),
        .target(
            name: "CGLES",
            linkerSettings: [.linkedLibrary("EGL", .when(platforms: [.android])), .linkedLibrary("GLESv3", .when(platforms: [.android]))]
        ),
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
        // Empty stand-ins for Swift Testing's cross-import overlays, which exist only in Apple's toolchains, so that
        // test files can import Testing beside a plain `import UIKit` (see Sources/_Testing_UIKit/Overlay.swift).
        .target(name: "_Testing_CoreGraphics"),
        .target(name: "_Testing_UIKit"),
        .target(name: "_Testing_CoreImage"),
        .target(name: "CoreGraphics", dependencies: ["Rasterizer", "_Testing_CoreGraphics"], swiftSettings: swift5 + optimizedInDebug),
        // Foundation's `#bundle` macro, implemented in a library for the same reason as ObjectiveC's macros.
        .target(
            name: "UIKitFoundationShimsMacrosCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ]
        ),
        .macro(
            name: "UIKitFoundationShimsMacros",
            dependencies: [
                "UIKitFoundationShimsMacrosCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        .target(
            name: "UIKitFoundationShims", dependencies: ["UniformTypeIdentifiers", "UIKitFoundationShimsMacros"],
            swiftSettings: swift5
        ),
        .target(name: "QuartzCore", dependencies: ["CoreGraphics", "CoreText", "UIKitFoundationShims", "Compositor"], swiftSettings: swift5),
        .target(
            name: "UIKit",
            dependencies: [
                "CoreGraphics", "QuartzCore", "UIKitFoundationShims", "UIKitPlatform", "Compositor", "Rasterizer", "TextEngine", "_Testing_UIKit",
                // Re-exported, as iOS's UIKit (through Foundation) makes ObservableObject and @Published visible.
                "Combine",
                "Security",
                "CoreImage",
                .target(name: "NDKPlatform", condition: .when(platforms: [.android])),
            ] + placeholderModules.map { .target(name: $0) },
            swiftSettings: swift5
        ),
        .target(name: "UIKitThemes", dependencies: ["UIKit"], swiftSettings: swift5),
        .target(name: "UserNotificationsUI", dependencies: ["UserNotifications", "UIKit"], swiftSettings: swift5),
        // SwiftUI for `WebView` and its modifiers, which iOS has in WebKit's SwiftUI overlay.
        .target(name: "WebKit", dependencies: ["UIKit", "UIKitPlatform", "Network", "SwiftUI"], swiftSettings: swift5),
        .target(name: "SafariServices", dependencies: ["UIKit", "UIKitPlatform", "WebKit"], swiftSettings: swift5),
        .target(
            name: "OSLog",
            dependencies: ["CAndroidNDK"],
            // OSLog imports CAndroidNDK @_implementationOnly; this checks that's safe without library evolution.
            swiftSettings: [.enableExperimentalFeature("CheckImplementationOnly")]
        ),
        // `import os.log`: OSSubmodules is only a module map, of a C module `os` with the submodule `log`, whose Swift
        // overlay is the `os` module (see Sources/OSSubmodules/include/module.modulemap).
        .target(name: "OSSubmodules"),
        .target(name: "os", dependencies: ["OSLog", "OSSubmodules"]),
        // Lifetimes: for the span accessors (`SymmetricKey.bytes`, `Nonce.bytes`), whose results borrow the value.
        .target(
            // Security and LocalAuthentication for the Secure Enclave keys, which keep their private part in the
            // Android Keystore and take a `SecAccessControl` and an `LAContext`.
            name: "CryptoKit", dependencies: [.product(name: "Crypto", package: "swift-crypto"), "Security", "LocalAuthentication"],
            swiftSettings: [.enableExperimentalFeature("Lifetimes")]
        ),
        .target(name: "Combine", swiftSettings: swift5),
        // The macros are in a library so that no test target depends on the macro target: SwiftPM builds such a
        // test target, and all it depends on, for the build machine too.
        .target(
            name: "ObjectiveCMacrosCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                // SwiftSyntaxBuilder's interface imports SwiftParser publicly, so compiling this target loads it.
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
            ]
        ),
        .macro(
            name: "ObjectiveCMacros",
            dependencies: [
                "ObjectiveCMacrosCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        // Named as Apple's module, so `import ObjectiveC` is the same line on iOS and Android. `canImport(ObjectiveC)`
        // is then true on Android too (also in packages that don't depend on it, as SwiftPM shares one build folder),
        // so code that means "has the Objective-C runtime" checks `_runtime(_ObjC)`. No dependency checks
        // `canImport(ObjectiveC)` (swift-syntax, swift-crypto, swift-asn1).
        .target(name: "ObjectiveC", dependencies: ["ObjectiveCMacros", "UIKitFoundationShims"], swiftSettings: swift5),
        // `CommonCrypto` is a C module (CCCrypt, CC_SHA256, CCHmac, ...) whose functions CommonCryptoSupport
        // implements in Swift on swift-crypto. It's a C module, not a Swift one, so that swift-crypto's own
        // `#if canImport(CommonCrypto)` can't see it in the shared build folder.
        .target(
            name: "CommonCryptoSupport",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "_CryptoExtras", package: "swift-crypto"),
            ]
        ),
        .target(name: "CommonCrypto", dependencies: ["CommonCryptoSupport"]),
        // `import zlib`: Android's SDK has a zlib module already; on Linux it comes from CZlib, over the system's.
        .systemLibrary(name: "CZlib", path: "Sources/CZlib"),
        .target(name: "zlib", dependencies: [.target(name: "CZlib", condition: .when(platforms: [.linux]))]),
        .target(name: "Compression", dependencies: ["zlib"]),
        // EAGLContext over EGL, and the GL calls (Android only).
        .target(name: "OpenGLES", dependencies: ["CGLES"]),
        // UIKit for GLKView and GLKViewController (and CoreGraphics for the CFAllocator GLKMatrixStackCreate
        // takes), UIKitPlatform for the Android surface a GLKView shows its drawing in.
        .target(name: "GLKit", dependencies: ["OpenGLES", "CoreGraphics", "Rasterizer", "UIKit", "UIKitPlatform"], swiftSettings: swift5),
        // MapKit depends on SwiftUI for SwiftUI's `Map`, which iOS has in a cross-import overlay SwiftPM can't make.
        .target(name: "MapKit", dependencies: ["UIKit", "CoreLocation", "Contacts", "SwiftUI"], swiftSettings: swift5),
        // `#Preview` and `@Previewable`, implemented in a library for the same reason as ObjectiveC's macros.
        .target(
            name: "DeveloperToolsSupportMacrosCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ]
        ),
        .macro(
            name: "DeveloperToolsSupportMacros",
            dependencies: [
                "DeveloperToolsSupportMacrosCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        // SwiftUI's `@Entry` macro, implemented in a library for the same reason as ObjectiveC's.
        .target(
            name: "SwiftUIMacrosCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
            ]
        ),
        .macro(
            name: "SwiftUIMacros",
            dependencies: [
                "SwiftUIMacrosCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        .target(name: "SwiftUI", dependencies: ["UIKit", "Combine", "Accessibility", "Symbols", "SwiftUIMacros"], swiftSettings: swift5),
        .target(name: "CoreSpotlight", dependencies: ["UniformTypeIdentifiers", "UIKitFoundationShims"], swiftSettings: swift5),
        // The schema, entity property and union value macros, implemented in a library for the same reason as
        // ObjectiveC's. The macro target has iOS's module name, which the macro declarations name.
        .target(
            name: "AppIntentsMacrosCore",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
            ]
        ),
        .macro(
            name: "AppIntentsMacros",
            dependencies: [
                "AppIntentsMacrosCore",
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        .target(
            name: "AppIntents",
            // SwiftUI for the snippet-view forms that take `View`s and `@ViewBuilder` closures, CoreLocation for
            // place parameters (`CLPlacemark`).
            dependencies: [
                "CoreLocation", "CoreSpotlight", "SwiftUI", "UIKitFoundationShims", "UniformTypeIdentifiers",
                "AppIntentsMacros",
            ],
            swiftSettings: swift5
        ),
        // CoreLocation and Contacts for reservations' places (`CLPlacemark(location:name:postalAddress:)`).
        .target(
            name: "Intents",
            dependencies: [
                "Contacts", "CoreGraphics", "CoreLocation", "EventKit", "ObjectiveC", "UIKitFoundationShims", "UIKitPlatform",
                "UserNotifications",
            ],
            swiftSettings: swift5
        ),
        // SwiftUI for `Widget`, `StaticConfiguration` and the widget view modifiers, AppIntents for the widgets App Intents
        // configure (`AppIntentConfiguration`).
        .target(name: "WidgetKit", dependencies: ["AppIntents", "Intents", "SwiftUI", "UIKitFoundationShims"], swiftSettings: swift5),
        .target(name: "Messages", dependencies: ["UIKit"], swiftSettings: swift5),
        .target(
            name: "Security",
            // CoreGraphics for `CFAllocator` and `kCFAllocatorDefault` (re-exported one by one, as CoreGraphics
            // isn't otherwise part of Security), _CryptoExtras for RSA keys, UIKitPlatform for the system's password
            // manager (shared web credentials).
            dependencies: [
                "CAndroidNDK", "CoreGraphics", "UIKitPlatform", .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "_CryptoExtras", package: "swift-crypto"),
            ],
            // Security imports CAndroidNDK @_implementationOnly, so its clients don't need that module map.
            swiftSettings: swift5 + [.enableExperimentalFeature("CheckImplementationOnly")]
        ),
        // On UIKitPlatform's `BiometricPromptService` (BiometricPrompt, which NDKPlatform provides through
        // AndroidJNIServices' Java helpers), and Security's queries of the lock screen and biometrics without it;
        // Combine for the context's `ObservableObject` conformance.
        .target(name: "LocalAuthentication", dependencies: ["Security", "Combine", "UIKitPlatform"], swiftSettings: swift5),
        // On UIKitPlatform's `SystemAppServices`, which NDKPlatform provides through AndroidJNIServices' Java helpers.
        .target(name: "PassKit", dependencies: ["UIKit", "Contacts", "UIKitPlatform", "zlib"], swiftSettings: swift5),
        .target(name: "MessageUI", dependencies: ["UIKit", "UIKitPlatform", "Messages"], swiftSettings: swift5),
        // _CryptoExtras checks Google Play Billing's RSA signatures.
        .target(
            name: "StoreKit",
            dependencies: ["UIKit", "UIKitPlatform", "CryptoKit", .product(name: "_CryptoExtras", package: "swift-crypto")],
            swiftSettings: swift5
        ),
        .target(name: "Contacts", dependencies: ["UIKitPlatform", "UIKitFoundationShims"], swiftSettings: swift5),
        // SwiftUI for ContactAccessButton, a SwiftUI view, and the contact access modifiers on View.
        .target(name: "ContactsUI", dependencies: ["Contacts", "UIKit", "UIKitPlatform", "SwiftUI"], swiftSettings: swift5),
        .target(name: "EventKit", dependencies: ["CoreGraphics", "CoreLocation", "UIKitPlatform", "UIKitFoundationShims"], swiftSettings: swift5),
        .target(name: "EventKitUI", dependencies: ["EventKit", "UIKit", "UIKitPlatform"], swiftSettings: swift5),
        // Core Image's filters, in software on CoreGraphics bitmaps; JPEG and PNG files through the platform's encoder.
        .target(name: "CoreImage", dependencies: ["CoreGraphics", "Rasterizer", "UIKitPlatform", "UIKitFoundationShims", "_Testing_CoreImage"], swiftSettings: swift5 + optimizedInDebug),
        .target(name: "CoreMedia", dependencies: ["CoreGraphics", "UIKitFoundationShims"], swiftSettings: swift5),
        // The media frameworks that draw or present (AVPlayerLayer, the pickers) sit on UIKit, unlike the modules above.
        // AVFoundation imports CAndroidMedia @_implementationOnly, so its clients don't need that module map.
        .target(
            name: "AVFoundation", dependencies: ["CoreMedia", "UIKit", "UIKitPlatform", "CAndroidMedia"],
            swiftSettings: swift5 + [.enableExperimentalFeature("CheckImplementationOnly")]
        ),
        .target(name: "AVKit", dependencies: ["AVFoundation", "UIKit", "UIKitPlatform"], swiftSettings: swift5),
        .target(name: "Photos", dependencies: ["AVFoundation", "CoreLocation", "UIKit", "UIKitPlatform"], swiftSettings: swift5),
        .target(name: "PhotosUI", dependencies: ["Photos", "AVFoundation", "UIKit", "UIKitPlatform"], swiftSettings: swift5),
        // Security because iOS's Network brings it (OSStatus in `NWError.tls`).
        .target(name: "Network", dependencies: ["UIKitPlatform", "Security"]),
        .target(name: "CoreTelephony", dependencies: ["UIKitPlatform", "UIKitFoundationShims"]),
        // Security for the Android Keystore's key attestation, which App Attest is made on, and UIKitPlatform for the Play
        // Integrity bridge.
        .target(
            name: "DeviceCheck",
            dependencies: ["UIKitFoundationShims", "UIKitPlatform", "Security", .product(name: "Crypto", package: "swift-crypto")]
        ),
        .target(name: "AppTrackingTransparency", dependencies: ["UIKitFoundationShims", "UIKitPlatform"]),
        .target(name: "AdSupport", dependencies: ["UIKitFoundationShims", "UIKitPlatform"]),
        // `os` because iOS's MetricKit re-exports it.
        // UIKitPlatform for the exit records Android keeps (AppExitServices).
        .target(name: "MetricKit", dependencies: ["UIKitFoundationShims", "os", "UIKitPlatform"]),
        .target(name: "DeclaredAgeRange", dependencies: ["UIKit", "SwiftUI", "UIKitPlatform"], swiftSettings: swift5),
        .target(name: "Accessibility", dependencies: ["UIKit", "UIKitPlatform"], swiftSettings: swift5),
        .testTarget(name: "RasterizerTests", dependencies: ["Rasterizer"]),
        .testTarget(name: "CompositorTests", dependencies: ["Compositor"]),
        .testTarget(name: "TextEngineTests", dependencies: ["TextEngine"]),
        .testTarget(name: "OSLogTests", dependencies: ["OSLog", "os"]),
        .testTarget(name: "CryptoKitTests", dependencies: ["CryptoKit", "LocalAuthentication", "Security", "UIKitPlatform"]),
        .testTarget(name: "CombineTests", dependencies: ["Combine"], swiftSettings: swift5),
        .testTarget(name: "ObjectiveCTests", dependencies: ["ObjectiveC"]),
        .testTarget(name: "CommonCryptoTests", dependencies: ["CommonCrypto", "zlib"]),
        .testTarget(name: "CompressionTests", dependencies: ["Compression", "zlib"]),
        .testTarget(name: "GLKitTests", dependencies: ["GLKit", "UIKitPlatform"], swiftSettings: swift5),
        .testTarget(name: "SecurityTests", dependencies: ["Security", "CoreGraphics", "UIKitPlatform", .product(name: "Crypto", package: "swift-crypto")]),
        .testTarget(
            name: "ObjectiveCMacrosTests",
            dependencies: [
                "ObjectiveCMacrosCore",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
                // Imported by SelectorTargetMacroTests.swift.
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
            ]
        ),
        .testTarget(name: "CoreLocationTests", dependencies: ["CoreLocation", "Contacts", "UIKitPlatform"], swiftSettings: swift5),
        .testTarget(name: "MapKitTests", dependencies: ["MapKit", "Contacts", "UIKitPlatform"], swiftSettings: swift5),
        .testTarget(name: "UserNotificationsTests", dependencies: ["UserNotifications"], swiftSettings: swift5),
        // Frameworks whose tests are UIKit suites (WebKit, SafariServices and others): they share UIKit's one app and window state.
        .testTarget(name: "UIKitTests", dependencies: ["UIKit", "UIKitThemes", "UserNotificationsUI", "WebKit", "SafariServices", "PassKit", "MessageUI", "StoreKit", "ContactsUI", "EventKitUI", "AVFoundation", "AVKit", "Photos", "PhotosUI"], swiftSettings: swift5),
        .testTarget(name: "SwiftUITests", dependencies: ["SwiftUI", "MapKit"], swiftSettings: swift5),
        // In the Swift 6 language mode, to check SwiftUI's isolation as Swift 6 apps see it.
        .testTarget(name: "SwiftUIIsolationTests", dependencies: ["SwiftUI"]),
        .testTarget(
            name: "SwiftUIMacrosTests",
            dependencies: [
                "SwiftUIMacrosCore",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
        .testTarget(
            name: "UIKitFoundationShimsMacrosTests",
            dependencies: [
                "UIKitFoundationShimsMacrosCore",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
        .testTarget(
            name: "DeveloperToolsSupportMacrosTests",
            dependencies: [
                "DeveloperToolsSupportMacrosCore",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
        // Previews in files that import only UIKit.
        .testTarget(name: "DeveloperToolsSupportTests", dependencies: ["UIKit", "DeveloperToolsSupport"], swiftSettings: swift5),
        .testTarget(name: "CoreSpotlightTests", dependencies: ["CoreSpotlight"]),
        .testTarget(name: "AppIntentsTests", dependencies: ["AppIntents", "CoreSpotlight", "SwiftUI"]),
        .testTarget(
            name: "AppIntentsMacrosTests",
            dependencies: [
                "AppIntentsMacrosCore",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
                // MacroSpec, for the conformances a test's type lacks.
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
            ]
        ),
        .testTarget(name: "IntentsTests", dependencies: ["Intents", "Contacts", "CoreLocation", "EventKit", "UIKitPlatform"]),
        .testTarget(name: "WidgetKitTests", dependencies: ["WidgetKit", "SwiftUI", "AppIntents"]),
        .testTarget(name: "MessagesTests", dependencies: ["Messages", "UIKitPlatform"], swiftSettings: swift5),
        .testTarget(name: "UserNotificationsUITests", dependencies: ["UserNotificationsUI", "UIKitPlatform"], swiftSettings: swift5),
        // Values and the stores; the controllers' tests are in UIKitTests (they need UIKit's one app).
        .testTarget(
            name: "SystemAppsTests",
            dependencies: ["PassKit", "Contacts", "EventKit", "StoreKit", "zlib", "CryptoKit", "UIKitPlatform",
                           .product(name: "_CryptoExtras", package: "swift-crypto")],
            swiftSettings: swift5
        ),
        .testTarget(name: "CoreImageTests", dependencies: ["CoreImage", "CoreGraphics", "Rasterizer", "UIKitPlatform"], swiftSettings: swift5),
        .testTarget(name: "CoreMediaTests", dependencies: ["CoreMedia"]),
        .testTarget(name: "CoreDataTests", dependencies: ["CoreData"], swiftSettings: swift5),
        // Foundation API Android's Foundation lacks (UIKitFoundationShims), without UIKit.
        .testTarget(name: "UIKitFoundationShimsTests", dependencies: ["UIKitFoundationShims"]),
        // A file per framework that imports only it and uses Foundation's types: iOS's frameworks re-export Foundation.
        .testTarget(
            name: "ReexportTests",
            dependencies: [
                "UIKit", "SwiftUI", "QuartzCore", "CoreGraphics", "CoreLocation", "UserNotifications",
                "UserNotificationsUI", "PassKit", "Contacts", "ContactsUI", "EventKit", "EventKitUI", "CoreMedia",
                "CoreImage", "AVFoundation", "AVKit", "Photos", "PhotosUI", "CoreTelephony", "DeviceCheck",
                "AppTrackingTransparency", "AdSupport", "MetricKit", "Accessibility", "AppIntents", "Intents",
                "WidgetKit", "CoreSpotlight", "Messages", "MessageUI", "StoreKit", "SafariServices", "WebKit",
                "MapKit", "LinkPresentation", "UniformTypeIdentifiers", "CoreData", "Symbols", "OSLog", "os",
                "CoreText", "DeveloperToolsSupport", "Compression", "DeclaredAgeRange", "GLKit", "Security", "Combine",
                "Network", "OpenGLES", "LocalAuthentication",
            ],
            swiftSettings: swift5
        ),
        .testTarget(
            name: "SystemFrameworksTests",
            dependencies: [
                "Network", "CoreTelephony", "DeviceCheck", "AppTrackingTransparency", "AdSupport", "MetricKit",
                "DeclaredAgeRange", "Accessibility", "UIKit", "UIKitPlatform", "SwiftUI", "Symbols",
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            swiftSettings: swift5
        ),
    ] + placeholderModules.map {
        .target(name: $0, dependencies: placeholderDependencies[$0] ?? [], path: "Sources/\($0)", swiftSettings: swift5)
    },
    cxxLanguageStandard: .cxx17
)

// Macro expansion runs on the compiler host. Keep its test-only SwiftSyntax dependencies out of the device runner.
if Context.environment["ANDROIDKIT_DEVICE_TESTS"] == "1" {
    package.targets.removeAll { $0.name.hasSuffix("MacrosTests") }
    // Payload conversions run on Android without a VM or access to a device's private providers.
    package.targets.append(.testTarget(name: "AndroidJNIServicesTests", dependencies: [
        "AndroidJNIServices", "UIKitPlatform", "NDKPlatform", "Security",
    ]))
    // adb shell has no Java VM. EmulatorTests runs the Java-backed assertions inside an activity.
    for target in package.targets where target.name == "SecurityTests" {
        target.swiftSettings = (target.swiftSettings ?? []) + [.define("ANDROIDKIT_ADB_SHELL")]
    }
}
