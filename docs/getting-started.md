# Getting started

What an app needs, how to add AndroidKit to its package, how to set up the Mac once, and the `make` tasks that build,
test and run the examples.

On this page:

- [Requirements and installation](#requirements-and-installation)
- [Build and run](#build-and-run)
  - [Toolchain setup (macOS)](#toolchain-setup-macos)

## Requirements and installation

Apps need Android 11 (API 30) or newer on arm64, and are built with Swift 6.4.3 and the matching
[Swift SDK for Android](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html).
There's no tagged release yet, so depend on `main`:

```swift
.package(url: "https://github.com/SwiftyLab/AndroidKit.git", branch: "main"),
```

and add the product to your app's target:

```swift
.product(name: "UIKit", package: "AndroidKit", condition: .when(platforms: [.android])),
```

<details>
<summary>Every product, and what each brings along</summary>

Add the product `UIKitThemes` the same way for themes after phone makers' looks (see [Themes](uikit/themes-and-controls.md#themes)). It's optional.

The other frameworks are products of their own, added the same way, each only for the ones the app imports:

```swift
.product(name: "OSLog", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CryptoKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Combine", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "ObjectiveC", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CommonCrypto", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "zlib", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Compression", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "GLKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CoreLocation", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "MapKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "UserNotifications", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "SwiftUI", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "AppIntents", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Intents", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "WidgetKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CoreSpotlight", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Messages", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "UserNotificationsUI", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Security", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "LocalAuthentication", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "WebKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "SafariServices", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "PassKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "MessageUI", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "StoreKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Contacts", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "ContactsUI", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "EventKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "EventKitUI", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CoreImage", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CoreMedia", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "AVFoundation", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "AVKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Photos", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "PhotosUI", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Network", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "CoreTelephony", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "DeviceCheck", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "AppTrackingTransparency", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "AdSupport", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "MetricKit", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "DeclaredAgeRange", package: "AndroidKit", condition: .when(platforms: [.android])),
.product(name: "Accessibility", package: "AndroidKit", condition: .when(platforms: [.android])),
```

`OSLog` holds both the `OSLog` and the `os` modules, and `UserNotifications` both `UserNotifications` and
`UserNotificationsUI`. `UIKit` also brings `Combine` (and the toolchain's `Observation`) and `Security` along, as
iOS's does, and `LinkPresentation` comes with it. `CryptoKit`, `CommonCrypto` and `Security` bring in Apple's
[swift-crypto](https://github.com/apple/swift-crypto) (so does `UIKit`, through `Security`). `ObjectiveC`,
`SwiftUI` and `AppIntents` bring in [swift-syntax](https://github.com/swiftlang/swift-syntax) for their macros; `SwiftUI`
includes `UIKit` and `Combine`, and `AppIntents` and `WidgetKit` include `SwiftUI`. swift-syntax is built for the machine
doing the build, not for Android, and isn't part of the app.

An Android app also needs a manifest, resources and a few Java classes in its APK. Use
[Examples/HelloUIKit](../Examples/HelloUIKit) and [Scripts/package-apk.sh](../Scripts/package-apk.sh) as the
template. An app that uses Android libraries from Maven (AARs), or that has iOS resources (`.lproj` strings, asset
catalogs, `Info.plist`) for `Bundle.main`, packages with Gradle instead: see [Packaging with Gradle](uikit/packaging.md#packaging-with-gradle).

</details>

## Build and run

All builds run in a Docker container (`androidkit-builder:6.4.3`), because the package only builds for
Linux and Android. Its CoreGraphics and QuartzCore shims clash with Apple's, so it doesn't build on macOS.
Run `make` to list every task. The main ones:

<details>
<summary>All <code>make</code> tasks and options</summary>

| Target | What it does |
| --- | --- |
| `make builder` | Downloads the Swift 6.4.3 Android SDK into `Docker/cache/` (checksum-verified) and builds the container image. Run it once. |
| `make build` / `make build-android` | Builds the package for Linux / Android arm64 (`.build/linux`, `.build/android`). |
| `make test` | Runs the tests on Linux. Suites run in parallel, except that those that use UIKit's global state run one test at a time, inside [`SharedStateTests`](../Tests/UIKitTests/SharedStateTests.swift) (put new UIKit suites there too). Every test target runs in one process, so SwiftUI's `SwiftUISharedStateTests` take turns with them through `_SharedStateLock` (in UIKitPlatform); so do MapKitTests' map view suites, SystemFrameworksTests' age range and accessibility suites and UserNotificationsUITests, which make windows and view controllers. Another target whose tests drive UIKit should take it the same way. `FILTER=TextEngineTests` picks a suite or test. `SANITIZE=thread` runs them under ThreadSanitizer, built apart in `.build/thread` (see [Drawing off the main thread](uikit/rendering.md#drawing-off-the-main-thread)). |
| `make example-android` | Builds HelloUIKit for Android without packaging it. |
| `make apk` | Builds HelloUIKit for Android and packages `build/HelloUIKit.apk`. `VALIDATION=1` adds the Vulkan validation layer (see [Rendering](uikit/rendering.md#rendering)). `THEME=material` or `THEME_FILE=mytheme.json` picks the app's theme (see [Themes](uikit/themes-and-controls.md#themes)). `PACKAGING=gradle` packages with Gradle, with the app's Android libraries and iOS resources (see [Packaging with Gradle](uikit/packaging.md#packaging-with-gradle)). `SWIFT_JAVA=1` builds HelloUIKit with [swift-java](frameworks/README.md#swift-java). |
| `make foundation` | Downloads swift-foundation's 6.4.3 source into `Docker/cache/` (checksum-verified) and rebuilds the SDK's `libFoundationEssentials.so` with AndroidKit's patches, which `make apk` (and so `make run`) packages instead of the SDK's (see [Packaging](uikit/packaging.md)). `make apk` runs it first, so it only needs running on its own for apps packaged with `collect-libs.sh` from their own makefiles. |
| `make gradle-builder` | Downloads Gradle into `Docker/cache/` (checksum-verified) and builds the Gradle packaging image on top of the build container. Run it once, after `make builder`, before `PACKAGING=gradle`. |
| `make check-jni` | Checks that each Java method the Swift sources look up through JNI (by name and signature) is a method of some class in Android's framework or AndroidKit's Java, and that the natives they register are declared `native`, though not that it's on the class the lookup names or that a static lookup finds a static method. It uses [Scripts/check-jni.py](../Scripts/check-jni.py) and runs on the host (not in the container) with the Android SDK and a JDK (`JAVA_HOME`'s, the one on `PATH`, or on macOS the one `java_home` finds), and in CI; a lookup that matches nothing would otherwise only fail on a device. |
| `make test-tools` | Runs the tests of [Tools/BundlePacker](../Tools/BundlePacker), which packs iOS resources for `PACKAGING=gradle`. |
| `make emulator` | Starts the emulator `AVD` (default `Medium_Phone_API_36.1`) and waits for it to boot. |
| `make run` | Builds the APK, installs it on `DEVICE` (default `emulator-5554`) and launches it. `make install` stops after installing. |
| `make stop`, `make logs`, `make screenshot` | Quits the app, streams the `UIKit` and `SwiftRuntime` log tags plus crash output, or saves `build/screenshot.png`. |
| `make symbols`, `make stubs`, `make coverage` | Extracts the iOS and Android symbol graphs, regenerates the API stubs from them, and shows how much of UIKit is implemented (see [API surface](uikit/architecture.md#api-surface)). |
| `make objc-migrate SOURCES=<paths>` | Rewrites an app's `@objc`, `#selector`, `@objc` protocols and outlets for ObjectiveC, in place (`MODE=android` for an Android-only copy, `OUTPUT=<dir>` to keep the migrated copy there instead, with `BASE=<dir>` for its layout, `ARGS=--dry-run` for a diff; see [Migrating Objective-C code](frameworks/objectivec.md#migrating-objective-c-code) and [Migrating at build time](frameworks/objectivec.md#migrating-at-build-time)). |
| `make ib-fixtures` | Regenerates the Swift for IBCodegen's test fixtures in `Tests/UIKitTests/InterfaceBuilder/Generated` (see [Interface Builder files](uikit/interface-builder.md)). |
| `make shaders` | Recompiles the Vulkan shaders in `Shaders/` (see [Rendering](uikit/rendering.md#rendering)). |
| `make test-fonts` | Pulls Roboto and Noto Color Emoji from the device into `build/fonts` for the text and background drawing tests. Tests that need those fonts skip without them. |
| `make dock CMD="..."` | Runs any command in the build container. Without `CMD` it opens a shell there. |
| `make clean` / `make reset` | `clean` removes `.build`, `build/apk` and the APK. `reset` also removes the stub generator's build and the container image. |

Options: `CONFIG=debug|release` (default `debug`) applies to `build`, `build-android`, `example-android`, `apk`, `install` and `run`. Debug
builds still compile the CPU drawing code (`Rasterizer`, `Compositor`, `TextEngine`, `CoreGraphics`) with
`-O`, so a debug app draws about as fast as a release one: the Makefile runs the container with
`ANDROIDKIT_OPTIMIZE_DEBUG=1`, which makes [Package.swift](../Package.swift) add `-O` to those targets through
`unsafeFlags`. Without that variable the manifest has no `unsafeFlags`, so the package also works as a dependency
by version, which SwiftPM refuses `unsafeFlags` in; such an app should build with `-c release` (or set
the variable while the package is a local one). Use `CONFIG=release` for everything else to run at full speed. `THEME` or `THEME_FILE`, not both,
applies to `apk`, `install` and `run`; leave both out for the default theme. `EXAMPLE=EmulatorTests` makes
`example-android`, `apk`, `install`, `run` and `stop` work on the emulator suite's app (its package name is
`com.soumyamahunt.` and the example's name in lowercase). `DEVICE`, `AVD`, `ANDROID_HOME` and `ANDROID_NDK` can be set on the command line
or in the environment.

</details>

### Toolchain setup (macOS)

- **Docker**: `brew install colima docker`, then `colima start` (it's been used with 6 CPUs and
  8 GB: `colima start --cpu 6 --memory 8`).
- **Android SDK** in `~/Library/Android/sdk` (Android Studio installs it), with build-tools,
  `platforms/android-34` or newer, platform-tools, the emulator and a system image. `make apk` runs
  `aapt2`, `zipalign` and `apksigner` from the newest build-tools on the Mac. It signs with
  `~/.android/debug.keystore` and creates the keystore if it's missing.
- **NDK r30** at `$ANDROID_HOME/ndk/30.0.16248370`, or set `ANDROID_NDK`. The container mounts it
  read-only at `/ndk`. [Docker/android-build.sh](../Docker/android-build.sh) links its sysroot into the
  Swift Android SDK, so the macOS NDK works inside the Linux container. The container uses only its headers and
  libraries; `make shaders` also runs its `glslc`, on the Mac.
- **A JDK** (11 or newer) for `javac`, which `make apk` runs on the Mac to compile the
  bridges in [Android/java](../Android/java). `d8` comes from build-tools.
- **python3** (Xcode's command line tools have it), which `make apk` runs on the Mac if `THEME` or `THEME_FILE` is set.
- **Xcode**, only for `make symbols` and `make stubs`, which extract and read the iOS SDK's symbol graphs.

<details>
<summary>More about Toolchain setup (macOS)</summary>

`PACKAGING=gradle` needs no JDK, build-tools or python3 on the Mac: the Gradle image has its own JDK, and the Mac's
Android SDK is mounted into it read-only. On an arm64 Mac, Google's `aapt2` (x86-64 only) runs in the container
through emulation, so Docker must run x86-64 binaries in arm64 containers (colima does, with `binfmt: true`, its
default, or with Rosetta: `colima start --vm-type vz --vz-rosetta`). Behind a TLS-inspecting proxy, set `CA_BUNDLE` to a PEM file of its root
certificates; the container trusts it for Gradle's and Maven's downloads.

The Swift SDK is downloaded on the Mac rather than inside Docker, because containers behind a
TLS-inspecting proxy can't reach swift.org (see [Docker/Dockerfile](../Docker/Dockerfile)).

</details>
