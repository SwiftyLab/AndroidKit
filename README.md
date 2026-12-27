# AndroidKit

[![CI](https://github.com/SwiftyLab/AndroidKit/actions/workflows/main.yml/badge.svg)](https://github.com/SwiftyLab/AndroidKit/actions/workflows/main.yml)
[![Swift](https://img.shields.io/badge/Swift-6.4-orange)](https://www.swift.org)
[![Platform](https://img.shields.io/badge/Platform-Android_11+_arm64-3ddc84)](#requirements-and-installation)
[![License](https://img.shields.io/badge/License-MPL_2.0-blue)](LICENSE)

iOS APIs for Swift on Android. AndroidKit is the home for iOS-specific frameworks ported to Android; the
first is **UIKit**, with the parts of Core Animation and Core Graphics it needs, and most of this README is
about that port. Other frameworks that apps import alongside it are separate products (see
[Other frameworks](#other-frameworks)):

- **OSLog** (and `os`), which writes to logcat, **CryptoKit**, **Combine**, **ObjectiveC**, macros that stand in
  for `#selector` and `@objc` target-action, the C libraries **CommonCrypto**, **zlib** and **Compression**, and
  **GLKit**'s vector, matrix and quaternion math, with **OpenGLES** (`EAGLContext` over EGL) for its views;
- **Security**, keychain items on the Android Keystore, **LocalAuthentication**, **CoreLocation**, on `android.location`, and
  **UserNotifications**, local notifications over Android's and a hook for a push service;
- on top of UIKit, **SwiftUI**, drawn with UIKit, **MapKit**, a map view on raster tiles, and **WebKit** and
  **SafariServices**;
- the media frameworks **CoreImage**, **CoreMedia**, **AVFoundation**, **AVKit**, **Photos** and **PhotosUI**;
- frameworks over Android's other apps: **PassKit**, **MessageUI**, **StoreKit**, **Contacts**, **ContactsUI**,
  **EventKit** and **EventKitUI**;
- system frameworks: **Network**, **CoreTelephony**, **DeviceCheck**, **AppTrackingTransparency**, **AdSupport**,
  **MetricKit**, **DeclaredAgeRange** and **Accessibility**;
- and stand-ins for app extension and Siri frameworks Android has no counterpart for (**AppIntents**, **Intents**,
  **WidgetKit**, **CoreSpotlight**, **Messages** and **UserNotificationsUI**), which compile and do nothing, except
  CoreSpotlight, which keeps an index the app searches.

## UIKit

The goal is that ordinary UIKit code (an `@main` app delegate, view
controllers, views, `UIColor`, `UIFont`, `UIImage`, Auto Layout) compiles unchanged and runs as an
Android app. It has no Android views and almost no Java: it uses the NDK's C APIs, plus a few
Android framework APIs called through JNI (window insets, the soft keyboard, the clipboard and
accessibility settings), and a few small Java classes for what only Java can do: letting TalkBack read
UIKit's views (see [Accessibility](#accessibility)), connecting the input method to UIKit's text (see
[Text input](#text-input)), spell checking (see [Text services](#text-services)), starting system pickers,
printing and notifications (see
[Documents, printing and notifications](#documents-printing-and-notifications)), and keeping new intents (see
[System and environment](#system-and-environment)). AndroidKit draws every pixel itself, the way Core
Animation and UIKit do on iOS. The only Android views that draw are web views (see [WebKit](#webkit)) and
video (an `AVPlayerLayer`'s `TextureView`, see [AVFoundation](#avfoundation)), each in a panel window kept
over its place on screen;
`SFSafariViewController`, the system pickers and the composers open other apps' screens (see
[SafariServices](#safariservices) and [System apps' frameworks](#system-apps-frameworks)). Apps have Android's
Material look by default, with the device's colors, and can switch to iOS's or a look of their own (see
[Themes](#themes)).

AndroidKit is an independent project. It isn't affiliated with or endorsed by Apple, and contains none of
Apple's implementation code or artwork: the API's names, signatures and constant values follow the iOS SDK, and
what's behind them is written here, on the [third-party libraries](#third-party-code) listed below.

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

Add the product `UIKitThemes` the same way for themes after phone makers' looks (see [Themes](#themes)). It's optional.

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
[Examples/HelloUIKit](Examples/HelloUIKit) and [Scripts/package-apk.sh](Scripts/package-apk.sh) as the
template. An app that uses Android libraries from Maven (AARs), or that has iOS resources (`.lproj` strings, asset
catalogs, `Info.plist`) for `Bundle.main`, packages with Gradle instead: see [Packaging with Gradle](#packaging-with-gradle).

## What's here

The repo holds the Swift package (`Package.swift`, with the products `UIKit` and `UIKitThemes` and those of the
other frameworks above) and an example app,
[Examples/HelloUIKit](Examples/HelloUIKit), whose code is plain UIKit and which `make run` installs and
launches on an emulator or device as `com.soumyamahunt.hellouikit`.

HelloUIKit's home screen ([HomeViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/HomeViewController.swift))
is a scroll view laid out with Auto Layout. It shows a card you can drag and tap (with a "Move back" custom
action for TalkBack), a "Show details" button that pushes a detail screen, and a "More demos" list that opens
each demo, one view controller per file in [Sources/HelloUIKit](Examples/HelloUIKit/Sources/HelloUIKit):

| Demo | What it shows |
| --- | --- |
| Auto Layout | Constraints, stack views, baseline alignment and animated constraint changes. |
| Scroll view | Flinging, bouncing, a paging strip, a button inside the scroll view, and a text field that stays above the keyboard (`keyboardLayoutGuide`). |
| Text input | Text fields (one secure), a text view, the clipboard, announcements, and the keyboard, safe area and text size as UIKit sees them. |
| TextKit | Text flowing around an exclusion path, an inline image and an inline switch, a list and a table, tab stops, tappable and detected links, and `NSStringDrawingContext` scaling ([TextKitDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/TextKitDemoViewController.swift)). |
| TextKit 2 | A custom document view like Apple's TextKit 2 sample: one view per layout fragment, only for the paragraphs in view, with its own selection, and rendering attributes that highlight a word ([TextKit2DemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/TextKit2DemoViewController.swift)). |
| Text services | Spell checking, find and replace, the formatting panel, a custom `UITextInput` view with selection and the edit menu, a field with its own keyboard (`inputView`), the font picker and a custom edit menu item ([TextServicesDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/TextServicesDemoViewController.swift)). |
| Color emoji | Emoji with `NSShadow`s, in colored and translucent text, over a card with a layer shadow. |
| Grouped table, Plain table | Built-in cell styles, accessories, a checkmark section, a text field in a cell, and 250 reused rows; the plain table pins its section headers. The title counts the cells made. |
| Collection view | A flow-layout grid with pinned section headers that re-flows as the width changes. |
| Controls | Switches, sliders, steppers, segmented controls, page controls, progress and activity indicators, a color well, and buttons in several configurations and system types ([ControlsDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/ControlsDemoViewController.swift)). |
| Pickers | A search bar with scopes filtering a list, a two-component picker view, date pickers in each style and mode, and a calendar view with decorations ([PickersDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/PickersDemoViewController.swift)). |
| Navigation | A large title that collapses over a list, a search controller that filters it, bar button items with a menu, a toolbar, an appearance switch, and a pushed screen whose back button reads "Fruits". It opens full screen in its own navigation controller, with a Close button ([NavigationDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/NavigationDemoViewController.swift)). |
| Containers | A tab bar controller with badges and a navigation stack, one with seven tabs and a More tab, a page view controller with page dots, and a split view controller that collapses when upright ([ContainersDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/ContainersDemoViewController.swift)). |
| Presentation | Sheets with detents, popovers, alerts and action sheets, and custom and interactive transitions ([PresentationDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/PresentationDemoViewController.swift)). |
| App controllers | The status bar and immersive mode, a storyboard registered in code with a segue, the color picker from a color well, a popover with its own background, bar button badges, a panel themed by appearance proxies, and keyboard shortcuts (hold Ctrl to list them) ([AppControllersDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/AppControllersDemoViewController.swift)). |
| Documents | Opening and saving files, the document browser, the photo picker and camera, saving to Photos, making and printing a PDF, sharing, a paste control, a local notification and a web view ([DocumentsDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/DocumentsDemoViewController.swift)). |
| Animation | Springs, keyframes, view transitions, a blur, property animators, layer animations and UIKit Dynamics ([AnimationDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/AnimationDemoViewController.swift)). |
| Interaction | Gestures with a live readout, context and button menus, the edit menu on text, haptics and keyboard shortcuts ([InteractionDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/InteractionDemoViewController.swift)). |
| Accessibility | The live status of every accessibility setting, an announcement that reports when it finishes, a card with custom actions and a heading rotor (TalkBack lists it as "Next Headings" and "Previous Headings" actions), a spelled-out attributed label, toolbar buttons that show the large content viewer at accessibility text sizes, and two focus groups of tiles that a hardware keyboard moves through with Tab and the arrows ([AccessibilityDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/AccessibilityDemoViewController.swift)). |
| Lists | Compositional-layout lists with list cells and accessories, swipe actions, editing, pull to refresh and content-unavailable views ([ListsDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/ListsDemoViewController.swift)). |
| Drag and drop | Dragging letters between two grids and a table, a spring-loaded folder, dragging selected text, selecting dots with a mouse band, a grid pinched between two layouts, an auto-advancing page control, a slider with ticks and search suggestions ([DragDropDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/DragDropDemoViewController.swift)). |
| Views | Snapshots, parallax, hover effects, corners and shapes, windows at two levels, shake to undo and tint dimming ([ViewsDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/ViewsDemoViewController.swift)). |
| System | The device, screen and traits, dark mode, SF Symbols, orientation and opening URLs ([SystemDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/SystemDemoViewController.swift)). |
| Theme | Switches the whole app between iOS's look, Material (also in a few seed colors), the phone makers' presets and the one for this device, with or without the device's own colors, in light and dark, over sample text, colors, buttons and a switch. Android only ([ThemeDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/ThemeDemoViewController.swift)). |

The code also compiles on iOS: Android-only bits (closure-based gesture recognizers instead of selectors)
sit behind `#if os(Android)`.

A second example, [Examples/FrameworksDemo](Examples/FrameworksDemo) (`com.soumyamahunt.frameworksdemo`), is a smoke
test of the other frameworks on a device, written as plain iOS code: a list of checks, each of which logs one line
per step to logcat under the `FrameworksDemo` tag (`[smoke] <check> PASS|FAIL|INFO <detail>`) and shows its last
result in its row. Its [manifest](Examples/FrameworksDemo/Android/AndroidManifest.xml) declares what those frameworks
need. `make run EXAMPLE=FrameworksDemo` (or `PACKAGING=gradle`) builds, installs and launches it, and
`adb logcat -s FrameworksDemo` shows the results. At launch it runs the checks that ask for nothing: OSLog and
`os_log`, CryptoKit's and CommonCrypto's SHA-256 and AES-GCM, `Locale.current` (which fails when its region is the
World, `001`), a keychain item written at each launch and read at the
next (so a second launch shows that items survive a restart), `NWPathMonitor`, a `URLSession` request and `AVPlayer`
playing a tone it writes as a WAV file. The others run when tapped, or from adb with
`adb shell am start -a android.intent.action.VIEW -d frameworksdemo://run/<check>`:

| Check | What it does |
| --- | --- |
| `location` | Asks for when-in-use authorization, calls `requestLocation()` and reverse geocodes the result. On the emulator, set the location first with `adb emu geo fix <longitude> <latitude>`. |
| `notifications` | Asks to post notifications, sets a category with an action and schedules a notification five seconds out; `willPresent` and `didReceive` (the action, a tap, or a tap that launches the app) are logged. |
| `webkit` | A `WKWebView` loads HTML whose inline script posts to a script message handler, then `evaluateJavaScript` reads the page back. `frameworksdemo://run/webkit?url=<URL>` loads that page instead and logs whether it loads or fails (a device that doesn't trust the server's certificate fails it). |
| `safari` | Presents `SFSafariViewController` and logs `safariViewControllerDidFinish`. |
| `map` | An `MKMapView` with a pin, logging when its tiles load or fail. `frameworksdemo://run/map?tiles=<URL template>` uses another tile server, such as one on the development machine (`http://10.0.2.2:<port>/{z}/{x}/{y}.png` from the emulator). |
| `swiftui` | A `UIHostingController` whose `@State` counter changes by itself three times and then with each tap. |
| `photos`, `imagepicker` | Asks for the photo library and opens `PHPickerViewController`, loading the picked image; opens `UIImagePickerController`. |
| `avkit` | Presents `AVPlayerViewController` playing the tone. |

## Build and run

All builds run in a Docker container (`androidkit-builder:6.4.3`), because the package only builds for
Linux and Android. Its CoreGraphics and QuartzCore shims clash with Apple's, so it doesn't build on macOS.
Run `make` to list every task. The main ones:

| Target | What it does |
| --- | --- |
| `make builder` | Downloads the Swift 6.4.3 Android SDK into `Docker/cache/` (checksum-verified) and builds the container image. Run it once. |
| `make build` / `make build-android` | Builds the package for Linux / Android arm64 (`.build/linux`, `.build/android`). |
| `make test` | Runs the tests on Linux. Suites run in parallel, except that those that use UIKit's global state run one test at a time, inside [`SharedStateTests`](Tests/UIKitTests/SharedStateTests.swift) (put new UIKit suites there too). Every test target runs in one process, so SwiftUI's `SwiftUISharedStateTests` take turns with them through `_SharedStateLock` (in UIKitPlatform); so do MapKitTests' map view suites, SystemFrameworksTests' age range and accessibility suites and UserNotificationsUITests, which make windows and view controllers. Another target whose tests drive UIKit should take it the same way. `FILTER=TextEngineTests` picks a suite or test. `SANITIZE=thread` runs them under ThreadSanitizer, built apart in `.build/thread` (see [Drawing off the main thread](#drawing-off-the-main-thread)). |
| `make example-android` | Builds HelloUIKit for Android without packaging it. |
| `make apk` | Builds HelloUIKit for Android and packages `build/HelloUIKit.apk`. `VALIDATION=1` adds the Vulkan validation layer (see [Rendering](#rendering)). `THEME=material` or `THEME_FILE=mytheme.json` picks the app's theme (see [Themes](#themes)). `PACKAGING=gradle` packages with Gradle, with the app's Android libraries and iOS resources (see [Packaging with Gradle](#packaging-with-gradle)). `SWIFT_JAVA=1` builds HelloUIKit with [swift-java](#swift-java). |
| `make foundation` | Downloads swift-foundation's 6.4.3 source into `Docker/cache/` (checksum-verified) and rebuilds the SDK's `libFoundationEssentials.so` with AndroidKit's patches, which `make apk` (and so `make run`) packages instead of the SDK's (see [Packaging](#packaging)). `make apk` runs it first, so it only needs running on its own for apps packaged with `collect-libs.sh` from their own makefiles. |
| `make gradle-builder` | Downloads Gradle into `Docker/cache/` (checksum-verified) and builds the Gradle packaging image on top of the build container. Run it once, after `make builder`, before `PACKAGING=gradle`. |
| `make check-jni` | Checks that each Java method the Swift sources look up through JNI (by name and signature) is a method of some class in Android's framework or AndroidKit's Java, and that the natives they register are declared `native`, though not that it's on the class the lookup names or that a static lookup finds a static method. It uses [Scripts/check-jni.py](Scripts/check-jni.py) and runs on the host (not in the container) with the Android SDK and a JDK (`JAVA_HOME`'s, the one on `PATH`, or on macOS the one `java_home` finds), and in CI; a lookup that matches nothing would otherwise only fail on a device. |
| `make test-tools` | Runs the tests of [Tools/BundlePacker](Tools/BundlePacker), which packs iOS resources for `PACKAGING=gradle`. |
| `make emulator` | Starts the emulator `AVD` (default `Medium_Phone_API_36.1`) and waits for it to boot. |
| `make run` | Builds the APK, installs it on `DEVICE` (default `emulator-5554`) and launches it. `make install` stops after installing. |
| `make stop`, `make logs`, `make screenshot` | Quits the app, streams the `UIKit` and `SwiftRuntime` log tags plus crash output, or saves `build/screenshot.png`. |
| `make symbols`, `make stubs`, `make coverage` | Extracts the iOS and Android symbol graphs, regenerates the API stubs from them, and shows how much of UIKit is implemented (see [API surface](#api-surface)). |
| `make objc-migrate SOURCES=<paths>` | Rewrites an app's `@objc`, `#selector`, `@objc` protocols and outlets for ObjectiveC, in place (`MODE=android` for an Android-only copy, `OUTPUT=<dir>` to keep the migrated copy there instead, with `BASE=<dir>` for its layout, `ARGS=--dry-run` for a diff; see [Migrating Objective-C code](#migrating-objective-c-code) and [Migrating at build time](#migrating-at-build-time)). |
| `make ib-fixtures` | Regenerates the Swift for IBCodegen's test fixtures in `Tests/UIKitTests/InterfaceBuilder/Generated` (see [Interface Builder files](#interface-builder-files)). |
| `make shaders` | Recompiles the Vulkan shaders in `Shaders/` (see [Rendering](#rendering)). |
| `make test-fonts` | Pulls Roboto and Noto Color Emoji from the device into `build/fonts` for the text and background drawing tests. Tests that need those fonts skip without them. |
| `make dock CMD="..."` | Runs any command in the build container. Without `CMD` it opens a shell there. |
| `make clean` / `make reset` | `clean` removes `.build`, `build/apk` and the APK. `reset` also removes the stub generator's build and the container image. |

Options: `CONFIG=debug|release` (default `debug`) applies to `build`, `build-android`, `example-android`, `apk`, `install` and `run`. Debug
builds still compile the CPU drawing code (`Rasterizer`, `Compositor`, `TextEngine`, `CoreGraphics`) with
`-O`, so a debug app draws about as fast as a release one: the Makefile runs the container with
`ANDROIDKIT_OPTIMIZE_DEBUG=1`, which makes [Package.swift](Package.swift) add `-O` to those targets through
`unsafeFlags`. Without that variable the manifest has no `unsafeFlags`, so the package also works as a dependency
by version, which SwiftPM refuses `unsafeFlags` in; such an app should build with `-c release` (or set
the variable while the package is a local one). Use `CONFIG=release` for everything else to run at full speed. `THEME` or `THEME_FILE`, not both,
applies to `apk`, `install` and `run`; leave both out for the default theme. `EXAMPLE=FrameworksDemo` makes
`example-android`, `apk`, `install`, `run` and `stop` work on the other example (its package name is
`com.soumyamahunt.` and the example's name in lowercase). `DEVICE`, `AVD`, `ANDROID_HOME` and `ANDROID_NDK` can be set on the command line
or in the environment.

### Toolchain setup (macOS)

- **Docker**: `brew install colima docker`, then `colima start` (it's been used with 6 CPUs and
  8 GB: `colima start --cpu 6 --memory 8`).
- **Android SDK** in `~/Library/Android/sdk` (Android Studio installs it), with build-tools,
  `platforms/android-34` or newer, platform-tools, the emulator and a system image. `make apk` runs
  `aapt2`, `zipalign` and `apksigner` from the newest build-tools on the Mac. It signs with
  `~/.android/debug.keystore` and creates the keystore if it's missing.
- **NDK r30** at `$ANDROID_HOME/ndk/30.0.16248370`, or set `ANDROID_NDK`. The container mounts it
  read-only at `/ndk`. [Docker/android-build.sh](Docker/android-build.sh) links its sysroot into the
  Swift Android SDK, so the macOS NDK works inside the Linux container. The container uses only its headers and
  libraries; `make shaders` also runs its `glslc`, on the Mac.
- **A JDK** (11 or newer) for `javac`, which `make apk` runs on the Mac to compile the
  bridges in [Android/java](Android/java). `d8` comes from build-tools.
- **python3** (Xcode's command line tools have it), which `make apk` runs on the Mac if `THEME` or `THEME_FILE` is set.
- **Xcode**, only for `make symbols` and `make stubs`, which extract and read the iOS SDK's symbol graphs.

`PACKAGING=gradle` needs no JDK, build-tools or python3 on the Mac: the Gradle image has its own JDK, and the Mac's
Android SDK is mounted into it read-only. On an arm64 Mac, Google's `aapt2` (x86-64 only) runs in the container
through emulation, so Docker must run x86-64 binaries in arm64 containers (colima does, with `binfmt: true`, its
default, or with Rosetta: `colima start --vm-type vz --vz-rosetta`). Behind a TLS-inspecting proxy, set `CA_BUNDLE` to a PEM file of its root
certificates; the container trusts it for Gradle's and Maven's downloads.

The Swift SDK is downloaded on the Mac rather than inside Docker, because containers behind a
TLS-inspecting proxy can't reach swift.org (see [Docker/Dockerfile](Docker/Dockerfile)).

## Project layout

| Path | What lives there |
| --- | --- |
| [Sources/UIKit](Sources/UIKit) | The `UIKit` module. `Implemented/` holds the hand-written types: views, controls, bars (`UIBarButtonItem`, `UIBarAppearance`, the navigation bar and toolbar) in `Implemented/Bars`, view controllers (navigation, containers, and presentation in `ViewControllers/Presentation`), app lifecycle and system services, graphics, text, Auto Layout in `Implemented/Layout`, tables, collection views and lists in `Implemented/Lists`, pickers, the calendar view and the search bar in `Implemented/Pickers`, property animators, dynamics and `UIUpdateLink` in `Implemented/Animation`, menus, context and edit menus, text selection handles, haptics and keyboard shortcuts in `Implemented/Interaction` (the keyboard focus system in `Interaction/Focus`), drag and drop in `Implemented/DragDrop`, TextKit 1 and 2 in `Implemented/Text/TextKit` and `TextKit2`, and documents, printing and PDF, photos, sharing and pasting, local notifications and `UIWebView` in `Implemented/Documents`, `Printing`, `Media`, `Sharing`, `Notifications` and `Web`. `Generated/` holds the stubs `make stubs` writes; never edit them. |
| [Sources/UIKitThemes](Sources/UIKitThemes) | The optional `UIKitThemes` module: themes after phone makers' looks (`Presets.swift`, with the source of each value) and `UITheme.matchingDevice` (see [Phone makers' looks](#phone-makers-looks)). |
| [Sources/QuartzCore](Sources/QuartzCore), [Sources/CoreGraphics](Sources/CoreGraphics) | Shims for the parts of Core Animation (layers, animations, presentation values, `CADisplayLink`) and Core Graphics (geometry, including `equalTo(_:)`, colors, paths, `CGContext`, images) that UIKit needs. |
| [Sources/UIKitFoundationShims](Sources/UIKitFoundationShims), [Sources/UIKitFoundationShimsMacros](Sources/UIKitFoundationShimsMacros), [Sources/UIKitFoundationShimsMacrosCore](Sources/UIKitFoundationShimsMacrosCore) | Foundation API that UIKit mentions but Android's Foundation lacks, e.g. the `#bundle` macro ([Bundle.swift](Sources/UIKitFoundationShims/Bundle.swift); the plugin `UIKitFoundationShimsMacros` serves it, implemented in `UIKitFoundationShimsMacrosCore`), `Selector`, `NSItemProvider`, `UndoManager` and `LocalizedStringResource` with `String(localized:)` ([LocalizedStringResource.swift](Sources/UIKitFoundationShims/LocalizedStringResource.swift)), `NotificationCenter.notifications(named:object:)` ([NotificationSequence.swift](Sources/UIKitFoundationShims/NotificationSequence.swift)), `Thread.main` and `ProcessInfo.isiOSAppOnMac` ([ProcessAndThread.swift](Sources/UIKitFoundationShims/ProcessAndThread.swift)), `NSHashTable` ([NSHashTable.swift](Sources/UIKitFoundationShims/NSHashTable.swift)), `NSFastEnumeration` ([NSFastEnumeration.swift](Sources/UIKitFoundationShims/NSFastEnumeration.swift); see [Photos](#photos)), and what the ObjC runtime gives every `NSObject` on iOS: `responds(to:)`, key-value coding and key-value observing ([KeyValueCoding.swift](Sources/UIKitFoundationShims/KeyValueCoding.swift), [KeyValueObserving.swift](Sources/UIKitFoundationShims/KeyValueObserving.swift); see [Key-value coding and observing](#key-value-coding-and-observing)), with the key-path observers that classes reporting their own changes keep ([KeyValueObservation.swift](Sources/UIKitFoundationShims/KeyValueObservation.swift)). Also Foundation API iOS has beyond UIKit's: app group folders, `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)`, which is `~/Library/Group Containers/<identifier>` in the app's own files ([FileManager+AppGroups.swift](Sources/UIKitFoundationShims/FileManager+AppGroups.swift)); the measurement and name format styles, `.measurement(width:usage:numberFormatStyle:)` and `.name(style:)` ([FormatStyles.swift](Sources/UIKitFoundationShims/FormatStyles.swift)), with the `general`, `asProvided`, `road`, `weather` and `person` usages, CLDR's road rounding, English unit names (symbols in other languages) and family-name-first East Asian names; `NSRange(_:in:)` for an `AttributedString` and the `inlinePresentationIntent` attribute ([AttributedStringFoundation.swift](Sources/UIKitFoundationShims/AttributedStringFoundation.swift)); and `AttributedString(markdown:options:baseURL:)` ([AttributedStringMarkdown.swift](Sources/UIKitFoundationShims/AttributedStringMarkdown.swift): CommonMark's inline syntax, so emphasis, strong emphasis, strikethrough, code, links and autolinks; block syntax stays text and `.full` reads like `.inlineOnly`, without `presentationIntent`). |
| `Sources/CoreText`, `LinkPresentation`, `UniformTypeIdentifiers`, `UserNotifications`, `Symbols` | Placeholder modules, mostly generated: just the types UIKit's API mentions, so signatures compile. See `placeholderModules` in [Package.swift](Package.swift), which also lists `CoreLocation` and `CoreData`, as UIKit's API mentions them, though they're hand-written (see [CoreData](#coredata)). `UTType` is hand-written ([UTType.swift](Sources/UniformTypeIdentifiers/UTType.swift)): the system types, conformance, filename extensions and MIME types. So is all of `UserNotifications` (see below), and LinkPresentation's API (`LPLinkMetadata`, `LPMetadataProvider`; see [LinkPresentation](#linkpresentation)); its `LPLinkView` is in UIKit's `Implemented/Sharing`, as LinkPresentation sits below UIKit. So are Symbols' effects and options (see [Symbols](#symbols)). CoreText is hand-written too: its fonts are TextEngine's, and its lines, runs and frames are set by the text engine UIKit installs ([CoreTextEngine.swift](Sources/UIKit/Implemented/Text/CoreTextEngine.swift); see [CoreText and text layers](#coretext-and-text-layers)). `DeveloperToolsSupport` is listed there too, so UIKit depends on it, but it's all hand-written (see the next row). |
| [Sources/DeveloperToolsSupport](Sources/DeveloperToolsSupport), [Sources/DeveloperToolsSupportMacros](Sources/DeveloperToolsSupportMacros), [Sources/DeveloperToolsSupportMacrosCore](Sources/DeveloperToolsSupportMacrosCore) | The `DeveloperToolsSupport` module, which UIKit and WidgetKit re-export: the asset symbols' `ColorResource` and `ImageResource`, and the preview types (`Preview`, `PreviewTrait`, `PreviewLayout`, `PreviewRegistry`, the body builders). UIKit, SwiftUI and WidgetKit declare their `#Preview` forms over them; the macros are in the `DeveloperToolsSupportMacros` plugin, implemented in `DeveloperToolsSupportMacrosCore` (see [Previews](#previews)). |
| [Sources/UIKitPlatform](Sources/UIKitPlatform) | The `Platform` protocol between UIKit and the OS (display, vsync, input, lifecycle, fonts, assets, image decoding, logging), the optional `PlatformServices` (insets, text input, pasteboard, accessibility; see [Services.swift](Sources/UIKitPlatform/Services.swift)) `DocumentServicesProviding` (pickers, photos, printing, notifications, web views; see [DocumentServices.swift](Sources/UIKitPlatform/DocumentServices.swift)), the other frameworks' services: `LocationServicesProviding` (location, geocoding, region monitoring, for CoreLocation; see [LocationServices.swift](Sources/UIKitPlatform/LocationServices.swift)), `UserNotificationServicesProviding` ([UserNotificationServices.swift](Sources/UIKitPlatform/UserNotificationServices.swift)), `SystemAppServicesProviding` (the mail and SMS composers, the contact picker, the calendar and runtime permissions; see [SystemApps.swift](Sources/UIKitPlatform/SystemApps.swift)), `MediaServicesProviding` (media permissions, the photo library and players; see [MediaServices.swift](Sources/UIKitPlatform/MediaServices.swift)), `NetworkServicesProviding` (the default network and the SIM's carrier, for Network and CoreTelephony, TLS for Network's connections, and Bonjour and the call state; see [NetworkServices.swift](Sources/UIKitPlatform/NetworkServices.swift) and [ServiceDiscovery.swift](Sources/UIKitPlatform/ServiceDiscovery.swift)), `DeviceFeatureServicesProviding` (Do Not Disturb for Intents, the password manager for Security and face detection for Core Image; see [DeviceFeatureServices.swift](Sources/UIKitPlatform/DeviceFeatureServices.swift)) and what WebKit and SafariServices need beyond them (`ScriptingWebViewHandle`, `BrowserServicesProviding`; see [WebScripting.swift](Sources/UIKitPlatform/WebScripting.swift)), and `Bundle.main`'s layout on the device ([MainBundle.swift](Sources/UIKitPlatform/MainBundle.swift)), plus `HeadlessPlatform` for tests. |
| [Sources/NDKPlatform](Sources/NDKPlatform), [Sources/CAndroidNDK](Sources/CAndroidNDK) | The Android implementation of the protocol. It covers NativeActivity glue, the main dispatch queue on the activity's `ALooper`, `AChoreographer` vsync, `AInputQueue` touches and keys, `AAssetManager`, `AImageDecoder`, `ASystemFontIterator` and logcat. |
| [Sources/AndroidJNIServices](Sources/AndroidJNIServices) | The services that need Android's Java APIs, called through JNI on the activity NativeActivity hands to native code (see [Java services through JNI](#java-services-through-jni)), and the Swift halves of the accessibility and text input bridges ([AccessibilityBridge.swift](Sources/AndroidJNIServices/AccessibilityBridge.swift), [TextInputBridge.swift](Sources/AndroidJNIServices/TextInputBridge.swift)). |
| [Sources/Compositor](Sources/Compositor) | Turns a frame's layer tree (render tree) into a draw list of quads, and renders that list on the CPU (`SoftwareRenderer`, the fallback and the test reference). |
| [Sources/VulkanRenderer](Sources/VulkanRenderer), [Shaders](Shaders), [Sources/CVulkan](Sources/CVulkan) | The Vulkan presenter Android renders with (see [Rendering](#rendering)). |
| [Sources/Rasterizer](Sources/Rasterizer) | A pure-Swift CPU rasterizer: anti-aliased path filling and stroking into premultiplied RGBA bitmaps. `CGContext` draws through it. |
| [Sources/TextEngine](Sources/TextEngine), [Sources/CFreeType](Sources/CFreeType), [Sources/CHarfBuzz](Sources/CHarfBuzz) | Text: font selection and fallback, shaping, line breaking and glyph rasterizing, on vendored FreeType and HarfBuzz. |
| [Sources/OSLog](Sources/OSLog), [Sources/os](Sources/os), [Sources/OSSubmodules](Sources/OSSubmodules) | The `OSLog` module: `Logger`, `OSLogMessage` and its interpolation, `OSLog` and `os_log`, `OSAllocatedUnfairLock`, and the logcat backend with `OSLogSettings` ([LogBackend.swift](Sources/OSLog/LogBackend.swift)). `os` re-exports it and adds `os_unfair_lock`; `OSSubmodules` is only the module map that makes `import os.log` work (see [OSLog and os](#oslog-and-os)). |
| [Sources/CryptoKit](Sources/CryptoKit) | The `CryptoKit` module, which re-exports swift-crypto's `Crypto` (see [CryptoKit](#cryptokit)). |
| [Sources/Combine](Sources/Combine) | The `Combine` module: publishers, subscribers, subjects and `@Published` at the top level, operators in `Operators/` (`Operators/Transform` for the ones that don't combine, share or schedule), schedulers in `Schedulers/`, the Foundation publishers (timer, notifications, `URLSession`) in `Foundation/` and `values` in `Async/` (see [Combine](#combine)). |
| [Sources/ObjectiveC](Sources/ObjectiveC), [Sources/ObjectiveCMacros](Sources/ObjectiveCMacros), [Sources/ObjectiveCMacrosCore](Sources/ObjectiveCMacrosCore) | The `ObjectiveC` module: the `#Selector`, `@SelectorTarget`, `@SelectorName` and `#KeyPath` macros, `SelectorDispatch`, selector-based `NotificationCenter`, `Timer`, `Thread` and delayed perform, and associated objects. The macros are implemented on swift-syntax in `ObjectiveCMacrosCore`, a library the tests can use; `ObjectiveCMacros` is the compiler plugin that serves them (see [ObjectiveC](#objectivec)). |
| [Sources/CommonCrypto](Sources/CommonCrypto), [Sources/CommonCryptoSupport](Sources/CommonCryptoSupport) | The `CommonCrypto` C module: its headers in `include/CommonCrypto`, and the functions they declare, written in Swift on swift-crypto in `CommonCryptoSupport` (see [CommonCrypto](#commoncrypto)). |
| [Sources/zlib](Sources/zlib), [Sources/CZlib](Sources/CZlib) | The `zlib` module: the Android SDK's zlib module, or on Linux the system's through `CZlib`'s module map (see [zlib](#zlib)). |
| [Sources/Compression](Sources/Compression), [Sources/GLKit](Sources/GLKit) | The `Compression` module, Apple's buffer and stream calls for `COMPRESSION_ZLIB` over zlib (see [Compression](#compression)), and the `GLKit` module, its vector, matrix and quaternion math and matrix stacks, `GLKView` and `GLKViewController` and the texture loader (see [GLKit](#glkit)). |
| [Sources/OpenGLES](Sources/OpenGLES), [Sources/CGLES](Sources/CGLES) | The `OpenGLES` module: `EAGLContext` and `EAGLSharegroup` over EGL, and the GL types; on Android it re-exports `CGLES`, the NDK's EGL and OpenGL ES 3.0 headers, so the `gl...` calls are there (see [GLKit](#glkit)). |
| [Sources/Security](Sources/Security) | The `Security` module: the SecItem calls and their `kSec` keys and values, `errSec` codes, `SecRandomCopyBytes` and the CoreFoundation names they use, the item store and its matching rules ([KeychainDatabase.swift](Sources/Security/KeychainDatabase.swift)), the pluggable storage and ciphers ([KeychainStorage.swift](Sources/Security/KeychainStorage.swift)), and the Android Keystore cipher, through JNI ([AndroidKeystoreCipher.swift](Sources/Security/AndroidKeystoreCipher.swift)) (see [Security](#security)). |
| [Sources/LocalAuthentication](Sources/LocalAuthentication) | The `LocalAuthentication` module: `LAContext`'s policy checks over `KeyguardManager` and `BiometricManager` ([LAContext.swift](Sources/LocalAuthentication/LAContext.swift)) and the `kLA` constants ([Constants.swift](Sources/LocalAuthentication/Constants.swift)) (see [LocalAuthentication](#localauthentication)). |
| [Sources/CoreLocation](Sources/CoreLocation) | The `CoreLocation` module, hand-written (its `Generated/` placeholder file is empty, as `CLRegion` is declared by hand): coordinates and `CLLocation`, `CLError`, regions, placemarks, `CLLocationManager` and `CLGeocoder`, on UIKitPlatform's location services (see [CoreLocation](#corelocation)). The Android backend is `JNILocation` in [AndroidJNIServices/Location.swift](Sources/AndroidJNIServices/Location.swift). |
| [Sources/UserNotifications](Sources/UserNotifications), [Sources/UserNotificationsUI](Sources/UserNotificationsUI) | The `UserNotifications` module: content, requests, triggers, categories and actions, the notification center ([UNUserNotificationCenter.swift](Sources/UserNotifications/UNUserNotificationCenter.swift)) and remote push ([RemotePush.swift](Sources/UserNotifications/RemotePush.swift)). `UserNotificationsUI` holds the content extension protocol, for shared code (see [UserNotifications](#usernotifications)). |
| [Sources/SwiftUI](Sources/SwiftUI), [Sources/SwiftUIMacros](Sources/SwiftUIMacros), [Sources/SwiftUIMacrosCore](Sources/SwiftUIMacrosCore) | The `SwiftUI` module: views and `@ViewBuilder` in `Core/`, property wrappers and the environment in `State/`, the view graph and its host in `Graph/`, layout in `Layout/`, views in `Views/`, modifiers in `Modifiers/`, navigation and tabs in `Navigation/`, sheets and alerts in `Presentation/`, and UIKit hosting in `Hosting/`; the `@Entry` and `@Animatable` macros (see [SwiftUI](#swiftui)), and the `#Preview` forms for views, over DeveloperToolsSupport's macros (see [Previews](#previews)). |
| [Sources/MapKit](Sources/MapKit) | The `MapKit` module: the flat-map geometry ([Geometry.swift](Sources/MapKit/Geometry.swift)), annotations and their views, overlays and renderers, the tile sources ([Tiles.swift](Sources/MapKit/Tiles.swift)), `MKMapView`, `MKMapSnapshotter` and `MKMapItem`, and in `SwiftUI/` SwiftUI's `Map` with its map content, camera positions and `MapReader` (see [MapKit](#mapkit)). |
| [Sources/WebKit](Sources/WebKit) | The `WebKit` module: `WKWebView` on UIWebView's Android web view (through the `_WebViewPlacement` SPI in [Sources/UIKit/Implemented/Web](Sources/UIKit/Implemented/Web)), its configuration, user content controller, user scripts and script messages, and the navigation and UI delegates (see [WebKit](#webkit)). |
| [Sources/SafariServices](Sources/SafariServices) | The `SafariServices` module: `SFSafariViewController` on the browser's Custom Tab ([Browser.swift](Sources/AndroidJNIServices/Browser.swift)), with an in-app `WKWebView` page when no browser takes it (see [SafariServices](#safariservices)). |
| [Sources/PassKit](Sources/PassKit), [Sources/MessageUI](Sources/MessageUI), [Sources/StoreKit](Sources/StoreKit), [Sources/Contacts](Sources/Contacts), [Sources/ContactsUI](Sources/ContactsUI), [Sources/EventKit](Sources/EventKit), [Sources/EventKitUI](Sources/EventKitUI) | The system apps' frameworks: payment requests and the payment sheets over a swappable `PaymentProvider`, Wallet passes read from `.pkpass` files ([PaymentProvider.swift](Sources/PassKit/PaymentProvider.swift)), the mail and SMS composers, products, purchases, transactions and review requests over swappable `StoreProvider` and `ReviewProvider`s ([StoreProvider.swift](Sources/StoreKit/StoreProvider.swift), [Review.swift](Sources/StoreKit/Review.swift)), contacts, postal addresses and the contact picker, and the calendar store and event editor. They reach Android through UIKitPlatform's `SystemAppServices`, which AndroidJNIServices' [SystemApps.swift](Sources/AndroidJNIServices/SystemApps.swift) implements (see [System apps' frameworks](#system-apps-frameworks)). |
| [Sources/CoreImage](Sources/CoreImage), [Sources/CoreMedia](Sources/CoreMedia) | `CoreImage`: `CIImage` recipes rendered in software by `CIContext` ([Render.swift](Sources/CoreImage/Render.swift)), `CIFilter` by name, `CIColor` and `CIVector` (see [Core Image](#core-image)). `CoreMedia`: times and ranges, format descriptions, block and sample buffers, clocks, timebases and buffer queues (see [Core Media](#core-media)). |
| [Sources/AVFoundation](Sources/AVFoundation), [Sources/AVKit](Sources/AVKit), [Sources/CAndroidMedia](Sources/CAndroidMedia) | `AVPlayer`, `AVPlayerItem`, `AVURLAsset` and `AVPlayerLayer` over Android's `MediaPlayer`, camera capture (sessions, preview, photos and movies) over Camera2, camera and microphone permission, captions, and `AVAudioSession`; AVFAudio's formats, files, engine, players and recorders over AAudio and the media NDK (`CAndroidMedia` imports their headers), and speech synthesis; `AVPlayerViewController` (see [AVFoundation](#avfoundation) and [AVKit](#avkit)). Capture reads `CaptureServices` in [CaptureServices.swift](Sources/UIKitPlatform/CaptureServices.swift), which AndroidJNIServices' `JNICapture` implements ([Capture.swift](Sources/AndroidJNIServices/Capture.swift)); speech reads `SpeechSynthesisService` in [SpeechServices.swift](Sources/UIKitPlatform/SpeechServices.swift), which `JNISpeech` implements ([Speech.swift](Sources/AndroidJNIServices/Speech.swift)). |
| [Sources/Photos](Sources/Photos), [Sources/PhotosUI](Sources/PhotosUI) | The photo library over `MediaStore`: `PHAsset` fetches, change observers, `PHImageManager` and adding photos and videos; `PHPickerViewController` (see [Photos](#photos) and [PhotosUI](#photosui)). The services they use are `MediaServices` in [MediaServices.swift](Sources/UIKitPlatform/MediaServices.swift), which AndroidJNIServices' `JNIMedia` implements ([Media.swift](Sources/AndroidJNIServices/Media.swift)). |
| [Sources/Network](Sources/Network), [Sources/CoreTelephony](Sources/CoreTelephony), [Sources/DeviceCheck](Sources/DeviceCheck), [Sources/AppTrackingTransparency](Sources/AppTrackingTransparency), [Sources/AdSupport](Sources/AdSupport), [Sources/MetricKit](Sources/MetricKit), [Sources/DeclaredAgeRange](Sources/DeclaredAgeRange), [Sources/Accessibility](Sources/Accessibility) | The system frameworks (see [Network](#network) and the sections after it). Network and CoreTelephony read `NetworkServicesProviding`, which AndroidJNIServices' [Connectivity.swift](Sources/AndroidJNIServices/Connectivity.swift) (and for TLS [TLSSockets.swift](Sources/AndroidJNIServices/TLSSockets.swift)) provides on Android; the others answer through providers an app can replace. |
| [Sources/AppIntents](Sources/AppIntents), [Sources/Intents](Sources/Intents), [Sources/WidgetKit](Sources/WidgetKit), [Sources/CoreSpotlight](Sources/CoreSpotlight), [Sources/Messages](Sources/Messages) | Stand-ins for app extension and Siri frameworks: intents, entities, queries, parameter summaries and App Shortcuts in `AppIntents` (`SwiftUISupport.swift` holds the parts that take SwiftUI views), SiriKit's intent domains with their values, handlers and resolution results, widget timelines and `WidgetCenter` (`Widgets.swift` holds the SwiftUI parts), the app's own Spotlight index, kept in a file, with `CSSearchQuery`'s query strings (`QueryLanguage.swift`) and `CSUserQuery`'s ranked typed-text search, the iMessage app controller (see [App extensions and Siri](#app-extensions-and-siri)). |
| `Sources/_Testing_CoreGraphics`, `_Testing_UIKit`, `_Testing_CoreImage` | Empty stand-ins for Swift Testing's cross-import overlays, so tests can import `Testing` beside a plain `import UIKit` (see [Imports and re-exports](#imports-and-re-exports)). |
| [Tools/UIKitStubGen](Tools/UIKitStubGen) | The generator for the API surface of UIKit and the other frameworks. It's a separate package that runs on the Mac. `Unavailable/` lists the API each module marks unavailable on Android. |
| [Tools/BundlePacker](Tools/BundlePacker) | Packs an app's iOS resources into the APK's assets for `Bundle.main` (see [Bundle and resources](#bundle-and-resources)). A separate package; `package-gradle.sh` runs it in the container. |
| [Tools/IBCodegen](Tools/IBCodegen) | `ibcodegen`, which compiles `.xib` and `.storyboard` files to Swift and rewrites `@IBOutlet` for Android (see [Interface Builder files](#interface-builder-files)). It's a separate package, with its own tests and the fixtures in `Fixtures/`. |
| [Tools/ObjCMigrate](Tools/ObjCMigrate) | `objc-migrate`, which rewrites an app's Swift for Android without Objective-C interop, on swift-syntax (see [Migrating Objective-C code](#migrating-objective-c-code)). It's a separate package with its own tests, and uses IBCodegen's outlet rewrite. |
| [Tests](Tests) | `RasterizerTests`, `TextEngineTests`, `CompositorTests` (the `SoftwareRenderer` reference and shortcut tests), `UIKitTests` (run on Linux with `HeadlessPlatform`; `InterfaceBuilder/Generated` holds IBCodegen's output for its fixtures, which `make ib-fixtures` regenerates), and for the other frameworks `OSLogTests`, `CryptoKitTests`, `CombineTests`, `SwiftUITests` (also on `HeadlessPlatform`, with `MapTests` for MapKit's SwiftUI `Map`), `SwiftUIIsolationTests` (in the Swift 6 mode: the modifiers Swift 6 code may call off the main actor), `ObjectiveCTests`, `ObjectiveCMacrosTests`, `SwiftUIMacrosTests`, `DeveloperToolsSupportMacrosTests`, `UIKitFoundationShimsMacrosTests` and `AppIntentsMacrosTests` (the macros' expansion tests), `DeveloperToolsSupportTests` (previews in a file that imports only UIKit), `CommonCryptoTests` (CommonCrypto against NIST's AES vectors, and zlib), `SecurityTests` (the SecItem calls on in-memory encrypted-file storage), `CoreLocationTests` (the value types, the manager and geocoder on fake services), `MapKitTests` (the geometry, the map view and snapshotter on a fake tile source, and iOS-style code that must compile), `UserNotificationsTests`, `UserNotificationsUITests`, `AppIntentsTests` (also `LocalizedStringResource`), `IntentsTests`, `WidgetKitTests`, `CoreSpotlightTests`, `MessagesTests`, `CompressionTests`, `GLKitTests`, `CoreImageTests` (XCTest; see [Core Image](#core-image)), `CoreMediaTests`, `CoreDataTests` (contexts, stores, model files and fetched results controllers), `UIKitFoundationShimsTests` (Foundation API that Android's lacks, such as `NotificationCenter.notifications(named:)` and `NSPredicate(format:)`), `SystemAppsTests` for the values of PassKit, Contacts, EventKit and StoreKit (with StoreKit's purchases, subscriptions and payment queue on `LocalStoreProvider`), and `SystemFrameworksTests` for Network (and `CFNetworkCopySystemProxySettings`), CoreTelephony, Symbols, DeviceCheck, AppTrackingTransparency, AdSupport, MetricKit, LinkPresentation, DeclaredAgeRange and Accessibility, and `ReexportTests`, a file per framework that imports only it and uses Foundation's names (see [Imports and re-exports](#imports-and-re-exports)). The suites of frameworks over UIKit that share its one app and window state are in `UIKitTests`: `WebKitTests` and `SafariServicesTests`, the system apps' controllers and stores ([SystemAppControllersTests.swift](Tests/UIKitTests/SystemAppControllersTests.swift)), the media frameworks' `MediaFrameworksTests` over fake media services, and `UserNotificationsAppTests`, and `BaseFrameworksTests` for CoreText's lines and frames, `CATextLayer` and the CoreFoundation names, which use UIKit's text engine. `UIKitTests/MainBundleTests` covers how `Bundle.main` is laid out on the device, and `UIKitTests/FoundationShimsTests` the Foundation API UIKitFoundationShims and UIKit add (`#bundle`, document reading). |
| [Examples/HelloUIKit](Examples/HelloUIKit) | The example app: its own package depending on `../..`, one view controller per screen and demo in `Sources/HelloUIKit`, its `Android/AndroidManifest.xml`, and in `Resources` an `Info.plist`, localized strings, an asset catalog and a JSON file that `PACKAGING=gradle` puts in `Bundle.main`. |
| [Examples/FrameworksDemo](Examples/FrameworksDemo) | The frameworks' smoke test: its package, the checks in `Sources/FrameworksDemo` (system and crypto, services, and view controllers), a manifest with the permissions and components the frameworks need, and an `Info.plist` with iOS's usage descriptions. |
| [Android/res](Android/res) | Android resources every app gets: the `Theme.UIKit` activity theme (light and night). |
| [Android/java](Android/java) | Java every app gets: [AccessibilityBridge.java](Android/java/com/soumyamahunt/androidkit/AccessibilityBridge.java), the `AccessibilityNodeProvider` TalkBack reads UIKit's views through (see [Accessibility](#accessibility)), [TextInputBridge.java](Android/java/com/soumyamahunt/androidkit/TextInputBridge.java), the view whose `InputConnection` the input method edits UIKit's text through (see [Text input](#text-input)), [UIKitActivity.java](Android/java/com/soumyamahunt/androidkit/UIKitActivity.java), NativeActivity with `onNewIntent`, for URLs opened while the app runs (and the Picture in Picture callbacks), [TextServicesBridge.java](Android/java/com/soumyamahunt/androidkit/TextServicesBridge.java) for spell checking, and the helpers for [Documents, printing and notifications](#documents-printing-and-notifications): `DocumentsBridge`, `UIKitFileProvider`, `NotificationBridge`, `UIKitNotificationReceiver` and `WebViewBridge`. The other frameworks' helpers are [LocationBridge.java](Android/java/com/soumyamahunt/androidkit/LocationBridge.java) for [CoreLocation](#corelocation), [UserNotificationBridge.java](Android/java/com/soumyamahunt/androidkit/UserNotificationBridge.java) for [UserNotifications](#usernotifications), [SystemAppsBridge.java](Android/java/com/soumyamahunt/androidkit/SystemAppsBridge.java) for the [system apps' frameworks](#system-apps-frameworks), [MediaBridge.java](Android/java/com/soumyamahunt/androidkit/MediaBridge.java) (permissions and `MediaStore`) and [PlayerBridge.java](Android/java/com/soumyamahunt/androidkit/PlayerBridge.java) (a `MediaPlayer` on a `TextureView`), [GLSurfaceBridge.java](Android/java/com/soumyamahunt/androidkit/GLSurfaceBridge.java) (the `TextureView` panel a `GLKView` draws into with EGL) and [CaptureBridge.java](Android/java/com/soumyamahunt/androidkit/CaptureBridge.java) (Camera2 and `MediaRecorder` on a `TextureView`), [AudioRouteBridge.java](Android/java/com/soumyamahunt/androidkit/AudioRouteBridge.java) (`AudioManager`'s devices and the speaker), [PictureInPictureBridge.java](Android/java/com/soumyamahunt/androidkit/PictureInPictureBridge.java) (the activity's Picture in Picture) and [SpeechBridge.java](Android/java/com/soumyamahunt/androidkit/SpeechBridge.java) (`TextToSpeech` for `AVSpeechSynthesizer`) for the media frameworks, [ConnectivityBridge.java](Android/java/com/soumyamahunt/androidkit/ConnectivityBridge.java), the default network callback behind `NWPathMonitor`, and [ServiceDiscoveryBridge.java](Android/java/com/soumyamahunt/androidkit/ServiceDiscoveryBridge.java), `NsdManager` behind `NWBrowser` and Bonjour advertising (see [Network](#network)), [CallStateBridge.java](Android/java/com/soumyamahunt/androidkit/CallStateBridge.java), the call state behind `CTCallCenter`, and [NetworkSlicingBridge.java](Android/java/com/soumyamahunt/androidkit/NetworkSlicingBridge.java), the prioritized networks behind `CTSlicingManager` (see [CoreTelephony](#coretelephony)), and [CredentialsBridge.java](Android/java/com/soumyamahunt/androidkit/CredentialsBridge.java), Credential Manager behind the shared web credentials (see [Security](#security)). Both packaging paths compile everything in this folder. |
| [Android/gradle](Android/gradle) | The Gradle project `package-gradle.sh` builds the APK with. It takes everything from `-Pandroidkit.*` properties, so apps don't edit it. |
| [Scripts](Scripts) | `collect-libs.sh` gathers the app's `.so` files (runs in the container). `package-apk.sh` builds and signs the APK (runs on the Mac). `package-gradle.sh` does the same with Gradle, Maven libraries and iOS resources (runs in the Gradle container). `theme-asset.sh` checks `THEME` or `THEME_FILE` and writes the theme that `package-apk.sh` packages. `compile-shaders.sh` compiles the shaders. `check-docs.py` checks that the links, paths, file names, `make` targets and products this README and CONTRIBUTING.md mention exist (runs on the Mac). `check-jni.py` checks the Swift sources' JNI lookups against the Java (`make check-jni`). |
| [Docker](Docker) | The build container's `Dockerfile` and entry point, and `Dockerfile.gradle` and `gradle-entry.sh` for the Gradle packaging image. `cache/` (git-ignored) holds the SDK download and, after `make apk VALIDATION=1`, the Vulkan validation layer. [.dockerignore](Docker/.dockerignore) sends only the SDK bundle and the scripts to `docker build`. |

## How it works

### API surface

UIKit's whole public API exists, so unchanged code compiles, and no member traps for being unimplemented
(`make coverage` counts them). The few members Android can't do at all are marked unavailable on Android, so
using one is a compile error that says why (see [Limits](#limits)). When a new SDK adds members, the generator writes them as **stubs** that stop the
app with a message naming the member, e.g. `UIKit: UIView.newMember() is not implemented on Android` (see
`_unimplemented` in [Unimplemented.swift](Sources/UIKit/Implemented/Unimplemented.swift)), until they're
written by hand. Members that exist but do less than on iOS are listed in [Limits](#limits). Optional protocol requirements
that iOS checks with `respondsToSelector:` are called through `_OptionalRequirement.probe` instead.

[UIKitStubGen](Tools/UIKitStubGen/Sources/UIKitStubGen/main.swift) builds the surface from symbol graphs
in `build/symbols`:

- `ios/` holds the UIKit and UIUtilities graphs (with their extension graphs), from Xcode's iOS SDK.
- `android/` holds the Android SDK's stdlib, Foundation and Dispatch, so the generator knows what exists there.
- `values.json` holds the real values of UIKit's constants. `make stub-values` regenerates it.

It writes `Sources/UIKit/Generated`, the placeholder modules, the stub regions inside hand-written files
and `build/stubgen-report.txt`. Declarations whose types don't exist on Android are skipped and listed
in the report. `make coverage` summarises the report's first line: stub members versus members that
work, whether hand-written or generated with real values. `build/` isn't committed, so on a fresh checkout
run `make symbols` (Xcode for `ios/`, the build container for `android/`) and `make stub-values` before
`make stubs`. The generator stops if `android/` or `values.json` is missing: without them, constants would become
stubs and Android's Foundation types placeholders, rewriting a few hundred committed files. The generator's own tests run on the Mac with `swift test --package-path Tools/UIKitStubGen`.

**The other frameworks** get the same treatment. For each framework module (CoreLocation, AVFoundation, SwiftUI and
the rest; the list is `frameworkModules` in [Frameworks.swift](Tools/UIKitStubGen/Sources/UIKitStubGen/Frameworks.swift)),
the generator reads the iOS graphs `make symbols` extracts into `ios/`, leaves out everything the module's hand-written
sources (and the modules it depends on) already declare, and writes the rest to `Sources/<Module>/Generated`:

- Missing types in full, with trapping members. Members a hand-written type lacks go in an extension of it, an enum's
  missing cases as static members of the same spelling. Option sets and raw-value enums get their real raw values.
- Stored properties become computed ones, designated initializers convenience ones (extensions can't have the
  others), and requirements of a generated protocol get trapping defaults, so iOS types that conform still compile.
  An Objective-C method's `async` form is written beside its completion-handler form, as iOS has both. Default
  arguments keep their iOS spelling when every name in them exists here and the value fits the parameter
  (`= Configuration()`, `= .init()`, `= .protocolCode(.normalClosure)`, `= Int.max`, `= T.self`, `= [.down, .repeat]`);
  the others are left out, so those arguments must be passed.
- Imports follow `Package.swift`: generated code names only types of the module and the libraries it depends on.
  Types from other packages count when their checkouts are in `.build`, which any `swift build` leaves there.
- What Swift can't express as a stub is skipped and listed in the report with the reason: declarations that name a
  type Android doesn't have, opaque results (`some View`) of protocols `Never` doesn't conform to, typealiases only
  the compiler can infer, `Span` and other non-escapable API, conformances whose requirements can't be stubbed
  (Sequence and Collection among them), and overloads that would make calls to a hand-written one ambiguous.
- [Tools/UIKitStubGen/Unavailable](Tools/UIKitStubGen/Unavailable/README.md) lists, per module, the API Android can't
  do at all; those generated declarations are marked `@available(Android, unavailable)` with the reason. An entry can
  name another framework's type the module's API uses (Metal's `MTLTexture` in Core Image's), which Android doesn't
  have: the module then declares it as an empty unavailable type, so that API is generated unavailable rather than
  left out. The report lists the entries that matched nothing it wrote, and those a type's entry already covers.

`make stubs MODULES=CoreLocation,MapKit` regenerates only those modules. The report's `framework` lines count, per
module, the iOS symbols, the hand-written ones, the generated ones that work (constants, typealiases, enum cases), the
stubs, the unavailable ones and the skipped ones; `make coverage` prints them as a table under UIKit's line.

**Implementing a type:**

1. Move it into a file under `Sources/UIKit/Implemented`, starting from its generated declaration.
2. Write the members you implement.
3. Add an empty `// MARK: @generated stubs begin <Type>` / `// MARK: @generated stubs end` region inside
   the class body (see `UILabel.swift`).
4. Run `make stubs`. The generator leaves out what you wrote, drops the type from `Generated/`, and puts
   the remaining stubs into your region, where subclasses can still override them. Hand-written structs
   and enums without a region get their stubs in an extension.
5. Run `make build test` and commit the regenerated files with your change.

**Main-actor isolation:** UIKit's types, protocols and members are `@MainActor` where iOS's are, and written
`@preconcurrency @MainActor`. On iOS they come from Objective-C, so Swift sees them as pre-concurrency API: Swift 5
code can use a view, `present(_:animated:)` or `NSCollectionLayoutSize` from nonisolated code with no diagnostic, and
Swift 6 code gets a warning, not an error. A Swift module only behaves that way with the attribute, so the generator
adds it to every `@MainActor` it emits, and hand-written public and open declarations carry it too. The same goes for
the other frameworks whose types are views, view controllers or their delegates (WebKit, MapKit, SwiftUI and the
rest), and for SwiftUI, whose own interface on iOS is marked the same way. API that is Swift-only on iOS and strictly
`@MainActor` there stays strict here: StoreKit's `AppStore.requestReview(in:)`, DeclaredAgeRange, App Intents and
Accessibility. Closure types keep the isolation iOS gives them: `UICollectionViewCompositionalLayoutSectionProvider`
isn't main-actor isolated on iOS either. One difference remains in Swift 5: using a view from a `@Sendable` closure
that isn't isolated (`DispatchQueue.global().async`) gets a warning here and none on iOS, where Swift 5's minimal
checking is more lenient with Objective-C API than with a Swift module's. A few SwiftUI members that aren't isolated
on iOS (`PresentationMode.dismiss()`, `ScrollViewProxy.scrollTo(_:anchor:)`,
`PrimitiveButtonStyleConfiguration.trigger()`) are `@preconcurrency @MainActor` here, so Swift 6 code calling them off
the main actor gets a warning. The other way round, the modifiers that only build a view value are `nonisolated`, as on
iOS: `modifier(_:)`, the layout modifiers (`padding`, `frame`, `offset` and the like), backgrounds, overlays, borders,
opacity, clipping, shadows, transforms, fonts, colors, `environment(_:_:)` and the other text and environment
modifiers. Swift 6 code can call them from a nonisolated `extension Shape` or `extension View` helper. The rest of
`View`'s modifiers (gestures, lifecycle actions, presentation, navigation and scrolling) are still main-actor isolated.

**Sendable types:** as on iOS, `UIColor` and `UIFont` are `Sendable` (`@unchecked`: neither changes once made), so
Swift 6 code can keep them in `Sendable` enums and in static constants.

### App lifecycle and threads

The manifest's activity is `android.app.NativeActivity`, or AndroidKit's `UIKitActivity` subclass of it,
which HelloUIKit uses so URLs opened while it runs reach it (see [System and environment](#system-and-environment)).
`hasCode="true"` is only for that class and the other helpers of [Android/java](Android/java) in
`classes.dex`; plain NativeActivity with `hasCode="false"` still works, without them. The activity loads
`lib/arm64-v8a/libmain.so`, which is the app, linked as a shared library (see the example's
[Package.swift](Examples/HelloUIKit/Package.swift)). `ANativeActivity_onCreate` in
[ndk.c](Sources/CAndroidNDK/ndk.c) calls the app's `main()`, which `@main` on the app delegate generates.
That runs UIKit's launch sequence, attaches input, vsync and the main dispatch queue to the main
thread's looper, and returns. From then on the activity's looper drives everything, so `DispatchQueue.main`
and `@MainActor` work as on iOS.

`main()` runs once a process. Android can destroy the activity and create another in the same process: for
a configuration change the manifest's `configChanges` doesn't list, or with "Don't keep activities". The new
activity's `ANativeActivity_onCreate` then hands it to the running app (`auk_activity_recreated`, which
`NDKPlatform.attach` handles): the same `UIApplication`, windows and view controllers carry on, with the new
activity's callbacks, window (and a new presenter), input queue and JNI services, and redraw. Callbacks from
an activity the platform has moved on from are ignored, and between the old activity's `onDestroy` and the
new one `NDKPlatform.activity` is nil (NativeActivity frees it), so nothing reaches the freed one. Destroying
one the system means to recreate doesn't end the app, which sees background and foreground only. Back with
nothing left to go back to moves the task to the back (the app enters the background, as with Home).
Destroying a finishing activity (`finish()`) posts `sceneDidDisconnect` and `willTerminate`, then ends the process
once the activity's `onDestroy` returns, as iOS does after `willTerminate`: launching the app again starts it
afresh.

**Startup.** A cold start of a release build of HelloUIKit on the emulator (Android 16, one CPU) takes 0.25 to 1 s of
main-thread CPU, with how fast the host runs the emulator at the time. About a fifth goes to Android starting the
activity and loading the libraries, over a third to the first Auto Layout pass, a fifth to drawing the layers, and the
rest to launch code, setting up Vulkan and presenting (creating the pipeline takes a few milliseconds, so there's no
pipeline cache). The time on the clock varies more, from 0.3 s to over 2 s on the same build. The first launch after an
install takes about 0.3 s longer than later ones.

**Staying responsive.** "App isn't responding" means the main thread didn't handle input for 5 s. Drawing a frame with
Vulkan, or rebuilding its swapchain, gives up after a limit (see [Rendering](#rendering)); tearing the renderer down
with its window (`vkDeviceWaitIdle`) and the software renderer (`ANativeWindow_lock`) still wait without one. The text
controls ask for the keyboard's and the spell checker's languages on background queues, as Android's system services
can take seconds to answer while the system is busy, and the edit menu shows without spelling corrections when the
spell checker takes over a second. An app's own calls to `UITextChecker` and `UITextInputMode.activeInputModes` wait
for the answer, as their results are returned directly. Single system calls, such as showing the keyboard or reading
the clipboard's description and the accessibility settings when the window gains focus, are still made on the main
thread.

### Drawing off the main thread

As on iOS, text and drawing work on any thread: making `UIFont`s, measuring and drawing strings
(`NSString`, `NSAttributedString`), `UIGraphicsImageRenderer` and `UIGraphicsBeginImageContext`, PDF contexts,
`UIBezierPath` and `CGContext`, and loading, decoding, tinting and drawing `UIImage`s (assets and symbols
included). Threads can share fonts, colors, images and attributed strings nobody is changing. Anything
mutable (a context, a path, TextKit's `NSTextStorage`, `NSLayoutManager` and `NSTextContainer`) belongs to one
thread at a time, and views and layers to the main one.

- **Per thread**: the graphics context stacks and `UITraitCollection.current` are each thread's own
  ([ThreadState.swift](Sources/UIKit/Implemented/Graphics/ThreadState.swift)). Off the main thread the current
  traits are the main screen's until `performAsCurrent(_:)` or a set says otherwise, so a dynamic color there
  doesn't see a view's override (`overrideUserInterfaceStyle`): resolve it first, or pass the view's traits along.
- **Shared, locked**: the font collection and its faces, the image, symbol and color caches, and the screen's
  scale and traits. `FontFace` keeps FreeType, which allows one thread at a time in a face, behind a lock a
  face; HarfBuzz's fonts are immutable and need none; and glyph images have a lock of their own, held only to
  look one up, so a thread whose glyphs are cached never waits for another's rendering. Only reading
  the font list and color sets calls the platform with a lock held.
- **Attributed strings**: in the open-source Foundation that Linux and Android use, two threads reading one
  `NSAttributedString`'s attributes at once can crash (seen on Linux), even if nobody changes it. UIKit takes
  turns reading the strings it's given
  ([SharedAttributedStrings.swift](Sources/UIKit/Implemented/Text/SharedAttributedStrings.swift)), so threads can
  measure and draw one that a label shows, or each fill their own `NSTextStorage` or `NSTextParagraph` from it. It
  can't guard an app's own calls (`attributes(at:effectiveRange:)`, `enumerateAttributes`,
  `NSAttributedString(attributedString:)`): give each thread its own copy for those, made before the threads start.

The stress tests ([FontConcurrencyTests](Tests/TextEngineTests/FontConcurrencyTests.swift),
[BackgroundDrawingTests](Tests/UIKitTests/BackgroundDrawingTests.swift)) compare what many threads make with what one
does. `make test SANITIZE=thread FILTER='FontConcurrencyTests\|BackgroundDrawingTests'` runs them under
ThreadSanitizer, which sees this package's code (FreeType and HarfBuzz too) but not inside Foundation.

### Rendering

Each frame, UIKit's layers are snapshotted into a render tree. The [Compositor](Sources/Compositor)
flattens the tree into a draw list of rounded-rect quads (colors, textures, borders, shadows, clips),
which a presenter draws into the window. On Android that is the
[VulkanPresenter](Sources/VulkanRenderer/VulkanPresenter.swift): one instanced quad pipeline whose
fragment shader draws rounded rects, border rings, blurred shadows, textures and rounded clips (a radius for
each corner, so a sublayer that clips itself along its parent's rounded corners keeps them), with
textures cached by their compositor ID and version. It's installed through
`NDKPlatform.presenterFactory`. When Vulkan can't start, the log says why
("Vulkan unavailable, falling back to software: …") and the CPU `SoftwareRenderer` takes over, which is
slower: on the emulator HelloUIKit's home screen (1080×2400) takes about 30 ms a frame while the card is dragged,
in debug and release builds alike (it took about 125 ms before the shortcuts below). It fills solid runs a
row at a time, works out the coverage once a row where it can't change (along the straight middle of
rounded rects and shadows), skips clips that cover the whole item, skips the clear under an opaque
full-screen background, copies textures drawn texel for pixel and skips clear texels, all with exactly
the pixels the full per-pixel computation gives (see `SoftwareRendererShortcutTests`).
Vulkan can also fail mid-run: a lost device or surface, a swapchain that can't be rebuilt, a failure after
the frame's image was acquired, or a frame that fails three times running (each failure is retried at
once, so no frame is dropped) make `present` return false, and `NDKPlatform` tears the Vulkan presenter down, draws the
frame again in software and stays in software for the rest of the process ("The vulkan presenter failed:
switching to software rendering"). The presenter draws pre-rotated (in the display's orientation, with the
swapchain's `preTransform` set to the surface's current transform), as Android recommends, so the
compositor doesn't rotate each frame.

Presenting happens on the main thread, so the presenter never waits without a limit for the GPU to finish an
earlier frame or for the display to hand over an image: after 250 ms it gives the frame up ("Vulkan frame
skipped: …"), the app goes on handling events, and `NDKPlatform` draws the frame again at the next vsync.
When Android asks for the window to be redrawn (`onNativeWindowRedrawNeeded`, at launch and after a resize),
the frame is drawn before the callback returns, as Android shows the window right after it.

Android system properties, set with `adb shell setprop <name> <value>` before launching the app, help test
the renderers, accessibility and text input (`adb shell setprop <name> "''"` clears one):

| Property | What it does |
| --- | --- |
| `debug.uikit.renderer` | `software` or `vulkan` forces that presenter. |
| `debug.uikit.vulkan.fail_after` | `N` makes every Vulkan frame from the Nth on fail like a lost device, to try the fallback. |
| `debug.uikit.vulkan.skip_every` | `N` (2 or more) makes every Nth Vulkan frame give up as if the GPU or the display were stuck, to check that it's drawn again. |
| `debug.uikit.frametimes` | `1` logs how long `SoftwareRenderer` takes for each frame ("Software frame: … ms"). |
| `debug.uikit.accessibility` | `1` logs the accessibility tree TalkBack sees, its focus moves and the actions it performs ("Accessibility tree: …"). |
| `debug.uikit.ime` | `1` logs every call the input method makes through the [text input bridge](#text-input), and the thread it came on. |

`make apk VALIDATION=1` packages Khronos' validation layer (the official Android build of
`VVL_VERSION` in the Makefile, downloaded to `Docker/cache/` and checked against its SHA-256) and marks
the APK debuggable. The presenter then enables `VK_LAYER_KHRONOS_validation` and logs its warnings and
errors to logcat as "Vulkan validation warning: …" / "Vulkan validation error: …" (the first 200).
HelloUIKit runs clean under it: home, details and back, dragging the card, backgrounding and
relaunching, and rotating to both landscapes.

The GLSL in `Shaders/` must match the `SDF` shape math in
[SoftwareRenderer.swift](Sources/Compositor/SoftwareRenderer.swift). `make shaders` compiles the
shaders to SPIR-V arrays in `Sources/VulkanRenderer/Shaders.swift`, which is checked in, so builds don't
need `glslc`.

Layer contents (`draw(_:)`, images, text) are drawn on the CPU by [Rasterizer](Sources/Rasterizer)
through `CGContext`, and uploaded as textures.

### Animation

Core Animation runs in the frame loop: each frame `CALayer._advanceAnimations` moves time on, and
the render tree is built from presentation values (`presentation()`), so basic, keyframe, spring,
group and transition animations, timing functions, the `CAMediaTiming` properties of animations and the
`beginTime`/`speed`/`timeOffset` of layers (so `layer.speed = 0` pauses a layer tree), delegates,
`CATransaction` completions and implicit actions behave as on iOS. Shape layers (with
`strokeStart`/`strokeEnd`), gradient layers (axial, radial, conic) and replicator layers are drawn on the
CPU, as are text layers (see [CoreText and text layers](#coretext-and-text-layers)); a 3D `m34` perspective is drawn projectively by both renderers.
A layer's `mask` clips to the mask's frame and corner radius, except that a gradient layer masked by a shape
layer (with no transform of its own) shows only where the shape draws, as SwiftUI's gradient-filled and
gradient-stroked shapes need.
[UIView+Animation.swift](Sources/UIKit/Implemented/Views/UIView+Animation.swift) maps UIView's block
API onto layer animations (additive for position, bounds and transform, so interrupted animations
blend), including springs, keyframes, transitions and `perform(.delete)`;
[UIViewPropertyAnimator](Sources/UIKit/Implemented/Animation/UIViewPropertyAnimator.swift) drives the
same animations by fraction for scrubbing, pausing and reversing. When no frames come (headless tests, or
the app's frame loop stopped), a main-queue timer advances the animations instead, so they and their
completions still end on time. Views that animate without `.allowUserInteraction` don't take touches until
they finish, as on iOS; UIKit's own menus, swipe actions and list updates pass that option.
`UIVisualEffectView` blurs what's behind it: the Vulkan presenter splits the frame's render pass at the
effect, copies the drawn frame into a half-size mipmapped texture and samples it with a tent filter
(the software renderer blurs the pixels directly). [UIVisualEffectView.swift](Sources/UIKit/Implemented/Views/UIVisualEffectView.swift)
has the blur materials' tints, and approximates `UIGlassEffect` as a light, saturated blur with a hairline
light rim and a soft shadow drawn only outside the shape (the compositor knocks the shape out of the shadow, so
it never shows through the translucent material); the effect takes the view's corners whether or not it masks to bounds, as on iOS.
`UIButton.Configuration.glass()` and `.clearGlass()` draw the same glass behind label-colored content. Themes without
glass, such as `.material`, draw surfaces of their own instead ([Controls in themes](#controls-in-themes)).
[UIDynamics.swift](Sources/UIKit/Implemented/Animation/UIDynamics.swift) is a small rigid-body solver
for `UIDynamicAnimator` and its behaviors, stepped from a display link in 1/120 s substeps (one on the first frame, two in a 1/60 s frame whatever the
timestamps' rounding), with
`resistance` damping as iOS does it. `UIFieldBehavior`'s fields follow the force laws, default falloffs and minimum
radius measured on iOS (a spring field pulls with a force of `strength` × distance), except noise and turbulence,
which are smooth pseudo-random fields of their own. The HelloUIKit example has
[AnimationDemoViewController](Examples/HelloUIKit/Sources/HelloUIKit/AnimationDemoViewController.swift),
showing each of these.

### Text

[TextEngine](Sources/TextEngine) reads the system's font list through `ASystemFontIterator`, which opens
every installed font, so [FontListCache](Sources/UIKitPlatform/FontListCache.swift) keeps the list in the
app's code cache folder for later launches, until the system build or the font folders' modification times
change or a font is gone. TextEngine opens each face in FreeType (outlines, rasterizing) and HarfBuzz
(shaping, with the font's file mapped rather than read into memory), lays out paragraphs with line
breaking, alignment and truncation, and falls back to other fonts for characters a face lacks. Fonts are
chosen per grapheme cluster (`TextLayout.itemize`), so a combining mark or a ZWJ sequence never splits
between faces, and a cluster in emoji presentation (an emoji-default character, a VS16 selector, a keycap,
a ZWJ sequence) uses a color emoji font that has its base character
(`FontCollection.emojiFallback`) even when the primary face has a text glyph for it. Android
lists its variable fonts only once, at regular weight, so `FontCollection` makes the bold and italic
instances itself through the `wght` and `ital` (or `slnt`) axes. System fonts use the device's default sans-serif,
which `AFontMatcher` names: Roboto, or the manufacturer's own font. Roboto's condensed entries are filed as a separate
"Roboto Condensed" family, which `UIFont.systemFont(ofSize:weight:width:)` uses. With no font files at all
(a Linux test host without any), text draws nothing but still measures, at half an em a character and the
font's fallback line height, so labels and Auto Layout keep working.

Color emoji are painted in Swift from HarfBuzz's paint callbacks (`ColorGlyphPainter` in
[Sources/TextEngine](Sources/TextEngine)). That covers COLRv1 fonts (Noto Color Emoji on Android 13 and later)
with gradients and blend modes, and CBDT/sbix bitmap fonts, whose PNGs are decoded through
`FontFace.pngDecoder`, which UIKit sets to the platform's `AImageDecoder`, and all of COLRv1's blend
modes, the HSL ones (hue, saturation, color, luminosity) included. Color glyphs are drawn as images, faded
by the text color's alpha, except that COLR `foreground` paints take the text color (glyphs that have them
are cached per color). Text shadows (`NSShadow`) fall under color glyphs too, shaped by their alpha.

TextKit 1 ([Implemented/Text/TextKit](Sources/UIKit/Implemented/Text/TextKit)) runs on the same shaping:
`NSTextStorage` reports edits (`edited`, `processEditing`, its delegate and notifications) to its layout
managers, and `NSLayoutManager` lays the text out with `_Typesetter` (Typesetter.swift) into one or more
`NSTextContainer`s, around their exclusion paths, with tab stops, `NSTextList` markers, `NSTextTable` cells
and `NSTextBlock` borders, attachments and the delegate's spacing and line-break hooks, then answers geometry
questions and draws (`drawBackground`, `drawGlyphs`, `drawUnderline`, which subclasses can override). There's
one glyph per UTF-16 unit, and layout is redone for all the text after a change. An `NSTextStorage` subclass
that keeps its own backing string and overrides the primitives (calling `edited` with the range before the
edit, as on iOS) works too: each `edited` call copies the change into Foundation's storage, and the other
mutators go through the subclass's primitives. Attributed strings with tabs, attachments, lists or tables also
go through it when drawn or measured (labels too). `UITextView` runs on TextKit 1 unless asked otherwise: its
`textStorage`, `layoutManager` and `textContainer` are the real stack (`init(frame:textContainer:)` takes
yours; `init(frame:)` is a convenience initializer, as on iOS, so a subclass that overrides the two designated
initializers inherits it and `init()`), edits made to the storage show, attachments with a view provider get their view hosted in the line,
and links (and, in text that isn't editable, web links, email addresses and phone numbers found by a small
built-in detector) take `linkTextAttributes` and act on a tap through the delegate, opening with
`UIApplication.open` by default. `UITextView(usingTextLayoutManager: true)`, or a container whose
`textLayoutManager` you set up, puts the view on [TextKit 2](#textkit-2) instead, with the same editing,
links, attachments, find and formatting; asking such a view for its `layoutManager` moves it to TextKit 1 for
good, as on iOS.

`AttributedString(nsAttributedString)` and `NSAttributedString(attributedString)` convert as on iOS
([AttributedStringBridging.swift](Sources/UIKit/Implemented/Text/AttributedStringBridging.swift)), which
swift-corelibs-foundation can't: an attribute crosses when UIKit's scope has a key for it (font, colors, paragraph
style, kern, tracking, baseline offset, underline and strikethrough styles and colors, shadow) or it's Foundation's
link or inline presentation intent; others are dropped, and the `including:` variants take the same keys.
`AttributedString(markdown:)` parses inline Markdown ([AttributedStringMarkdown.swift](Sources/UIKitFoundationShims/AttributedStringMarkdown.swift)):
`*emphasis*`, `**strong**`, `` `code` ``, `~~strikethrough~~`, inline links and backslash escapes, giving
`inlinePresentationIntent` and `link` runs. Block syntax (headings, lists, quotes) stays as text, without
`presentationIntent`; whitespace is collapsed unless the options ask to keep it. SwiftUI's `Text` draws the intents
as iOS does (bold, italic, monospaced, struck through). `NSRange(_:in:)` and `Range(_:in:)` convert attributed
string ranges by UTF-16 offset.

### TextKit 2

TextKit 2 ([Implemented/Text/TextKit2](Sources/UIKit/Implemented/Text/TextKit2)) lays text out on TextEngine,
apart from TextKit 1, though both draw attachments, decorations and list markers the same way.
`NSTextContentStorage` splits its attributed string (an `NSTextStorage` by default) into `NSTextParagraph`s
(or its delegate's), with opaque locations that are UTF-16 offsets. `NSTextLayoutManager` keeps one
`NSTextLayoutFragment` per element in document order. A fragment has an estimated size until something lays it
out (`.ensuresLayout`, `ensureLayout(for:)`, the viewport controller, its `textLineFragments`), and edits lay
out again only the paragraphs whose text changed: the rest keep their elements (unless the storage has a
delegate), fragment objects and layout. Finding the fragments at a point or in the viewport is a binary search
over their (estimated) frames. `NSTextViewportLayoutController.layoutViewport()` lays out only the fragments
in the delegate's `viewportBounds(for:)`, between the will/did-layout calls. Selection geometry comes from
`enumerateTextSegments(in:type:options:using:)` and `enumerateCaretOffsetsInLineFragment(at:using:)`, and
`NSTextSelectionNavigation` moves and extends selections by character, word, sentence, line, paragraph and
document, up and down by column, and turns taps and drags into selections through its data source. Rendering
attributes (and links' `linkRenderingAttributes`) are drawn over the text without touching it. `NSTextList`
numbers `NSTextListElement`s (`"\t1.\t"` markers), and paragraphs with `textLists` draw their markers in the
indent. A text view on TextKit 2 is its viewport controller's delegate and draws through the fragments. The
demo is
[TextKit2DemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/TextKit2DemoViewController.swift), a
custom document view like Apple's TextKit 2 sample.

### Auto Layout

[Implemented/Layout](Sources/UIKit/Implemented/Layout) holds a Cassowary solver written in Swift
(`Cassowary.swift`) and the engine that feeds it (`LayoutEngine.swift`). The root of each view tree owns
one engine. When a pass runs, the engine adds or removes only the constraints that changed, solves,
and `UIView.layoutSubviews()` applies the frames. A `layoutSubviews()` override must call `super` for
constraint-based frames to apply. 1000 means required. Optional constraints are satisfied in priority
order, as on iOS: the solver's objective is lexicographic, so a constraint at priority 253 wins over any
number at 252 or below (an image view's hugging keeps its size beside a stretching button and labels). When required constraints conflict, the engine logs "Unable to simultaneously satisfy
constraints" once and breaks one of them. `UIStackView` builds its layout from constraints too. Changing
only constants (a header that follows the scroll offset, say) replaces just those constraints in the solver,
without going through the tree. So does a change to what the engine makes from one view alone, as iOS's engine
changes just those: its intrinsic content size (a label's text, a hosting view's content), its hugging or
compression resistance, or the frame of a view that translates its autoresizing mask. A stack view that arranges
again keeps the constraints that stay the same, so hiding an arranged view changes only its own. Adding or
removing constraints or views still solves the tree's constraints again (only those that changed go in and out of
the solver, but every view is visited).

Layout margins follow iOS 27: views start with none, a view controller's root view has at least
`systemMinimumLayoutMargins` at the sides (16 points in compact widths, 20 in regular ones) unless
`viewRespectsSystemMinimumLayoutMargins` is off, margins are measured from the safe area
(`insetsLayoutMarginsFromSafeArea`), and a view that `preservesSuperviewLayoutMargins` gets at least as much
as its superview's margins reach into it. As on iOS, a hidden stack view arrangement collapses just short of
required (an app's required size on it wins, without a conflict) and takes no room or spacing (between visible
views it sits half a spacing after the one before; at the end, against it), and a required
hugging or compression resistance gives way to the app's required constraints. A stack view that doesn't stretch
its views across its axis wraps them just above `fittingSizeLevel`, as iOS's does, so a self-sizing cell measured
at a large estimate still hugs them. Auto Layout sets a view's `bounds` each time it lays the view out, even at the
same size, and its `center` when it moves, as on iOS (assigning `frame` goes through neither), so a `bounds`
override that rounds a view's corners runs.

Approximations and gaps:

- Baselines come from the font's ascender and descender, and other views use their bottom edge.
- `readableContentGuide` is at most 672 pt wide, centred in the layout margins.
- `isBaselineRelativeArrangement` is ignored. `alignmentRectInsets` moves a view's own frame off its
  alignment rect, but its subviews are still placed from its frame.
- Constraints between a scroll view's own edges (or edge margins) and a view inside it are to its content area,
  as on iOS: they place the view in the content and size the content, as the content guide's would. Its size and
  centre are still its frame's. Its `contentLayoutGuide`
  sets `contentSize` from the constraints on the guide's size (with none, it keeps the size set in code),
  and its `frameLayoutGuide` follows the visible area. A constraint between a view inside a scroll view and
  one outside it (or the frame guide) takes the content offset into account, so such a view floats over the
  content as on iOS; the tree solves again whenever the offset of a scroll view such a constraint crosses
  changes.
- `keyboardLayoutGuide` covers the part of the view under the keyboard, or the bottom safe area while the
  keyboard is hidden (`usesBottomSafeArea`). It doesn't follow an undocked or floating keyboard.
- `NSLayoutConstraint.constraints(withVisualFormat:options:metrics:views:)` parses the whole visual format
  language ([VisualFormat.swift](Sources/UIKit/Implemented/Layout/VisualFormat.swift)): `-` is 8 points between
  views and the layout margin to the superview, and the options align views, space by baselines and pick
  left/right edges. A format it can't parse is logged ("Unable to parse constraint format") and gives no
  constraints, where iOS raises an exception.
- `hasAmbiguousLayout` is always false.
- Activating a constraint between views with no common ancestor logs an error instead of throwing.
- In a `.fill` stack view whose views have equal priorities, the first view stretches and the last shrinks.
- An arranged view with nothing sizing it along the stack's axis (an empty container view) is zero long there,
  never less, however the stack is sized (unless required constraints need it shorter).
- `directionalLayoutMargins` maps leading to left and trailing to right whatever the layout direction, and the
  system minimum margins come from the view controller's own size class.
- A view's safe area or layout margins changing solves the tree again only if the last solve read them
  (through a guide or a margin attribute), so a first layout pass doesn't solve once per view.

### Pickers, calendar and search

[Implemented/Pickers](Sources/UIKit/Implemented/Pickers) draws these controls in Swift, in the theme's look (see [Themes](#themes)):

- [UIPickerView](Sources/UIKit/Implemented/Pickers/UIPickerView.swift) gives each component a wheel, a
  `UIScrollView` whose rows sit on a cylinder (scaled and faded with their angle) and that snaps to a row
  after a drag or flick. Titles, attributed titles or reused views come from the delegate; tapping a row turns
  to it. Each wheel is an adjustable accessibility element ("Medium, 2 of 4"; swipe up or down to change).
- [UIDatePicker](Sources/UIKit/Implemented/Pickers/UIDatePicker.swift) builds its wheels, inline calendar or
  compact pills from the mode, style, locale, calendar and time zone, with column order and 12/24-hour time from
  the locale's date format. `.automatic` is compact (count-down and year-and-month are always wheels). A
  compact pill opens the calendar or time wheels in an overlay card
  ([PickerPopover.swift](Sources/UIKit/Implemented/Pickers/PickerPopover.swift)). A `minimumDate` later than
  the `maximumDate` switches both off, and with no `timeZone` set the calendar's is used, as on iOS. The date
  picker isn't an accessibility element itself: TalkBack goes to its wheels ("Month", "December"), days and
  compact buttons.
- [UICalendarView](Sources/UIKit/Implemented/Pickers/UICalendarView.swift) shares the month grid
  ([CalendarGrid.swift](Sources/UIKit/Implemented/Pickers/CalendarGrid.swift)) with the inline date picker:
  swipe or use the chevrons to change month, tap the title for month and year wheels (which stay inside
  `availableDateRange`). It supports single-date, multi-date and week-of-year selection, and dot, image and
  custom-view decorations. Tapping the selected date of a single-date selection clears it, unless the
  delegate's `canSelectDate` refuses `nil`.
- [UISearchBar](Sources/UIKit/Implemented/Pickers/UISearchBar.swift) wraps a
  [UISearchTextField](Sources/UIKit/Implemented/Pickers/UISearchTextField.swift) (magnifier, clear button,
  Search return key, tokens shown as chips before the text) with a prompt, cancel, bookmark and results-list
  buttons, and a scope bar. It works on its own or as a table's header view.

### Scrolling and gestures

Gesture recognizers see touches before views, as on iOS (`_TouchRouter` in
[UITouch.swift](Sources/UIKit/Implemented/Events/UITouch.swift)): they handle `require(toFail:)`,
simultaneous recognition, `cancelsTouchesInView` and `delaysTouchesBegan`. As on iOS, a one-finger
single-tap recognizer on an ancestor doesn't begin when the tap lands on an enabled `UIButton`: the button's
action gets it (`gestureRecognizerShouldBegin` in [UIControl.swift](Sources/UIKit/Implemented/Controls/UIControl.swift)).
The same recognizer doesn't begin when the tap lands on an enabled `UITextField` or an editable `UITextView`, which
begins editing instead, though, as on iOS, their `gestureRecognizerShouldBegin` still returns true
([UIGestureRecognizer.swift](Sources/UIKit/Implemented/Events/UIGestureRecognizer.swift)).
[UIScrollView](Sources/UIKit/Implemented/Views/UIScrollView.swift) scrolls with its public
`panGestureRecognizer`, zooms with a `UIPinchGestureRecognizer`, and moves its content by changing
`bounds.origin`. A `CADisplayLink` drives the deceleration (iOS's exponential `decelerationRate`),
rubber-banding, spring-back, paging and indicator fades, using frame timestamps so the motion doesn't
depend on the frame rate. The content follows the finger less the 10 points it takes to recognize a drag,
even when the drag begins late (after a slow frame, or once a recognizer it waits for fails), and a scroll
view shows an indicator only for an axis whose content is larger than its bounds. As on iOS, the content
doesn't see the edges of the safe area that `adjustedContentInset` already covers, so margins built on the
safe area don't grow as content scrolls under a bar. Content touches are delayed for 150 ms and cancelled when a drag starts, as on
iOS; a control that already has the touch keeps it unless `touchesShouldCancel(in:)` is overridden. A drag
that starts on an editing text field and turns into a scroll undoes the selection the field began. A text field or text view that becomes first responder, or
whose keyboard comes up, scrolls itself into view in the scroll views around it, as on iOS.
`HelloUIKit`'s `ScrollViewDemoViewController` shows scrolling, paging, a button and a text field inside a scroll view.

Besides tap, pan, pinch and long press (with `numberOfTapsRequired` taps before the press), there are
`UISwipeGestureRecognizer` (50 pt within 0.5 s along `direction`), `UIRotationGestureRecognizer` (which
recognizes with a pinch when the delegate allows it) and `UIScreenEdgePanGestureRecognizer` (touches that
start within 20 pt of the top or bottom of `edges`, or 44 pt of the left or right, since Android's back
gesture takes the outer edge of those sides), in [Events](Sources/UIKit/Implemented/Events). The delegate's
`shouldReceive` for touches and events, `allowedTouchTypes` (a mouse is `.indirectPointer`) and
`requiresExclusiveTouchType` decide which touches a recognizer gets. `UIHoverGestureRecognizer` follows a
mouse or a hovering stylus (see [Views and windows](#views-and-windows)).

### Menus and interactions

[Interaction](Sources/UIKit/Implemented/Interaction) draws iOS's menus itself:

- **Menus.** `UIMenu` (inline sections, `.singleSelection` checkmarks, `.destructive`, `.displayAsPalette`,
  small and medium element sizes), `UIAction`, `UICommand`, `UIKeyCommand` and `UIDeferredMenuElement`
  (cached, `uncached`, and `usingFocus` through `provider(for:)`) show in a rounded panel with
  separators, expanding submenus and red destructive items; rows mirror in right-to-left layouts
  ([MenuView.swift](Sources/UIKit/Implemented/Interaction/MenuView.swift)).
- **Context menus.** `UIContextMenuInteraction` opens on a 0.5 s press with a medium impact haptic. It lifts
  the delegate's targeted preview, the `previewProvider`'s view controller, or a live copy of the view
  (a layer portal) over a dimmed window, and calls `willDisplay`, `willEnd` and
  `willPerformPreviewAction`. A tap outside or the back gesture closes it. Tables and collection views
  ask their delegates' `contextMenuConfiguration…` methods
  ([ListContextMenus.swift](Sources/UIKit/Implemented/Interaction/ListContextMenus.swift)).
- **Button menus.** `UIButton.menu` opens on a long press, or on touch down with
  `showsMenuAsPrimaryAction`, where the finger can slide onto an item. `changesSelectionAsPrimaryAction`
  makes a pop-up button that shows its selected item, with the `chevron.up.chevron.down` indicator after
  its title when it has a configuration (`indicator` `.automatic` or `.popup`). `UIBarButtonItem.menu` works the same way. The control
  sends `.menuActionTriggered` as its menu opens, and a TalkBack activation opens a primary-action menu.
- **Edit menu and text selection.** `UIEditMenuInteraction` shows the horizontal edit menu (pages of
  commands with chevrons, submenus in place) with the standard edit actions the responder chain can
  perform as `suggestedActions`. Text fields and text views select a word on a double tap or a press,
  show the selection's grab handles, which drag either end, and show Cut, Copy, Paste, Select and Select All
  (or the delegate's `editMenuForCharactersIn` / `editMenuForTextIn` menu); a tap on the caret toggles the
  menu ([TextSelectionUI.swift](Sources/UIKit/Implemented/Interaction/TextSelectionUI.swift)).
  `cut(_:)`, `copy(_:)`, `paste(_:)`, `select(_:)`, `selectAll(_:)` and `delete(_:)` are overridable
  `UIResponder` methods; a responder offers them by overriding `canPerformAction(_:withSender:)`, and
  `sendAction` reaches them, as it does the formatting actions (`toggleBoldface(_:)`, `alignCenter(_:)`...) ([EditActions.swift](Sources/UIKit/Implemented/Interaction/EditActions.swift)).
- **Haptics.** `UIImpactFeedbackGenerator`, `UISelectionFeedbackGenerator` and
  `UINotificationFeedbackGenerator` call `View.performHapticFeedback` with the closest
  `HapticFeedbackConstants` (lower intensities use `VibrationEffect` compositions), falling back to the
  `Vibrator`'s predefined effects ([Haptics.swift](Sources/AndroidJNIServices/Haptics.swift)). They follow
  the system's touch feedback setting; the app needs the `VIBRATE` permission for the fallback.
- **Keyboard shortcuts.** `keyCommands` (and `UIViewController.addKeyCommand`) are matched up the responder
  chain from the first responder (or, with none, from the key window's frontmost view controller, such as a
  navigation controller's top one) before the press is delivered. Ctrl stands in for Command, since Android
  keyboards have none. A text input keeps its own keys (typing, arrows, Delete, Return, Tab and
  Ctrl+A/C/V/X/Z, and the formatting keys where text can be formatted) unless the command sets `wantsPriorityOverSystemBehavior`; Escape and function-key
  commands still run. A held shortcut repeats unless its `repeatBehavior` is `.nonRepeatable`. Tab and
  Shift+Tab in a text field go to the next field of its focus group in reading order, then to the next group,
  and wrap around
  ([KeyCommands.swift](Sources/UIKit/Implemented/Interaction/KeyCommands.swift)).

`HelloUIKit`'s `InteractionDemoViewController` shows the gestures with a live readout, a context menu,
button and bar button menus, the edit menu and haptics.

### Tables and collection views

[UITableView](Sources/UIKit/Implemented/Lists/UITableView.swift) and
[UICollectionView](Sources/UIKit/Implemented/Lists/UICollectionView.swift) are `UIScrollView`s that
tile in `layoutSubviews`, which runs whenever the content offset changes. Only the rows or items that
intersect the visible rect have views; the rest go back to per-identifier reuse queues. Registered
classes are made through a `required` initializer the base classes add, since Swift can't call
`init(style:reuseIdentifier:)` or `init(frame:)` on an `AnyClass` otherwise. The table keeps every
row's height and offset, so self-sizing rows (`automaticDimension`, measured with
`systemLayoutSizeFitting` or the built-in styles' labels) start at their estimate and are measured when
they first show, shifting the content offset when a row above the visible area changes. Plain tables pin
section headers and footers; inset-grouped rows round their outer corners. Batch updates keep the
measured heights, the selection and the on-screen cells of rows that survive, and re-measure the
on-screen self-sizing rows, so an empty `beginUpdates()` / `endUpdates()` resizes a changed cell. A cell
used as a section header or footer view (`automaticDimension`) is as tall as its content view's constraints
need, plus a point for the separator, as iOS measures a cell's `systemLayoutSizeFitting`. Header
and footer views are only kept for visible sections (views made to measure a height go back to their
queue), and touches on a pinned header never select the row or item under it. The row holding the first
responder isn't recycled while it's off screen (behind the keyboard, or after a rotation), so its text field
keeps editing. A content size category change re-measures self-sizing rows and items. A scroll view's content
offset is pulled back into range, without animating, when its range shrinks while it rests (a smaller content
size, a taller view after the keyboard hides or a rotation). Recycling cells holds back the end of a text
field's editing in them until the list's bookkeeping is done, so a delegate that reloads the list then is safe.
As on iOS, a cell (or supplementary view) dequeued with an index path while the list asks its data source for it
is already in the list with that row's or item's frame (the estimate, for a self-sizing one) and a content view of
that size, so code that sizes an image to a subview after `layoutIfNeeded()` gets the right size.

The collection view asks its layout for the elements in the visible rect. `UICollectionViewFlowLayout`
lays out lines in either direction with spacing, section insets, headers and footers (optionally pinned)
and `UICollectionViewDelegateFlowLayout` sizes. With `estimatedItemSize`, items start at the estimate (`itemSize`
for `automaticSize`) and are measured as they come on screen, keeping the first visible item in place; items
that only move in a batch update keep their measured size. Any `UICollectionViewLayout` subclass that implements
`prepare()`, `collectionViewContentSize` and `layoutAttributesForElements(in:)` works too. As on iOS, the layout's
`invalidateLayout()` runs (passing the context on to `invalidateLayout(with:)`) on `reloadData()`, batch updates,
becoming the collection view's layout, and a bounds change `shouldInvalidateLayout(forBoundsChange:)` asks for, so
a layout that caches its elements until it's invalidated sees new data.
[DiffableDataSource.swift](Sources/UIKit/Implemented/Lists/DiffableDataSource.swift) holds the
snapshot and both diffable data sources, which apply a snapshot as a batch of deletes, inserts and
reloads. `HelloUIKit`'s `TableViewDemoViewController` (grouped and plain) and
`CollectionViewDemoViewController` show them, with titles that count the cells made.

[UICollectionViewCompositionalLayout](Sources/UIKit/Implemented/Lists/CompositionalLayout.swift) builds
sections from [items, groups and supplementaries](Sources/UIKit/Implemented/Lists/CompositionalLayoutItems.swift):
absolute, fractional and estimated sizes (estimated items are measured as they show), custom groups,
boundary supplementaries that can pin, item supplementaries, background decorations and a section provider
that gets the layout environment. A section with `orthogonalScrollingBehavior` scrolls sideways in its own
scroll view, with each paging behavior snapping as on iOS (`.groupPagingCentered` starts with the first group
centered), and reports through `visibleItemsInvalidationHandler`.
[List layouts](Sources/UIKit/Implemented/Lists/ListConfiguration.swift) (`.list(using:)` and
`NSCollectionLayoutSection.list(using:layoutEnvironment:)`) cover the five appearances, separators, header
and footer modes and swipe-action providers, with
[UICollectionViewListCell](Sources/UIKit/Implemented/Lists/UICollectionViewListCell.swift) drawing
[accessories](Sources/UIKit/Implemented/Lists/UICellAccessory.swift), indentation, separators and the
[background configuration](Sources/UIKit/Implemented/Lists/UIBackgroundConfiguration.swift) for its state.
[Section snapshots](Sources/UIKit/Implemented/Lists/DiffableSectionSnapshot.swift) give outlines that expand
from the disclosure accessory (or a header row), with `sectionSnapshotHandlers` and `reorderingHandlers`.
Snapshot changes animate: surviving cells glide to their new places, inserted ones fade in and removed ones
fade out; `applySnapshotUsingReloadData` and `animatingDifferences: false` don't animate.

[Editing](Sources/UIKit/Implemented/Lists/UITableView+Editing.swift): a table in editing mode shows delete
or insert controls and reorder handles (from `editingStyleForRowAt`, `canMoveRowAt` and whether the data
source implements `commit` and `moveRowAt`, which UIKit learns by calling them once with no effect: `commit`
with `.none` and `moveRowAt` onto the same row). Rows and list items swipe to show
[contextual actions](Sources/UIKit/Implemented/Lists/SwipeActions.swift), with a full swipe performing the
first one; a table whose data source commits gets a Delete action. Collection views move items with
`beginInteractiveMovementForItem(at:)` and friends, the reorder accessory, or (in a
`UICollectionViewController`) a long press. `UITableViewController` and `UICollectionViewController`
([ListViewControllers.swift](Sources/UIKit/Implemented/ViewControllers/ListViewControllers.swift)) own their
view, clear the selection on appear, forward `refreshControl` and `setEditing`, and keep the focused field
above the keyboard; like on iOS, subclasses `override` the data source and delegate methods. `editButtonItem`
toggles `setEditing(_:animated:)`. [UIRefreshControl](Sources/UIKit/Implemented/Controls/UIRefreshControl.swift)
draws its own spinner and sends `valueChanged` when pulled past its threshold; under a large title, the pull
shows the spinner below the bar rather than stretching the title. Tables show a section index from
`sectionIndexTitles(for:)`, and tables and collection views prefetch the screen ahead in the direction they
scroll (`prefetchDataSource`). `scrollToItem(at:at:animated:)` also scrolls an orthogonal section sideways to
its item, and lands on the item when self-sizing items on the way are still at their estimates.
[Content-unavailable](Sources/UIKit/Implemented/Lists/ContentUnavailable.swift) configurations (empty, loading,
search) show in a `UIContentUnavailableView` or over a view controller through
`contentUnavailableConfiguration` and `updateContentUnavailableConfiguration(using:)`.
`HelloUIKit`'s [ListsDemoViewController](Examples/HelloUIKit/Sources/HelloUIKit/ListsDemoViewController.swift)
shows a sidebar outline, an inset-grouped list with accessories and swipe actions, an App Store-style layout,
an editing table with pull to refresh and an empty state.

Layouts hear about batch updates (`prepare(forCollectionViewUpdates:)` with `UICollectionViewUpdateItem`s,
then initial and final attributes for appearing and disappearing items), and `setCollectionViewLayout(_:animated:)`
animates. [UICollectionViewTransitionLayout](Sources/UIKit/Implemented/Lists/UICollectionViewTransitionLayout.swift)
blends two layouts by `transitionProgress` for `startInteractiveTransition(to:completion:)`. The
`NSDiffableDataSourceSnapshotReference` and `UI…DiffableDataSourceReference` classes
([DiffableDataSourceReference.swift](Sources/UIKit/Implemented/Lists/DiffableDataSourceReference.swift)) wrap
the Swift ones.

### Drag and drop

[DragDrop](Sources/UIKit/Implemented/DragDrop) runs drag and drop inside the app. `UIDragInteraction` lifts
its items after a long press (sooner for a mouse), the previews follow the finger with a count and a "+"
badge for copies, and tapping another draggable view adds its items. `UIDropInteraction` finds the innermost
view that can handle the session and asks it for a `UIDropProposal`, and the drop animates to the delegate's
targeted preview. `NSItemProvider` loads objects and data representations. `UISpringLoadedInteraction`
activates after the drag rests on a view, and buttons, tables and collection views with `isSpringLoaded` get one of their own. Tables and
collection views take `dragDelegate` and `dropDelegate`, with reordering, drop gaps, placeholders and
`dragInteractionEnabled`. Text views and fields drag their selection and take dropped text
([TextDragDrop.swift](Sources/UIKit/Implemented/DragDrop/TextDragDrop.swift)): within one view the text moves,
between views it's copied, as on iOS. `UIBandSelectionInteraction` follows a mouse drag.
[DragDropDemoViewController](Examples/HelloUIKit/Sources/HelloUIKit/DragDropDemoViewController.swift) shows them
with a page control's timer progress, a slider with ticks and search suggestions.

### Navigation

[UINavigationController](Sources/UIKit/Implemented/ViewControllers/UINavigationController.swift) and the bars in
[Implemented/Bars](Sources/UIKit/Implemented/Bars) follow iOS 15–18: bars are transparent at the scroll edge
and translucent (a tinted color, no blur) once content scrolls under them, with `standardAppearance`,
`scrollEdgeAppearance` and the compact ones taken from the top item or the bar, and the legacy properties
(`barTintColor`, `isTranslucent`, `setBackgroundImage`, `shadowImage`, title attributes) written into the
standard appearance. Assigned appearances are copied; as on iOS, changing the bar's or item's own copy in
place (`bar.standardAppearance.backgroundColor = ...`) restyles the bar at its next layout. Large titles (`prefersLargeTitles`,
`largeTitleDisplayMode`) collapse and stretch with the
tracked scroll view (`contentScrollView(for:)`, else the view or a full-width scroll view at its top), snapping
open or closed when a drag would leave them half collapsed, and a navigation item's search bar collapses before
the title. Content runs under translucent bars, and the bars'
heights go into its safe area along with `additionalSafeAreaInsets`. System bar button items are drawn as
vector glyphs. The back button shows the previous item's `backButtonTitle`, title, "Back" or only the chevron,
whichever fits (`backButtonTitle` and `backButtonDisplayMode` are read from the item it returns to, as on
iOS); an edge swipe within 44 points of the leading edge pops interactively (through the delegate's
animation controller when it gives one, as the back button does; a drag that heads up or down first is left
to the content, so it scrolls), and Android's back acts on the
frontmost controller: it closes an open menu or date picker popover, then cancels an active search (as its
Cancel button does: the search bar's delegate hears it and the text clears) and pops the visible stack,
inside the topmost presented controller first, then dismisses that controller (unless `isModalInPresentation`
or its delegate refuses), and with nothing left moves the app's task to the back, as Android 12 does for a
launcher's root activity, so the app keeps its state. The delegate's `willShow` and `didShow` are also called for
the top controller each time the stack itself appears, as on iOS. A bar whose `semanticContentAttribute` forces
right to left mirrors its items, back button and titles.
`hidesBottomBarWhenPushed` slides a tab bar controller's bar away (through `_BottomBarHosting`), and the
delegate's animation and interaction controllers run custom pushes and pops (see
[Presenting view controllers](#presenting-view-controllers)). [UISearchController](Sources/UIKit/Implemented/ViewControllers/UISearchController.swift)
activates when its field is tapped: the bar's title row slides away, Cancel shows, and the content dims or
shows the results controller (TalkBack skips the content they cover). It ends the search from the bar's Cancel button, which it finds among the bar's
subviews by its title. Its bar is the full [UISearchBar](Sources/UIKit/Implemented/Pickers/UISearchBar.swift).

### Container view controllers

[UITabBarController](Sources/UIKit/Implemented/ViewControllers/UITabBarController.swift),
[UIPageViewController](Sources/UIKit/Implemented/ViewControllers/UIPageViewController.swift) and
[UISplitViewController](Sources/UIKit/Implemented/ViewControllers/UISplitViewController.swift) are built on
[containment](Sources/UIKit/Implemented/ViewControllers/UIViewController+Containment.swift): appearance
calls go to children in iOS's order (or by hand with `shouldAutomaticallyForwardAppearanceMethods`), a
container's bars and `additionalSafeAreaInsets` shrink its children's safe area, `setOverrideTraitCollection`
reaches a child's views, and `show` / `showDetailViewController` find their target with
`targetViewController(forAction:sender:)`. The [tab bar](Sources/UIKit/Implemented/Views/UITabBar.swift)
draws iOS's items, badges and system items, follows `UITabBarAppearance` (transparent at a scroll view's
bottom edge), moves extra tabs into a More list, and slides away for `hidesBottomBarWhenPushed`. Appearances
are copied when set, as on iOS, so change the bar's copy (`tabBar.standardAppearance.backgroundColor`) rather
than the object you assigned. `UITab` and `UITabGroup` build the same bar. Page view controllers page a scroll
view holding the current page and its neighbours, with the delegate's transition calls and page dots (tap
them to turn a page). One from a storyboard keeps the scene's transition style, navigation orientation and spine
location (IBCodegen passes them to `init(coder:)`), so a scrolling one has no page-curl edge-tap recognizer to
take taps from its pages. Split view controllers tile their columns when the window is wide and collapse onto
the primary column's navigation stack when it's compact, asking the delegate as iOS does: as there, one that
starts out collapsed shows its secondary column unless the delegate's
`splitViewController(_:topColumnForCollapsingToProposedTopColumn:)` returns `.primary`. In a right-to-left
layout the tab bar's items, the pages and the split view's columns run from the right.
`ContainersDemoViewController` in HelloUIKit shows them.

### Presenting view controllers

`present(_:animated:completion:)` and `dismiss(animated:completion:)` run through presentation controllers
([Implemented/ViewControllers/Presentation](Sources/UIKit/Implemented/ViewControllers/Presentation)), as on
iOS. `.automatic` is a page sheet: a card below the status bar with rounded top corners over the dimmed presenter
(sheets presented over sheets stack, the one behind receding), dismissed by a swipe down. In the iOS theme, as on
iOS 26, the screen behind a full-height sheet keeps its size and a sheet below full height floats inside the screen's
edges, its content laid out as at the edges (full width, the bottom safe area kept, the layout's bottom the screen's) and
drawn scaled down; in
`UITheme.iOSCompatible`, as before iOS 26, the presenter shrinks back over black, and over that black the status bar's
clock and icons turn light (`StatusBarService` in
[StatusBar.swift](Sources/UIKitPlatform/StatusBar.swift), through
[AndroidJNIServices/StatusBar.swift](Sources/AndroidJNIServices/StatusBar.swift)). In regular widths
(600 pt and up) page and form sheets are centred cards. `UISheetPresentationController` has medium, large and
custom detents, `selectedDetentIdentifier`, `largestUndimmedDetentIdentifier` (touches reach the presenter
below it), the grabber, corner radius, edge attachment in compact heights and `animateChanges`. A drag on the
sheet moves it between detents and rubber-bands past the largest; a scroll view inside hands the drag over at
its top. `.fullScreen`, `.overFullScreen`, `.currentContext` and `.overCurrentContext` (with
`definesPresentationContext` and `providesPresentationContextTransitionStyle`) cover the screen or the
context's frame; full-screen styles take the presenter's view out of the window until the dismissal.
Dismissing a controller that presents others dismisses them all, and only the topmost one animates out.
`.popover` points an arrow at `sourceView`/`sourceRect`, `barButtonItem` or `sourceItem` and adapts to a sheet
in compact widths unless the delegate's `adaptivePresentationStyle(for:traitCollection:)` says `.none`. `.custom`
uses the transitioning delegate's `UIPresentationController` subclass. The transition styles are cover
vertical, cross dissolve and flip horizontal; partial curl covers vertically.

`isModalInPresentation` and `UIAdaptivePresentationControllerDelegate` (should, will, did dismiss and did
attempt) decide whether a swipe, a tap outside a popover or Android's back gesture dismisses: back dismisses
the topmost presented controller (one over a child's presentation context too), after popping a navigation
stack inside it. Custom transitions use
`UIViewControllerTransitioningDelegate` animators and interaction controllers;
[TransitionContext.swift](Sources/UIKit/Implemented/ViewControllers/Presentation/TransitionContext.swift) is
both the transition context and the `transitionCoordinator` (alongside animations, interaction
notifications), and `UIPercentDrivenInteractiveTransition` scrubs the animator's `UIView` animations. A
navigation controller delegate's animation and interaction controllers drive pushes and pops
([NavigationTransitions.swift](Sources/UIKit/Implemented/ViewControllers/Presentation/NavigationTransitions.swift)).
A rotation calls `viewWillTransition(to:with:)` (and `willTransition(to:with:)` when the size classes change) on
the window's controllers and the presentation controllers.

[UIAlertController](Sources/UIKit/Implemented/ViewControllers/Alerts/UIAlertController.swift) draws iOS's
alert (two short actions side by side, cancel on the left; more stacked; text fields, above the keyboard,
Return triggering `preferredAction`) and action sheet (from the bottom, cancel in its own group, a tap
outside cancelling; a popover without the cancel row in regular widths). Handlers run after the dismissal;
back and TalkBack's escape run the cancel action. `UIActivityViewController` opens Android's share sheet
(`Intent.createChooser` over `ACTION_SEND`, through `SharingService` in
[Sharing.swift](Sources/UIKitPlatform/Sharing.swift) and
[AndroidJNIServices/Sharing.swift](Sources/AndroidJNIServices/Sharing.swift)) and calls its completion handlers
when the app comes back. The deprecated `UIAlertView` and `UIActionSheet`
([UIAlertView.swift](Sources/UIKit/Implemented/ViewControllers/Alerts/UIAlertView.swift)) show through
`UIAlertController`, their buttons numbered as on iOS and their delegates told once the alert has gone.
`HelloUIKit`'s `PresentationDemoViewController` shows each of these.

### App controllers

View controller preferences reach Android's system bars every frame
([SystemBarPreferences.swift](Sources/UIKit/Implemented/ViewControllers/SystemBarPreferences.swift), through
`SystemBarsService` in [SystemBars.swift](Sources/UIKitPlatform/SystemBars.swift) and
[AndroidJNIServices/SystemBars.swift](Sources/AndroidJNIServices/SystemBars.swift)), read from the controller
that owns the status bar (the root, or a full-screen or status-bar-capturing presentation, then down the
`childFor…` chain; a navigation controller defers to its top controller): `prefersStatusBarHidden` hides the
status bar, `prefersHomeIndicatorAutoHidden` hides the navigation bar in immersive mode (a swipe from the
edge shows it for a moment), and `preferredScreenEdgesDeferringSystemGestures` keeps the back gesture off the
left and right edges. All three are applied again in a recreated activity. Storyboards are registered in code
([UIStoryboard.swift](Sources/UIKit/Implemented/ViewControllers/UIStoryboard.swift), Android-only
`UIStoryboard.register(name:bundle:initialViewControllerIdentifier:_:)`): scenes are view controller factories
by identifier, and segues (show, show detail, present, popover, custom, unwind) run as on iOS through
`performSegue(withIdentifier:sender:)`, `prepare(for:sender:)` and the unwind search, which finds controllers
that adopt `SelectorPerforming`. `registerSegue(withIdentifier:kind:destination:)` adds a segue to one controller.
[Interface Builder files](#interface-builder-files) compiles `.storyboard` and `.xib` files to this API.
`UIColorPickerViewController` is a sheet with a grid, a spectrum, RGB sliders and opacity, and a color well
presents it. `UIPopoverController` presents through the popover presentation controller, and
`UIPopoverBackgroundView` subclasses draw a popover's background and arrow. Bar button items draw badges, and
`UIBarItem.appearance()` proxies give tint and title attributes (see [Views and windows](#views-and-windows) for views' proxies). `UIArrangementViewController` lays out its
primary and secondary controllers side by side (`.split`, hiding the lower-priority one when both don't fit)
or overlaid at an edge (`.overlay`). The main menu ([MenuSystem.swift](Sources/UIKit/Implemented/Interaction/MenuSystem.swift))
is built as on iPadOS through `buildMenu(with:)` and `UIMainMenuSystem.setBuildConfiguration(_:buildHandler:)`;
its key commands work from a hardware keyboard, and holding Ctrl or Meta lists the shortcuts available, as
holding Command does on iPadOS. Each is validated first, so one that `canPerformAction`, `validate(_:)` or its
`.disabled` attribute turns off doesn't run; the attributes and state `validate(_:)` sets last for that use only. `UISearchDisplayController` dims the content and shows its results table while
searching. HelloUIKit's `AppControllersDemoViewController` shows these.

### Interface Builder files

Android has no Objective-C runtime to decode `.xib` and `.storyboard` files with, so
[IBCodegen](Tools/IBCodegen) compiles them to Swift ahead of time. It's a separate package, like the stub generator,
that runs on the Mac or in the container. For each document, it writes a Swift file that builds the objects in
code. The file sets their attributes, adds their constraints, gestures, cell prototypes and bar items, connects
outlets and actions, and registers the document. A registry file, `InterfaceBuilderFiles.registerAll()` (rename
it with `--namespace`), registers them all. The app calls it once at launch, before anything loads a nib:

```sh
swift run --package-path Tools/IBCodegen ibcodegen generate --output Sources/MyApp/InterfaceBuilder \
    --module MyApp --swift-sources Sources/MyApp Sources/MyApp/Resources
```

Add the output to the app's own target, since it sets the app's outlets and calls its actions. It's wrapped in
`#if !_runtime(_ObjC)`, so an iOS build of the same target ignores it and keeps the real files.
`--swift-sources` points to the app's Swift, where the generator finds each `@IBAction` and `@IBSegueAction` to
know what to call. Selectors it doesn't find there are guessed from their name and reported. By default documents
are registered for any bundle, so every `bundle:` argument finds them. `--bundle <expression>` (`Bundle.module`, for
example) registers them for that bundle only; `bundle: nil` means the main bundle, as on iOS. `--import` adds
imports, and `ibcodegen coverage` reports how much of each document the generator understands.

An app split into modules gives the generator more to check against. `--swift-sources <Module>=<path>` reads another
module's Swift (pass every module's, not only the ones this one imports), and `--framework-sources UIKit=<path>`
reads a framework's, such as AndroidKit's `Sources/UIKit` and `Sources/QuartzCore`. With them, the generator does
at compile time what iOS's nib loader does at run time:

- A custom class that isn't in the module the document names is made as the element's UIKit class, as iOS does
  once it logs "Unknown class". So is a generic class, which iOS can't make from its name either (a storyboard
  `creator` can, but what the document connects to it is left out here). A class's `@objc(Name)` is understood.
- A class the generated code can't name, as it's in a module this one can't import or isn't public, is made by name
  at run time with `IBRuntime.make(className:_:_:)`, typed as its closest superclass that it can name.
- A view connected to an outlet declared as a subclass of the view's class in the document (a plain label in a
  `FancyLabel?` outlet) is made of the outlet's class, with a warning ("outlet detail of Owner: UILabel promoted to
  FancyLabel"). iOS's key-value coding puts the document's object in the outlet anyway and the app goes on; Swift
  can't hold it, so the view gets the subclass's initializer and members as well, which iOS's doesn't.
- A table or collection view cell's content view with a custom class is made of that class, with its runtime
  attributes, and the cell uses it in place of its own (`IBRuntime.contentView(_:of:)`), as iOS decodes it.
- A cell's constraint between the cell and a view in its content view (a legacy document, where the content view is
  a plain `<view>`) is written between the content view and that view, and the content view holds it. The content
  view always has the cell's bounds in a collection view, so the layout is the same, and sizing the content view
  (`contentView.systemLayoutSizeFitting(_:)`) finds the constraints, as on iOS. In a table cell with an accessory,
  the trailing edge is the content view's, not the cell's.
- A runtime attribute that key-value coding can't set on iOS is left out with a warning, as iOS logs "Failed to
  set" and goes on: a key no class in the chain declares, or a Swift property that isn't `@objc`,
  `@IBInspectable`, `@IBOutlet`, `dynamic` or an `override`. The exception is `cornerRadius` on a view whose class
  declares no such property: iOS views take it for their layer's corner radius, so it sets `layer.cornerRadius`.
- A property, outlet, action or runtime attribute whose member is marked `@available(Android, unavailable)` (itself,
  or through its type or extension) is left out with a warning, as code built for Android can't use it.
- A button with a configuration (a style other than Default) shows the configuration's title, as iOS does: the
  states' titles Interface Builder also saves for it (often its placeholder "Button") aren't set.
- A page view controller scene keeps its transition style, navigation orientation and spine location, which
  `UIPageViewController(coder:)` reads from the scene.
- A stack view that the document gives layout margins arranges its subviews inside them
  (`isLayoutMarginsRelativeArrangement`), and one without margins at its edges, whatever its
  `layoutMarginsRelativeArrangement` attribute says, as iOS decodes it.
- A text field or text view doesn't capitalize unless its text input traits say how
  (`autocapitalizationType` is `.none`), as iOS decodes it; one made in code starts at `.sentences`. A search bar
  keeps `.sentences`.
- A map view gets its map type, `showsUserLocation`, what it shows (buildings, compass, points of interest,
  scale, traffic) and which gestures it allows.
- Outlets, actions and runtime attributes of another module's class that aren't public go through key-value coding,
  which is what iOS uses for all of them. `--key-value-documents <path>` gives a module's generation the other
  modules' documents. It then writes `<namespace>KeyValues.swift`, which sets and calls by name what those documents
  connect to this module's classes, and `registerAll()` registers it with `IBRuntime.registerKeyValueCoding`. The
  other modules' generated code calls `IBRuntime.setValue(_:forKey:of:)` and `IBRuntime.perform(_:on:sender:event:)`
  where it can't name the member. A key that no module registered logs.

The generator only decides where it read the class's whole superclass chain; otherwise it writes what the document
says, as before. Each decision is reported as a warning.

Registered documents work through the usual API:

- `UINib(nibName:bundle:)` with `instantiate(withOwner:options:)`, and `Bundle.loadNibNamed(_:owner:options:)`.
  File's Owner is the owner passed in, and outlets and actions to it connect to it. Every object built gets
  `awakeFromNib()` once the document's connections are made. A nib looks up its registration each time it
  instantiates, so a `UINib` made before `registerAll()` (in a `static let`, say) still loads.
- A storyboard scene's top-level objects besides its controller (a custom object made to be a data source, a
  gesture recognizer) live as long as the controller, so a weak outlet to one keeps it, as on iOS. A nib's
  top-level objects are held until the main run loop's turn ends, as iOS autoreleases them: one that only a weak
  outlet holds is still there in `viewDidLoad()`, and gone after the turn unless something keeps it.
- A custom view's `awakeAfter(using:)` is called once its properties, subviews and own constraints are set, before
  its superview gets it. What it returns takes its place: it's the subview, the item of its superview's constraints,
  the outlet and what gets `awakeFromNib()`. iOS declares this method on `NSObject`; here it's on `UIResponder`.
- An embed segue with an identifier asks the source's `shouldPerformSegue(withIdentifier:sender:)` as its view
  loads, as on iOS. When that refuses, `performSegue(withIdentifier:sender:)` embeds it later. The embedded view
  fills the container with autoresizing, or, if `prepare(for:sender:)` turned its
  `translatesAutoresizingMaskIntoConstraints` off, with constraints to the container's edges, as on iOS.
- An optional outlet connected to an object of an unrelated class (a `UIView` in a `MyLabel?` outlet) is left nil,
  with a warning that names the document, the outlet and its owner's class. iOS's key-value coding sets it anyway
  and the app goes on; Swift can't hold it. A non-optional outlet or argument of the wrong class still stops the app.
- A view controller's `loadView()` uses the view from its storyboard scene, or else a nib named by `nibName`, or else
  one named after its class, without "Controller" first and then with it, as on iOS.
  `UITableViewController` and `UICollectionViewController` check the same way before making their default view.
- `UIStoryboard(name:bundle:)` with `instantiateInitialViewController()`, `instantiateViewController(withIdentifier:)`
  and the `creator` versions. Navigation, tab bar and split view relationships set the container's children.
  Container views run their embed segues, with `prepare(for:sender:)`, while the container's view loads. Storyboard
  references load the other storyboard's scene.
- Segues from controls, bar button items, gesture recognizers and `performSegue(withIdentifier:sender:)` run through
  the segues of [App controllers](#app-controllers) (show, show detail, present with its presentation and
  transition styles, popover, unwind), with `shouldPerformSegue(withIdentifier:sender:)` and `prepare(for:sender:)`.
- Table and collection view prototypes are registered under their reuse identifiers. `register(_:forCellReuseIdentifier:)`,
  `register(_:forHeaderFooterViewReuseIdentifier:)`, `register(_:forCellWithReuseIdentifier:)`,
  `register(_:forSupplementaryViewOfKind:withReuseIdentifier:)` and the `cellNib:` and `supplementaryNib:`
  registrations take a nib whose one top-level object is the cell or view.
- Text from a document in `Base.lproj` is looked up in the strings table of the same name, with Interface Builder's
  `<object ID>.<property>` keys. Named colors come from the asset catalog, or else the value saved in the document.
  Images come from `UIImage(named:in:compatibleWith:)`, and SF Symbols from `UIImage(systemName:)`.

Swift without Objective-C rejects `@IBOutlet` on a class type, and `@IBAction` on a method that doesn't take exactly
one argument. The generated code also needs to reach private outlets. `ibcodegen strip-outlets <paths>` rewrites
the app's Swift in place so that it compiles on Android. It removes `@IBOutlet` and `@IBOutletCollection`, leaving
the `weak var` or `var` as it was. It also removes `private` and `fileprivate` from outlets, `@IBInspectable`
properties (`private(set)` too, as the generated code sets them where iOS uses key-value coding), actions and segue
actions, making them internal, and removes `@IBAction` from methods with no argument or more than one. Those
declared in a `private extension` or `fileprivate extension` move to an extension of the same type without the
modifier, written just after it (or the extension loses its `private` when they're all it has), as `internal` on
them would conflict with the extension's access: Swift warns, and a build that treats warnings as errors fails. One
inside an `#if` of the extension, or on a line with other code, gets `internal` instead. It leaves comments and strings alone. The rewritten files still compile for iOS, but iOS's nib loader can't connect to them,
so rewrite a copy that only the Android build uses. `--check` reports what it would change without writing, and
exits with 1 if anything would change. [objc-migrate](#migrating-objective-c-code) makes the same changes, and in
code shared with iOS keeps `@IBOutlet` and the `@IBAction`s it would remove inside `#if _runtime(_ObjC)`, so
iOS's nib loader still connects them.

**Limits:**

- **Generated ahead of time.** A changed document needs `ibcodegen generate` again. A nib that isn't registered logs
  and returns nothing (`instantiate` returns `[]`, `loadNibNamed` returns nil) where iOS raises an exception. An
  unknown storyboard stops with a message, as on iOS.
- **Outlets need the rewrite above,** and the classes that hold them must be visible to the generated code: a
  `private` or `fileprivate` class can't be a custom class in a document. Another module's internal classes and
  members are reached through key-value coding (see above), except members of a generic class, which can't be
  named without its arguments. Actions in a private extension move out of it (see above); one that can't move
  compiles with a warning.
- **Names.** Documents are registered by name, and by bundle only when generated with `--bundle`. Two documents of a
  kind with the same name in different folders get Swift types of their own (`Name_xib`, `Name_xib_2`), but at run
  time the one registered last replaces the other, as the generator and the registration warn. iOS tells them apart
  by the bundle they're in. On Android, give each module's documents a `--bundle` expression that names a different
  bundle at run time (check its `bundlePath`: modules linked into one Android library can share a bundle), or
  rename one.
- **Actions** are called directly through a target that the control, bar item or gesture recognizer keeps, not
  through the owner, which is held weakly. An action that takes an event (`tapped(_:forEvent:)`) gets the touch event
  being delivered; when the app sends the control's actions itself, it gets an empty `UIEvent`. `allTargets` shows that target, and
  `removeTarget(owner, ...)` doesn't remove a connection that a document made. An action with no target goes up the
  responder chain to a `SelectorPerforming` responder, as with code.
- **User-defined runtime attributes** become assignments to the property of the same name. A key path that isn't a
  Swift property, or KVC-only keys such as `layer.borderUIColor`, doesn't compile, unless the Swift sources read
  show that iOS can't set it either (see above), when it's left out; `layer.` colors are given as `CGColor`.
- **Size classes.** Only the values for any width and height are used. Variations, and constraints or views
  installed only for some size classes, are left out. The documents are laid out for a phone held upright.
- **Not built:** static table view cells, SwiftUI hosting controllers without a custom class, page view controller
  options from the document, and storyboard references to another bundle. The generator reports each one and leaves
  it out. Map and web views are made with their classes and only their view attributes are set, and they import
  MapKit and WebKit, which AndroidKit doesn't have.
- **`awakeAfter(using:)`** is asked of views with a custom class only, not of controllers, gesture recognizers or
  other objects. Outlets the view itself has to its subviews are set on its replacement, and a nil result keeps the
  view.
- **Segues.** A custom segue class runs its `perform()`, but `prepare(for:sender:)` gets a `UIStoryboardSegue`
  rather than an instance of that class. Segues from table and collection view cells aren't triggered by selecting
  the cell: call `performSegue(withIdentifier:sender:)` in `didSelectRowAt`. An unwind dismisses the way the
  app controllers' unwind does.
- **Colors** are read as sRGB, whatever color space the document saved them in.
- **Design-time content** (placeholder constraints, `IBDesignable` previews, simulated metrics and the canvas) is
  ignored, as on iOS.

### Documents, printing and notifications

[DocumentServices.swift](Sources/UIKitPlatform/DocumentServices.swift) is the interface; on Android
[Documents.swift](Sources/AndroidJNIServices/Documents.swift) drives the Java helpers in `Android/java`, which
start system activities for their results from a headless fragment. Without them (or in tests) each API
fails the way iOS does when the feature is missing: pickers cancel, printing reports `.notAvailable`.
`HelloUIKit`'s `DocumentsDemoViewController` shows each of these.

- **Documents.** `UIDocumentPickerViewController` opens the Storage Access Framework (`ACTION_OPEN_DOCUMENT`,
  or `ACTION_OPEN_DOCUMENT_TREE` for `.folder`), copying each pick into the app's temporary folder, and exports
  or moves with `ACTION_CREATE_DOCUMENT`. `UIDocumentBrowserViewController` lists the app's Documents folder
  (filtered by `allowedContentTypes`), creates through the delegate's import handler, renames, shares and
  deletes from a context menu, and imports from "Browse". `UIDocumentViewController` opens its document and
  fills the navigation item (its undo and redo items follow the document's undo manager), or shows a browser to pick one. `UIDocumentInteractionController` opens files in
  other apps (`ACTION_VIEW` through `UIKitFileProvider`) or the share sheet. `UIDocumentMenuViewController` is
  an action sheet. `UIDocument` posts its `stateChanged` messages.
- **Photos.** `UIImagePickerController` uses the photo picker (`ACTION_PICK_IMAGES`) and the camera app
  (`ACTION_IMAGE_CAPTURE` / `ACTION_VIDEO_CAPTURE`); as on iOS, a delegate that implements the finish or
  cancel method dismisses the picker, which otherwise dismisses itself. `UIImageWriteToSavedPhotosAlbum` and
  `UISaveVideoAtPathToSavedPhotosAlbum` add to `MediaStore` under `Pictures/<app>` and `Movies/<app>`, with no
  permission; the completion target gets `perform(selector, with: error)`. `UIImageReader` decodes off the
  main thread and makes thumbnails.
- **PDF and printing.** `UIGraphicsPDFRenderer` and the `UIGraphicsBeginPDFContext...` functions record what a
  `CGContext` draws into a PDF 1.4 file ([PDFWriter.swift](Sources/UIKit/Implemented/Printing/PDFWriter.swift)):
  vector paths, text as glyph outlines, images with alpha, gradients, links and destinations, Flate
  compressed. `UIPrintInteractionController` lays out its page renderer, formatter (simple text, HTML markup
  or a view; a text view prints all its text, with its alignment) or printing items as a PDF and hands it to `PrintManager`'s dialog; the delegate and completion
  follow iOS's order.
- **Sharing and pasting.** `UIActivityViewController` shows application activities with Copy, Save to Photos
  and Print in an action sheet, and "More..." opens Android's share sheet, which takes images and files
  through `UIKitFileProvider`. `UIActivityItemProvider` and `UIActivityItemsConfiguration` supply items.
  `UIPasteControl` pastes into its target (`paste(_:)`, or an overridden `paste(itemProviders:)`), enabled when the pasteboard holds something the target's
  `pasteConfiguration` accepts. `UIPasteboard` reads and writes `NSItemProvider`s.
- **Local notifications.** `UILocalNotification` and `UIApplication.scheduleLocalNotification` use
  `AlarmManager` and `NotificationManager` (asking for `POST_NOTIFICATIONS` on Android 13 and later); the app
  delegate's `application(_:didReceive:)` gets a notification that fires while the app is active or that the
  user taps while the app is running; one tapped to launch the app comes in the launch options'
  `.localNotification`, as on iOS. Scheduled notifications are kept in `UserDefaults`, and `repeatInterval` reschedules.
  `UNUserNotificationCenter` is the UserNotifications module's (see [UserNotifications](#usernotifications)).
- **Web views.** `UIWebView` places an Android `WebView` in a panel window over its frame, kept in step as it
  moves, and hidden while it's off screen or under a presented view controller. The delegate gets
  `shouldStartLoadWith`, start, finish and failure (as `NSURLError` codes). A touched web view has the key focus,
  and passes Back, the key and the gesture, on to the app rather than going back in the page's history.

The app's manifest needs the helpers' components and permissions, as the example's
[manifest](Examples/HelloUIKit/Android/AndroidManifest.xml) has them: the `UIKitFileProvider` provider with
the authority `<package>.uikit.files` and `grantUriPermissions`, the `UIKitNotificationReceiver` receiver,
`POST_NOTIFICATIONS`, and `INTERNET` for web views (and see [UserNotifications](#usernotifications) for location
triggers and the app's notification settings).

### Java services through JNI

Some things Android offers only in Java. [AndroidJNIServices](Sources/AndroidJNIServices) calls those APIs
through JNI, on the activity object and `JavaVM` from `ANativeActivity`, so they need no Java code of
their own (the bridges and helpers in [Android/java](Android/java) are the exceptions). NDKPlatform installs it by default through `NDKPlatform.servicesFactory`, and UIKit
reaches it through the `PlatformServices` protocols in
[Services.swift](Sources/UIKitPlatform/Services.swift). It makes the services on first use, which is as
UIKit launches. To run on the NDK alone, set `NDKPlatform.servicesFactory = nil` before then, e.g. in the
app delegate's initializer. Each service then falls back as described below. All calls run on the main
thread (spell checks, and reading the keyboard's and the spell checker's languages, also run on background
threads), cache classes and method IDs as global references, free local references in local frames, and
log and clear every Java exception. Services that hold an activity keep one instance for it in a
[`PerActivityCache`](Sources/UIKitPlatform/PerActivityCache.swift), which the activity's destruction empties, as a
new activity can get the freed one's address; the spell checker's session and thread close with it.

- **Insets.** `decorView.getRootWindowInsets()` gives the system bars and display cutout, which become
  `safeAreaInsets`, and the input method's inset, which becomes the keyboard's frame. They're read again on
  configuration changes, window resizes, content-rect changes and window focus. There's no native callback
  for the keyboard's animation or for the user hiding it, so NDKPlatform re-reads them every 0.1 s for
  1.5 s after a show or hide or after the window regains focus (to see a keyboard that comes back, as
  described under the soft keyboard below), then every 0.5 s while the keyboard is up. Without the service the safe area
  comes from the activity's content rect, which has no cutout, includes the keyboard, and is empty at
  targetSdk 35.
- **Soft keyboard and text input.** A first responder that adopts `UIKeyInput` shows the keyboard, and
  resigning hides it. Asking it again (`becomeFirstResponder()`, `reloadInputViews()`) shows it again after
  the user hid it. A text input asked to become first responder before its view is in a window (in a pushed
  screen's `viewDidLoad()` or `viewWillAppear(_:)`) still is when it gets there, and the keyboard shows, as on
  iOS; unlike iOS, `becomeFirstResponder()` returns true at once rather than false. The back gesture hides a
  showing keyboard instead of going back. Android 13 and later
  ignore `ANativeActivity_showSoftInput` because NativeActivity's view never takes focus, so the service
  focuses a view and calls `InputMethodManager.showSoftInput`: the text input bridge's view (see
  [Text input](#text-input)), or, without the bridge, NativeActivity's view made focusable. Keys from a
  hardware keyboard reach native code through NativeActivity's input queue. Each key event's text comes from
  `KeyEvent.getUnicodeChar` with the sending device's key map, and dead keys combine. Without the service,
  a US layout is assumed (`KeyCodes.basicCharacters`). Keys go to UIKit as `UIPress`es, delivered through
  `pressesBegan` / `pressesEnded` up the responder chain from the first responder. A press that no
  responder handles types into a `UIKeyInput` first responder: text through `insertText`, Delete through
  `deleteBackward()`, Enter as `"\n"`. Soft keyboard keys only type, and unhandled keys (volume) go back to
  the system. [`UITextField`](Sources/UIKit/Implemented/Controls/UITextField.swift) and
  [`UITextView`](Sources/UIKit/Implemented/Views/UITextView.swift) edit through a shared editor in
  [TextEditing.swift](Sources/UIKit/Implemented/Text/TextEditing.swift), with a caret, selection (tap, drag,
  double and triple tap, long press in a text view), Shift+arrows, Home and End, forward delete, and
  Ctrl (or Meta) A, C, X, V, Z and Shift+Z on a hardware keyboard, plus B, I, U, + and - (bold, italic, underline,
  bigger, smaller) with `allowsEditingTextAttributes` on. A tap puts the caret at the nearer end of a
  word, as on iOS. Typing, deleting, pasting and corrections register with the responder chain's `undoManager`
  (a run of typing undoes in one step; secure fields never register), and setting the text forgets them.
  So does formatting the selection, whether from a key, `toggleBoldface(_:)` and the other standard actions, the
  formatting panel or `updateTextAttributes(conversionHandler:)`: each change is one step that puts the exact
  attributes and the selection back, and names itself ("Bold", "Text Color", "Align Left"). With no selection a
  character style only changes `typingAttributes`, which isn't an edit and isn't registered; the attributes reset when
  the selection moves. In a word the input method is composing, they apply to what's typed next and the rest keeps its style. Editing `textStorage` yourself isn't registered either, as on iOS
  ([TextFormattingUndo.swift](Sources/UIKit/Implemented/Text/TextFormattingUndo.swift)). The
  keyboard hides while a sheet or full-screen controller covers the first responder's screen, and comes back
  after. A text view draws its text in 256 pt tiles, only
  where it shows, so long text stays within the GPU's texture size. Removing views that hold the first
  responder from their window ends its editing, as on iOS; moving them within the window doesn't. When the
  keyboard (or a rotation) shrinks an editing text view, it scrolls its caret back into view, and the scroll
  views around an editing text view follow its caret as it moves, as on iOS. Android hides the
  keyboard on a rotation and when it recreates the activity, and it may hide it when it brings the app back
  (with the text input bridge, the input method sometimes shows it again by itself for the focused bridge
  view). iOS keeps it up while a text input is first responder, so whenever the window is created or the
  configuration changes while UIKit wants the keyboard, NDKPlatform reads the insets up to 6 times, 0.3 s
  apart, and asks for the keyboard again while it's hidden. In a recreated activity UIKit first starts input
  on the new activity's bridge, so the keyboard that comes back is connected to the text input.
  Keyboard changes post `UIResponder`'s keyboard notifications with the frame in screen coordinates
  (`keyboardFrameEndUserInfoKey` as an `NSValue`). The keyboard isn't part of the safe area, as on iOS.
- **Clipboard.** `UIPasteboard.general` is `ClipboardManager`, with strings, URLs, `items` and
  `changeCount`. A copy by another app counts as a change (and posts `changedNotification`) when the app
  next reads `changeCount` or regains focus. Images, colors and other data stay in the process on top of
  the clipboard's text until another app copies something. `detectPatterns` / `detectValues` report web URLs,
  numbers and web searches. Named pasteboards, and the general one without the service, live in the process.
  `concealed` items are copied without Android's sensitive-content flag.
- **Haptics.** The feedback generators call the decor view's `performHapticFeedback`, or the `Vibrator`
  when that's refused (see [Menus and interactions](#menus-and-interactions)). Without the service they do
  nothing.
- **System.** [System.swift](Sources/AndroidJNIServices/System.swift) is the `SystemService` behind
  `UIDevice`, `UIScreen` and `UIApplication` (see [SystemService.swift](Sources/UIKitPlatform/SystemService.swift)):
  `Build.MODEL` and `VERSION.RELEASE`, the device name, the battery broadcast, the display's rotation and
  refresh rate, the window's `screenBrightness` and `FLAG_KEEP_SCREEN_ON` (`isIdleTimerDisabled`),
  `setRequestedOrientation`, intents for `open(_:)` (`ACTION_VIEW`, `DIAL` for `tel:`, `SENDTO` for `mailto:`
  and `sms:`; `openSettingsURLString` shows the app's page in Settings) and `canOpenURL` (`resolveActivity`,
  which needs the schemes in the manifest's `<queries>`), the launching intent, and dynamic launcher
  shortcuts for `shortcutItems`. Dark mode and layout direction come from the activity's `Configuration`
  (the NDK's `AConfiguration_fromAssetManager` goes stale after a configuration change), and the files
  directory from `ANativeActivity`. Without the service, UIKit reports defaults and opens nothing.
- **Accessibility.** `UIAccessibility.isVoiceOverRunning` is TalkBack's touch exploration and
  `isReduceMotionEnabled` is "Remove animations" (animator duration scale 0).
  `UIAccessibility.post(notification: .announcement, argument:)` speaks through
  `View.announceForAccessibility`. The font scale sets `preferredContentSizeCategory` (1.0 is Large, 1.3
  is XXL, 2.0 is AX Large) in the traits and `UIApplication`, and `UIFont.preferredFont(forTextStyle:)`
  scales with it, as do `UIFontMetrics`' `scaledFont(for:)` and `scaledValue(for:)` (every text style by
  the body size's ratio). Bold text (API 31 and later) makes preferred fonts one weight heavier. Labels (and a
  button's `titleLabel`), text fields (their text, placeholder and typing attributes) and text views with
  `adjustsFontForContentSizeCategory` re-font themselves and relay out when the category changes, if their
  fonts (attributed ones included) came from `preferredFont(forTextStyle:)` or `UIFontMetrics`
  (`_ContentSizeCategoryAdjusters` in
  [UIFontMetrics.swift](Sources/UIKit/Implemented/Graphics/UIFontMetrics.swift)). Table cells' and
  header-footer views' built-in labels and list content configurations adjust by default, as on iOS.
  `traitCollectionDidChange(_:)` then reaches every view controller and view in the windows (views out of a
  window at the time hear when they come back, so a list behind a pushed screen re-measures its rows), and the change
  posts UIKit's status notifications and `UIContentSizeCategory.didChangeNotification`. The other statuses
  come from the same service ([AccessibilityStatus.swift](Sources/AndroidJNIServices/AccessibilityStatus.swift)),
  listed under Accessibility below. A button with an image and no title or label reads its catalog image's name,
  underscores as spaces, as iOS does; iOS's accessibility runtime may rewrite other names (camel case, symbols)
  in ways it doesn't, so give such buttons a label to be sure what both read.

### System and environment

- **Device and screen.** [UIDevice](Sources/UIKit/Implemented/App/UIDevice.swift) reports `systemName`
  "Android", the model and version, an `identifierForVendor` kept in the app's files directory, battery
  level and state with their notifications (read once a minute and on resume while monitoring), and an
  `orientation` that follows the display's rotation (there's no sensor reading, so no face up or down).
  [UIScreen](Sources/UIKit/Implemented/App/UIScreen.swift) adds `brightness`, `maximumFramesPerSecond`,
  `nativeBounds`, the coordinate spaces, `displayLink` and `snapshotView`.
- **Traits.** [UITraitCollection](Sources/UIKit/Implemented/Views/UITraitCollection.swift) holds every
  system trait and custom `UITraitDefinition`s; [UITraits.swift](Sources/UIKit/Implemented/Views/UITraits.swift)
  has `traitOverrides` on views, view controllers and window scenes, `registerForTraitChanges`,
  `updateTraitsIfNeeded()` and `UITraitCollection.current` during layout and drawing. Night mode is
  `userInterfaceStyle` and changes live (`adb shell cmd uimode night yes`): views whose traits changed hear
  `traitCollectionDidChange(_:)` and their registrations, and redraw dynamic colors.
- **App and scenes.** Scene apps get iOS's order: `scene(_:willConnectTo:options:)`, `sceneWillEnterForeground`,
  `sceneDidBecomeActive`, each followed by the scene's and the app's notification; the app delegate's
  lifecycle methods run only without scenes. A URL or shortcut that launched the app arrives in the launch
  options and `connectionOptions` (`urlContexts`, `shortcutItem`). One opened while the app runs goes to
  `scene(_:openURLContexts:)` and `windowScene(_:performActionFor:completionHandler:)` (or the app
  delegate's `application(_:open:options:)` without scenes), given
  [UIKitActivity](Android/java/com/soumyamahunt/androidkit/UIKitActivity.java) as the manifest's activity
  with `launchMode="singleTask"`: it's NativeActivity plus `onNewIntent`, which keeps the new intent for
  UIKit to read when the activity resumes. An intent is delivered once: not again after the activity is
  recreated, nor when the user returns through Recents. Rotation, resizing and trait changes reach the
  scene delegate's `windowScene(_:didUpdate:interfaceOrientation:traitCollection:)`. Background
  tasks get iOS's 30-second budget. `supportedInterfaceOrientations` (the app's, the scene delegate's, the
  top full-screen view controller's and `requestGeometryUpdate(.iOS(interfaceOrientations:))`) become the
  activity's requested orientation, updated by `setNeedsUpdateOfSupportedInterfaceOrientations()`. As on
  iOS, a navigation controller answers for itself (or through its delegate's
  `navigationControllerSupportedInterfaceOrientations(_:)`) rather than asking its top view controller, and
  a sheet doesn't change the orientations.
  `registerForRemoteNotifications()` registers with the push service in `RemotePush.provider` (see
  [UserNotifications](#usernotifications)), and without one reports `didFailToRegisterForRemoteNotificationsWithError`.
- **State restoration.** When the app goes to the background, the scene delegate's
  `stateRestorationActivity(for:)` (a property-list `NSUserActivity`) and, if the app delegate opts in, the
  `encodeRestorableState(with:)` of view controllers with restoration identifiers are saved in the files
  directory, and handed back at the next launch (`session.stateRestorationActivity`,
  `scene(_:restoreInteractionStateWith:)`, `decodeRestorableState(with:)`); see
  [UIStateRestoration.swift](Sources/UIKit/Implemented/App/UIStateRestoration.swift). Closing the app with
  back discards them, as swiping it away does on iOS.
- **Fonts and images.** [UIFontDescriptor](Sources/UIKit/Implemented/Graphics/UIFontDescriptor.swift)
  matches the system's faces by family, face, traits and design. `UIImage(systemName:)` draws about 100 line
  symbols of UIKit's own ([UIImage+Symbols.swift](Sources/UIKit/Implemented/Graphics/UIImage+Symbols.swift),
  not Apple's artwork) at the configuration's size, weight and scale, as template images; other names are
  nil. `pngData()` and `jpegData(compressionQuality:)` use `AndroidBitmap_compress`. Image views draw
  resizable images as nine slices, play animated images, and pick a `UIImageAsset`'s variant (an asset
  catalog's dark appearance) for their traits. `UIDocument` reads and writes one file, with autosave.

### Views and windows

- **Snapshots** (`snapshotView(afterScreenUpdates:)`, `resizableSnapshotView(from:…)`,
  `drawHierarchy(in:afterScreenUpdates:)`) render the layer tree through the software compositor, so they
  match what's on screen. **Corners**: `cornerConfiguration` with fixed, capsule and container-concentric
  radii, and `UIShape`s for hover styles and pointer shapes ([UIShape.swift](Sources/UIKit/Implemented/Views/UIShape.swift)).
- **Motion effects** ([UIMotionEffect.swift](Sources/UIKit/Implemented/Views/UIMotionEffect.swift)) read the
  accelerometer through `ASensorManager` (Reduce Motion turns them off) and offset the layers' presented
  values, so parallax doesn't touch the model. The same sensor detects shakes: the key window's responder
  chain gets `motionBegan`/`motionEnded(.motionShake)`, and with `applicationSupportsShakeToEdit` an undo
  manager with something to undo offers Undo and Redo in an alert. On the emulator, use Extended controls
  > Virtual sensors to tilt or shake it.
- **Hover** ([UIHover.swift](Sources/UIKit/Implemented/Views/UIHover.swift)): a mouse or a hovering stylus
  drives `UIHoverGestureRecognizer`, hover styles (highlight and lift), pointer interactions' regions and
  styles, and tool tips (`toolTip`, `UIToolTipInteraction`) after the pointer rests for 0.6 s. The mouse wheel scrolls
  the innermost scroll view under the pointer with room left. A stylus
  touch reports `altitudeAngle` and `azimuthAngle(in:)` from Android's tilt and orientation.
- **Appearance proxies** ([Appearance.swift](Sources/UIKit/Implemented/Views/Appearance.swift)): `appearance()`,
  `appearance(whenContainedInInstancesOf:)` and the two `appearance(for:…)` variants return a real instance of
  the class that stays out of the hierarchy and records what's set on it. Each property that UIKit's headers
  mark with `UI_APPEARANCE_SELECTOR`, plus `tintColor`, reports its setter to it. A view takes the matching
  values just before `didMoveToWindow()`, unless its property was already set. As on iOS, the container chain
  decides first, then the class depth, the containers' class depth, the number of traits, and last which proxy was
  made later. Proxies for traits follow trait changes.
  An app's own appearance method (one it calls on a proxy, which iOS's proxy replays on each view) can't be
  intercepted without the Objective-C runtime: on a proxy it would run once, on the proxy. Calling
  `replaysAppearanceMethod { $0.method(argument) }` first in the method, under `#if os(Android)`, records it on a
  proxy (it then returns true, and the method returns), so it runs on each view the proxy styles, with that view's
  values, as on iOS.
  Changing a proxy restyles views the next time they enter a window. SwiftUI's `Text` draws with a label, but
  isn't one on iOS, so `UILabel` proxies leave it alone (`_ignoresAppearanceProxies`). A new appearance
  property in UIKit needs a case in `_AppearanceSlot` and an `_appearanceDidSet` call in its setter; a default
  that UIKit sets on itself goes in `_withoutAppearanceTracking`.
- **Windows** stack by `windowLevel`, post their key and visibility notifications, and hand key status to
  the frontmost visible window when the key window hides. A presented sheet dims the tint of the views behind
  it (`tintAdjustmentMode`). Media keys reach the first responder's `remoteControlReceived(with:)` between
  `beginReceivingRemoteControlEvents()` and `endReceivingRemoteControlEvents()`. As on iOS, the app and the scene
  hold their windows weakly (a window the app lets go of goes away, even a visible one), and a touch goes to the
  frontmost window whose `hitTest(_:with:)` finds a view: an overlay window that answers nil passes it to the
  windows behind.
- **Drawing**: an override of `draw(_:)` that calls `super.draw(rect)` first still draws; only a class whose
  drawing is UIView's own (nothing drawn) goes without a backing image. `UIButton`'s `titleLabel` and
  `imageView` show a new title or image as soon as it's set, so code can measure them before layout. As on
  iOS, `setNeedsDisplay()` while a layer draws (a view that changes its own text or colours inside `draw(_:)`)
  is ignored, rather than drawing it again without end.
- `setNeedsUpdateProperties()` and `updateProperties()` run before layout and re-run when an `@Observable`
  value they read changes; `@Invalidating` properties invalidate layout, display, constraints and the rest.
  Color and data assets (`UIColor(named:)`, `NSDataAsset`) are read from the bundle's asset catalog. An image
  set's Render As setting (`"template-rendering-intent"` in its Contents.json) gives the image's
  `renderingMode`, so a template image is tinted by its view's `tintColor`, as on iOS.

`ViewsDemoViewController` in HelloUIKit shows snapshots, parallax, hover effects, corners, windows at two
levels, shake to undo and tint dimming.

### Text input

An input method (Gboard, the AOSP keyboard) edits an app's text only through an `InputConnection`, which
only a Java view can hand out, and NativeActivity's view has none. [TextInputBridge.java](Android/java/com/soumyamahunt/androidkit/TextInputBridge.java)
is that view and nothing more: a 1-pixel view that draws nothing, added to the activity with
`addContentView` as the services start. It takes focus while a `UIKeyInput` responder is first responder,
fills the `EditorInfo` and returns a `BaseInputConnection` whose every call is a `native` method that
[TextInputBridge.swift](Sources/AndroidJNIServices/TextInputBridge.swift) registers with `RegisterNatives`.
The input method calls it on the main looper, which is UIKit's main thread, so each call reaches UIKit
synchronously and getters such as `getTextBeforeCursor` answer at once. Every connection made since UIKit last
restarted input stays live (the input method manager makes a second one when an accessibility service turns
on, while the input method keeps typing into the first); restarting input ends them. `adb shell setprop debug.uikit.ime 1`
logs every call and the thread it came on.

UIKit's side, [InputConnection.swift](Sources/UIKit/Implemented/Text/InputConnection.swift), edits the first
responder through `UITextInput`, as iOS's keyboard does:

- Composing text (`setComposingText`, `setComposingRegion`) is marked text, which text fields and views
  underline. Committing a word, a suggestion or an autocorrection replaces it through `insertText`, and
  `deleteSurroundingText` and `replaceText` go through `replace(_:withText:)`, so the delegate's
  `shouldChangeCharactersIn` / `shouldChangeTextIn` sees every change and can refuse it, and the control
  sends `.editingChanged`. Offsets are UTF-16 code units, as in Java and `NSRange`. Ranges the input method
  sends (deletions, selections, composing regions, replacements) are clamped to the text and widened so they
  never split a surrogate pair, and text handed to the input method never starts or ends in half of one.
- The action key and Enter are Return: a text field asks `textFieldShouldReturn(_:)` and sends
  `.editingDidEndOnExit` and `.primaryActionTriggered`, and a text view types a newline. Moving to the next
  field is up to the delegate, as on iOS.
- Keys the input method sends (`sendKeyEvent`: Delete, Enter, arrows, digits from some keyboards) end
  composing, then are typed at once like soft keyboard keys, so they keep their order with its other calls.
  Select all, cut, copy and paste from the input method act on the responder. A secure field doesn't copy,
  and gives the input method no initial, extracted or selected text, only the characters around the caret.
- Changes the input method didn't make (hardware typing, taps that move the caret, code that sets the
  selection) reach it through `updateSelection`, which UIKit learns about as the responder's
  `inputDelegate`. Setting a control's whole text restarts input, as Android's text views do.
- The keyboard comes from the responder's `UITextInputTraits` when input starts, and again after
  `reloadInputViews()`: `keyboardType` picks the input type (email, URL, number pad, decimal pad, phone
  pad, name, ASCII-only), or, for the default keyboard, `textContentType` does (email, URL, phone, one-time
  code, names, addresses). `isSecureTextEntry` makes it a password field with no suggestions,
  `autocapitalizationType` sets caps, `autocorrectionType = .no` turns suggestions off, and `returnKeyType`
  sets the action key (Go, Search, Send, Next, Done; the default is Enter). A text view is multi-line, and
  its Enter key types a newline. The keyboard never goes fullscreen in landscape.
- A responder that adopts only `UIKeyInput` gets committed text through `insertText` and deletions through
  `deleteBackward()`. With the default keyboard it asks for key events (`TYPE_NULL`), as Android's plain
  views do; a `keyboardType` it sets is used, without suggestions.

Without the bridge (`hasCode="false"`), the input method has no connection and sends key events. Text it
commits without key codes (`ACTION_MULTIPLE`, such as symbols from Gboard's symbol pages) loses its
characters on the way to native code, so the service reads them back through JNI from the framework's
private fields (`NativeActivity.mCurInputQueue` to the queued `KeyEvent`, see
[TextInput.swift](Sources/AndroidJNIServices/TextInput.swift)); if that fails, UIKit logs a warning once and
drops the text. With the bridge that reader is off: the input method commits through the connection, and the
keys it sends arrive there with their characters.

### Text services

[Text/](Sources/UIKit/Implemented/Text) also has the services around text editing; the demo is
[TextServicesDemoViewController](Examples/HelloUIKit/Sources/HelloUIKit/TextServicesDemoViewController.swift).

- **Spell checking.** `UITextChecker` asks Android's spell checker (the user's choice, Gboard by default)
  through [TextServicesBridge.java](Android/java/com/soumyamahunt/androidkit/TextServicesBridge.java), which
  waits up to 1.5 s for its answer; answers are cached per language. `availableLanguages` are the checker's
  (`en_US`), and learned words are kept in the app's files. While a text field or view edits, misspelled words
  get a red dotted underline (checked off the main thread a moment after typing stops, not the word being
  typed, in the keyboard's language), and the edit menu on one starts with up to three corrections. The
  underlines are worked out again only when the text, selection, layout or answers change. `spellCheckingType` and
  `autocorrectionType` turn it off, as do secure entry and address and number keyboards.
- **Input modes.** `UITextInputMode.activeInputModes` and `textInputMode` come from the input method's
  current and enabled subtypes, read off the main thread when the keyboard comes up (a busy system can take
  seconds to answer); a change posts `currentInputModeDidChangeNotification`.
- **Custom input views.** A first responder's `inputView` (or `inputViewController`) replaces the soft keyboard,
  and `inputAccessoryView` sits above either, in a window over the app's; the keyboard notifications and
  `keyboardLayoutGuide` follow them. `UIInputViewController.textDocumentProxy` edits the first responder.
- **Find and replace.** `UITextView.isFindInteractionEnabled` adds a `UIFindInteraction`, whose navigator bar
  (search and replace fields, result count, previous and next, options for case and word matching) sits above
  the keyboard; Back closes it, after any menu or picker pop-up above it, and it leaves with its view. Matches are highlighted. Any `UITextSearching` view works with
  `UITextSearchingFindSession`.
- **Custom text views.** `UITextInteraction` gives a view's own `UITextInput` taps, double-tap and long-press
  selection, selection handles with a loupe, and the edit menu, drawn by `UITextSelectionDisplayInteraction`.
  A text input without `textInputView` is taken to be its own view, as on iOS.
  `UITextInputStringTokenizer` works on any `UITextInput`. Dragging a text field's or view's handles shows the loupe too.
- **Formatting.** `UITextFormattingViewController` is a sheet of the configuration's components (font, size,
  bold, italic, underline, strikethrough, colors, highlights, lists, indentation, alignment). Changes go to its
  delegate, or without one to the text view that was first responder when it was made, if
  `allowsEditingTextAttributes`. `UITextFormattingCoordinator.toggleFontPanel(_:)` shows the font picker.
  `UIFontPickerViewController` lists the font families (or faces) in their own typefaces, with search.
- **Older APIs.** `UIMenuController` shows the edit menu over a target rect, and its `menuItems` join text
  controls' edit menus (their actions reach a `SelectorPerforming` responder). `UILocalizedIndexedCollation`
  sections by the language's alphabet plus `#` (letters of other scripts go under `#`); it can't call a collation string selector, so it collates
  strings themselves (or `description`), and adds `section(for:by:)` and `sortedArray(from:by:)` taking a key
  path or closure.

### Accessibility

TalkBack, Switch Access and `uiautomator` read an app through `AccessibilityNodeInfo`s, which only a Java
`AccessibilityNodeProvider` can hand out. [AccessibilityBridge.java](Android/java/com/soumyamahunt/androidkit/AccessibilityBridge.java)
is that provider and nothing more: each callback is a `native` method that
[AccessibilityBridge.swift](Sources/AndroidJNIServices/AccessibilityBridge.swift) registers with
`RegisterNatives`. The manifest needs nothing for it; Swift loads the class through the
activity's class loader and installs it on NativeActivity's content view (its accessibility delegate's
provider, plus a hover listener for touch exploration). If the APK has no dex (`hasCode="false"`), the
class isn't found, the log says so, and accessibility falls back to the settings and announcements above.

UIKit's side is in [Accessibility.swift](Sources/UIKit/Implemented/App/Accessibility.swift):

- `UIResponder` has the whole `UIAccessibility` informal protocol (labels, values, hints, traits, frames,
  activation points, containers, `accessibilityElements`, custom actions, the `…Block` variants), plus
  `UIAccessibilityElement` and `UIAccessibilityCustomAction`. Defaults follow iOS: labels, controls and text
  input are elements, a label's text or a button's title is its label, and an element with no label reads
  the labels inside it. Unlike iOS, an image view also becomes an element once it has a label. Objects that
  aren't responders get the parts of the protocol apps set on them: bar items, gesture recognizers (which nothing
  reads, as on iOS) and `UIContextualAction`, whose swipe button reads its label (else its title), hint and value.
- While a service is on, `_AccessibilityTree` rebuilds a snapshot after every frame's layout, in reading
  order (top to bottom, then left to right; `accessibilityElements` and `shouldGroupAccessibilityChildren`
  keep their order). Hidden views, `accessibilityElementsHidden` and siblings of an
  `accessibilityViewIsModal` view are left out. Each object keeps its virtual view ID across rebuilds, except
  table and collection view cells, whose IDs belong to their rows: a cell the list reuses for another row
  takes that row's ID, so the screen reader's focus stays on the row, as VoiceOver's does. Touch exploration
  picks the frontmost element under the finger (the smallest, among a container's own elements).
  The snapshot sits behind a lock ([AccessibilityTree.swift](Sources/UIKitPlatform/AccessibilityTree.swift)),
  so the Java callbacks never touch views; actions are queued onto the main queue.
- Traits become roles (`Button`, `TextView`, `ImageView`, `EditText`, `SeekBar`, `Switch`, scroll
  views), `.header` becomes a heading, `.notEnabled` disabled. Double tap calls `accessibilityActivate()`,
  then sends a button's `.touchUpInside`, focuses text input, selects a table or collection view cell
  (through the delegate's `shouldHighlight` and `willSelect`/`didSelect`), or taps the activation point.
  Scroll gestures increment or decrement adjustable elements, else page the nearest scroll view and post
  `.pageScrolled`.
- Text fields and editable text views are `EditText`s: the text is the value, the placeholder the hint, secure
  entry a password (read as bullets), and the keyboard focus (`findFocus(FOCUS_INPUT)`) follows the first
  responder. A read-only text view is static text. TalkBack's "set text" edits through the editor (one line
  for a text field), so the delegate can refuse it, and focusing or clearing focus becomes or resigns first
  responder (which shows or hides the keyboard).
- Besides a debounced content change for the window, the bridge sends what an Android view sends about
  itself: `TYPE_VIEW_CLICKED` after a double tap (once the tree shows its effect), `TYPE_VIEW_TEXT_CHANGED`
  with the removed and added text as a field's text changes, a state-description change when a value, the
  selection or a toggle changes, and `TYPE_VIEW_FOCUSED` when a text input takes the keyboard focus.
- A navigation bar's buttons read their bar item's `accessibilityLabel` (and hint, value, traits, language and
  identifier, which `UIBarItem` has here as iOS gives every `NSObject` them), else their title; system items
  with glyph titles read as "Add", "Close", "Refresh" and so on.
- A cell responds to a double tap only when its list would select it (`allowsSelection` and the delegate's
  `shouldHighlight`), and a tap recognizer makes an element clickable when it's on the element or an ancestor
  below the view controller's root view and any scroll view (one on the root, there to dismiss the keyboard,
  doesn't).
- Tables are `ListView`s and collection views `GridView`s, with `CollectionInfo` (rows, and the columns of
  the widest visible line of a vertical flow layout; a horizontal one's lines are columns) and each cell's
  `CollectionItemInfo`. A cell whose content is
  only text reads as one element combining its labels, and is selected when it is selected or shows a
  checkmark; a cell holding controls, text input or a view the app made an element (its content view, say) stays
  a container, and its elements keep their own labels and identifiers. Such a cell is a node of its own, holding
  them, when it has an `accessibilityIdentifier`. A `UIButton` is a `Button` even when the app sets its traits
  without `.button` (`[.selected]` for a selected tab), as VoiceOver and XCUITest still treat it. A list cell's accessories are part of
  it, except the ones that act (delete, insert, reorder, detail and outline disclosure, and any with an
  action), which are labeled buttons ("Delete", "Expand"). Section headers, pinned ones
  included, are headings.
  Back is `accessibilityPerformEscape()`. Custom actions appear in TalkBack's actions menu, along with
  "Show Menu" for an element in a view with a `UIContextMenuInteraction` (or a control with a long-press
  menu), since TalkBack's double-tap-and-hold doesn't reach UIKit as a long press.
- `.screenChanged` (posted by navigation pushes and pops, and by presenting and dismissing) moves focus
  to the new screen's first element or the argument, and TalkBack announces the screen's title (its first
  heading, such as the navigation bar's title, or the top view controller's title), which becomes the
  view's accessibility pane title, as TalkBack ignores window-state events from a view; `.layoutChanged`
  refreshes the tree;
  `.announcement` and `.pageScrolled` speak.
- Android draws no focus highlight over a surface native code owns, so UIKit draws a green ring around
  the focused element.

The rest of `UIAccessibility` is in [UIAccessibility+Status.swift](Sources/UIKit/Implemented/App/UIAccessibility+Status.swift):

- **Status.** Each `is…Enabled` / `is…Running` reads an Android setting, re-read (posting the matching
  `…StatusDidChangeNotification`, and the old `UIAccessibilityVoiceOverStatusChanged`) whenever the settings
  are: Switch Control is Switch Access running, AssistiveTouch the Accessibility Menu, Speak Screen and Speak
  Selection Select to Speak, grayscale and differentiate without color the color correction modes
  (grayscale, and the others), invert colors color inversion, darker system colors high-contrast text or the
  activity's high-contrast setting (the traits' `accessibilityContrast` is then `.high`), closed captioning `CaptioningManager`, mono audio the system's mono
  setting, and Guided Access screen pinning (lock task mode). `prefersCrossFadeTransitions` follows reduce
  motion.
- **Guided Access.** `requestGuidedAccessSession(enabled:)` pins or unpins the screen with
  `startLockTask`/`stopLockTask`, and only when a device owner has allowed the app
  (`DevicePolicyManager.isLockTaskPermitted`), as iOS allows it only for supervised apps; otherwise the handler
  gets `false`. `configureForGuidedAccess` fails with `.permissionDenied`, and every restriction is `.allow`.
- **Announcements** finish: while TalkBack runs, `announcementDidFinishNotification` follows after about the
  time TalkBack takes to say the text (15 characters a second, at least 0.6 s), and a newer announcement ends
  the previous one unsuccessfully. Android doesn't say when speech ends, so this is an estimate. Without a
  screen reader nothing finishes, as on iOS.
- **Speech attributes.** An attributed label, value or hint keeps its plain text in step; ranges with
  `.accessibilitySpeechSpellOut` are read letter by letter, and `.accessibilitySpeechLanguage` (or
  `accessibilityLanguage`) is the element's language.
- **Rotors** ([AccessibilityRotors.swift](Sources/UIKit/Implemented/App/AccessibilityRotors.swift)). TalkBack has
  no rotor an app can add to, so each of an element's `accessibilityCustomRotors` becomes two custom actions,
  "Next …" and "Previous …" (a system rotor uses its name, such as "Next Headings"). They run the rotor's
  search from the focused element (continuing from a range it last returned there), select a text range it returns, and move TalkBack's focus to the
  result. `UIAccessibilityLocationDescriptor` and `UIAccessibilityCustomRotorItemResult` are complete.
- **Large content viewer** ([LargeContentViewer.swift](Sources/UIKit/Implemented/App/LargeContentViewer.swift)).
  At accessibility text sizes (font scale 2.0 and up), a long press on a view with a
  `UILargeContentViewerInteraction` shows the item under the finger (the delegate's, else the deepest view with
  `showsLargeContentViewer`) enlarged in a panel in the middle of the screen; lifting the finger hides it
  and, without a delegate, taps the item if it's a control. Titles and images default to a button's or label's,
  and `enabledStatusDidChangeNotification` follows the text size.
- **Typed notification messages** ([NotificationMessages.swift](Sources/UIKit/Implemented/App/NotificationMessages.swift)).
  Every UIKit `…Message` (accessibility, application, scene, screen, device, keyboard, text field and view,
  document, pasteboard, focus and so on) is there, with its identifier for
  `NotificationCenter.addObserver(of:for:using:)`, `makeMessage(_:)` and `makeNotification(_:)`. Android's
  Foundation has the typed API without the classic bridge, so UIKit observes each classic name and posts the
  message built from it, from the first time the app names any message identifier.

### Keyboard focus

[Interaction/Focus](Sources/UIKit/Implemented/Interaction/Focus) has iPadOS's focus system, driven by a
hardware keyboard: Tab and Shift-Tab move between focus groups, the arrows move within the focused group to
the nearest item in their direction, and Enter, Space and the D-pad's center activate the focused item (as
TalkBack's double tap does). Nothing has focus until the first such key, which focuses the screen's preferred
item. Keys a responder takes in `pressesBegan`, or that text being edited uses, don't move focus.

- Items are views whose `canBecomeFocused` is true (editable text inputs, and cells of lists with
  `allowsFocus`), visible, enabled for interaction and in the key window's frontmost screen. As on an
  iPad, buttons and other controls aren't focusable unless a subclass says so.
- Groups are `focusGroupIdentifier`s (a view controller's is its own), else each scroll view; Tab enters a group
  at its last focused item, else its highest `focusGroupPriority` item, else the first in reading order.
- Every update asks `shouldUpdateFocus(in:)` of both items and their environments (and lists'
  `canFocusRowAt`/`shouldUpdateFocusIn` delegate methods), then calls `didUpdateFocus(in:with:)` with a
  `UIFocusAnimationCoordinator` whose animations run together, posts `UIFocusSystem.didUpdateNotification`
  (or `movementDidFailNotification`), makes a focused text input first responder, scrolls the item into view,
  and, with `selectionFollowsFocus`, selects a focused row. Lists remember the focused index path
  (`remembersLastFocusedIndexPath`) and their `indexPathForPreferredFocusedView`.
- `setNeedsFocusUpdate()` / `updateFocusIfNeeded()` and `UIFocusSystem.requestFocusUpdate(to:)` move focus
  through `preferredFocusEnvironments`, once the keyboard has engaged focus. Focus restores after a
  presentation is dismissed (`restoresFocusAfterTransition`), and an item that's hidden or removed loses it.
- `UIFocusGuide`s take part in arrow moves and send focus on to their `preferredFocusEnvironments`.
- The focused item draws a halo in its tint color: its `focusEffect` (`UIFocusHaloEffect` with a rect,
  rounded rect or path, position and container view; by default the view's bounds and corner radius) on
  top of the windows, clipped to the container or the nearest scroll view. A `nil` effect draws none.
- `UIFocusDebugger` reports `status()`, `checkFocusability(for:)`, `simulateFocusUpdateRequest(from:)`,
  `preferredFocusEnvironments(for:)` and `focusGroups(for:)` as text.

### Packaging

[Scripts/package-apk.sh](Scripts/package-apk.sh) builds the APK without Gradle:

- `aapt2` compiles `Android/res` (and an app's own `RES` folder, if set) and links the manifest.
- The libraries are stored uncompressed and 16 KB-aligned (`zipalign -P 16`), so they load straight
  from the APK (`extractNativeLibs="false"`).
- Unless the manifest has `hasCode="false"`, `javac` compiles `Android/java` (the bridges and helpers) and an
  app's own `JAVA_SRC` folder, if set, against `android.jar`, and `d8` turns them into `classes.dex`. Nothing is
  shrunk or obfuscated, so the native method names stay as they are.
- `THEME` or `THEME_FILE` goes in as `assets/AndroidKit/theme.json`, the app's [theme](#themes).
- `apksigner` signs the APK with the debug key.
- `EXTRA_LIBS` adds more libraries (`make apk VALIDATION=1` adds the validation layer this way) and
  `DEBUGGABLE=1` marks the app debuggable.

[collect-libs.sh](Scripts/collect-libs.sh) copies `libmain.so` and every library it needs from the
Swift SDK and the NDK (`libc++_shared.so`), following `DT_NEEDED`.

Swift 6.4's Foundation for Android never reads the device's language and region: `Locale.current` is always
`en_001` (English, World), so it measures in metric, weeks start on Monday and dates put the day first wherever
the device is. swift-foundation 6.5 reads them from Android's system properties. Until the SDK has that,
`make foundation` ([build-foundation.sh](Scripts/build-foundation.sh)) rebuilds `libFoundationEssentials.so` from
swift-foundation's source for the SDK's release with the patches in [Docker/foundation](Docker/foundation), with the
flags and SDK libraries of swift-foundation's own build, into a `foundation-6.4.3` folder in `Docker/cache/`, and `collect-libs.sh`
packages it instead of the SDK's (it warns when it isn't there). Apps still build against the SDK's
`FoundationEssentials` module, so a patch only changes what Foundation does, never its API; the script fails unless
the new library exports every symbol of the SDK's and needs no other library. The patch makes `Locale.current` the
device's locale, as 6.5 does: the first of `persist.sys.locale`, then `persist.sys.language` with
`persist.sys.country` and `persist.sys.localevar` (devices upgraded from Android 5), then `ro.product.locale`, then
`ro.product.locale.language` and `ro.product.locale.region` (default `en-US`). A device set to English (United
States) gets `en_US`, the US measurement system, weeks from Sunday and `["en-US"]` as `Locale.preferredLanguages`,
as on iOS.

Apps must use `android:theme="@style/Theme.UIKit"` ([themes.xml](Android/res/values/themes.xml)). It
makes the system bars transparent, with dark icons by day and light icons in dark mode, since UIKit
draws the bars' area itself. `TARGET_SDK` defaults to 35, where Android draws apps edge to edge. The
safe area comes from the JNI insets service then, so an app that turns the services off should build
with `TARGET_SDK=34`. The activity's `configChanges` should include
`fontScale|fontWeightAdjustment|assetsPaths`, as the example's
[manifest](Examples/HelloUIKit/Android/AndroidManifest.xml) does, so changes to the text size and the wallpaper
colors reach UIKit instead of recreating the activity.
The window is white, or black in dark mode, until UIKit draws its first frame. In the default theme, or a `THEME_FILE` based on
`material` without a seed or colors of its own, it has the device's surface color instead on Android 14 and later. Other themes keep white and black.

### Packaging with Gradle

`make apk PACKAGING=gradle` (after `make gradle-builder` once) builds the same APK with Gradle and the Android
Gradle plugin, in the Gradle container. [Scripts/package-gradle.sh](Scripts/package-gradle.sh) takes the same
arguments and variables as `package-apk.sh` (`RES`, `JAVA_SRC`, `THEME`, `THEME_FILE`, `EXTRA_LIBS`, `DEBUGGABLE`,
`TARGET_SDK`, `KEYSTORE`), stages them, and builds [Android/gradle](Android/gradle). The libraries still come from
`collect-libs.sh`, and are stored uncompressed and 16 KB-aligned as before. It also takes:

- `DEPENDENCIES`: a file of the app's Android libraries, one per line, which Gradle downloads with what they need
  and puts in the APK (their classes in `classes.dex`, their resources and manifest entries merged with the app's):

  ```text
  # Maven coordinates go in implementation unless another configuration is named first, as in the line below.
  androidx.browser:browser:1.10.0
  com.google.android.gms:play-services-location:21.4.0
  com.google.firebase:firebase-messaging:26.0.3
  runtimeOnly com.example:tool:1.0
  # A path, relative to this file, adds a local AAR or JAR.
  libs/vendor-sdk.aar
  ```

  The app's Swift code reaches them through JNI, as AndroidKit's own [Java services](#java-services-through-jni) do,
  or through [swift-java](#swift-java).
- `MAVEN_REPOS`: more Maven repository URLs, space-separated, after Google's and Maven Central.
- `GRADLE_EXTRA`: a `.gradle.kts` file applied to the app's build, for anything else (Gradle plugins aside).
- `RESOURCES` and `INFO_PLIST`: the app's iOS resources and its `Info.plist`, which go into `Bundle.main` (see
  [Bundle and resources](#bundle-and-resources)). With `PACKAGING=gradle` they default to HelloUIKit's
  [Resources](Examples/HelloUIKit/Resources).
- `AGP_VERSION` picks the Android Gradle plugin (default 9.5.3).

The manifest's `package`, `versionCode` and `versionName` become the application ID and version (and the bundle's
`CFBundleIdentifier` and versions), and its `android:label`, unless it's a resource reference, becomes
`CFBundleName` when the `Info.plist` has none. The APK is named after the output file (`build/HelloUIKit.apk`).
`make apk` passes `KEYSTORE` (mounted read-only from wherever it is), `DEBUGGABLE` and `EXTRA_LIBS` into the
container; other paths it reads (`RES`, `JAVA_SRC`, `RESOURCES`, `DEPENDENCIES`, `EXTRA_LIBS`, …) must be inside the
repository, which is the container's `/src`. Without `KEYSTORE` the APK is signed with the debug key, and the script
says so. The Android Gradle plugin normally leaves some assets out (folders starting with `_`, such as a vendor
bundle's `_CodeSignature`, names ending in `~`, `thumbs.db`, `*.scc`); AndroidKit's build file leaves out only hidden
files, as BundlePacker does, and the script checks that every file of the bundle's index is in the APK. Gradle keeps its downloads in `.build/gradle`, so only the first build is slow
(about 15 minutes with the three libraries above; about 30 seconds after that). The Gradle image adds only a JDK,
Gradle and, on arm64, x86-64 glibc to the build image.

**Limits:**

- Gradle plugins can't be applied, `google-services` included: Firebase needs its values as string resources in
  `RES` (`google_app_id`, `gcm_defaultSenderId`, `google_api_key`, `project_id`) or `FirebaseOptions` set from code.
- Nothing is shrunk (no R8), so a large library makes a large `classes.dex`. Only Java sources build; Kotlin
  libraries come in as AARs.
- arm64 only, and only an APK: no app bundle (AAB) yet.
- `KEYSTORE` is signed with the debug key's passwords and alias, as with `package-apk.sh`.
- An app's own `GRADLE_EXTRA` that sets `androidResources.ignoreAssetsPattern` again can leave bundle files out; the
  check after the build then fails.

### Themes

`UITheme` holds the values behind UIKit's semantic colors (`label`, `systemBackground`, `separator`, …), the default
tint and the text styles ([Implemented/Theme](Sources/UIKit/Implemented/Theme)), and Material's color roles
(`surfaceContainer`, `onPrimary`, …), and the sizes, shapes and colors of controls, bars, lists, alerts, menus, sheets
and pickers, and how they move. The built-in themes:

- **`.material`**, the default: Material 3's colors, text sizes, controls, bars, lists and overlays (see below). On Android 12 and later it takes the device's own colors (from
  the wallpaper) and follows them when they change; elsewhere it has Material's baseline colors.
- **`.iOS`**: the look of iOS. `UITheme.current = .iOS`, or `make apk THEME=iOS`, gives the whole app this look.
  Its bars and sheets are iOS 26's: a tab bar floating in a capsule over the content, bar button items and the back
  button (the chevron alone) in glass capsules in a 54-point navigation bar, and sheets below full height inset from
  the screen's edges with 38-point corners. As on iOS 26, items in glass are in the label color, not the bar's
  `tintColor` (an item's own tint still applies), and segmented controls are capsules without dividers. Glass is a nearly opaque color here, without blur or refraction; image
  items share a capsule and titled ones have their own, but capsules don't merge or morph as they change; the tab bar
  doesn't minimize or show a separate search tab, its lens doesn't follow a drag across the items, and with fewer than
  four tabs its capsule is a little wider than iOS's. A floating
  sheet's content is laid out at the sheet's width, where iOS lays it out at the screen's and scales it down.
- **`.iOSCompatible`** (`THEME="iOS Compatible"`): iOS before iOS 26, which an app keeps there with
  `UIDesignRequiresCompatibility`: plain bar items with the back title in a 44-point bar, a tab bar across the screen,
  sheets at the screen's edges, and segmented controls with rounded corners and dividers. Choose it yourself: Android doesn't read that Info.plist key.
- **`.material(seed:)`**: the same with colors made from a brand color, the same on every device.

```swift
var theme = UITheme.iOS
theme.name = "Brand"
theme.colors.primary = UITheme.Color(light: .systemGreen, dark: .systemMint)
theme.typography[.headline] = .init(size: 18, weight: .bold)

UITheme.current = theme                 // the whole app, at launch or while it runs
UITheme.current = .material(seed: .systemGreen)
someView.traitOverrides.theme = .iOS    // one view or view controller, and what's inside it
```

- The theme is a trait (`UITraitTheme`), so it's inherited, and `registerForTraitChanges` hears when it changes.
- What the app sets itself, or through `appearance()`, wins over the theme.
- Colors named after a hue (`systemBlue`, `systemRed`, …) are the same in every theme. `tintColor` follows it.
- A copy of `.material` with some colors changed still follows the device for the rest.
- `UITheme.named("material")` finds a theme by its name, in any case. `UITheme.register(theme)` adds the app's own.
- `theme.withoutDeviceColors()` keeps a theme that follows the device's colors to its own colors.
- Themes are `Codable`. `UITheme` isn't part of Apple's UIKit, so wrap its uses in `#if os(Android)` in shared code.

#### Controls in themes

`theme.controls` has one style for each of these controls, with its sizes, corners, colors in each state, and what its
parts look like ([UITheme+Controls.swift](Sources/UIKit/Implemented/Theme/UITheme+Controls.swift)). `.iOS` has iOS's
measurements. `.material` has the values of androidx material3's tokens
([UITheme+MaterialControls.swift](Sources/UIKit/Implemented/Theme/UITheme+MaterialControls.swift) names each source):

| Control | In `.material` |
| --- | --- |
| `UIButton` with a configuration | `.filled()` and `.borderedProminent()` are filled buttons, `.plain()` and `.borderless()` text buttons, or outlined ones with a `background.strokeWidth`, and the others tonal. They're 40 points high by default (Material's Small), 32 for `.mini` and `.small` (XSmall) and 56 for `.large` (Medium). The round corners get smaller while pressed. `.destructive` buttons have the error colors. Material has no glass: `.glass()` and `.clearGlass()` are tonal capsules, without blur, rim or shadow, whatever the tint (glass doesn't take it on iOS either), and the prominent glass styles are filled. |
| `UIButton(type: .system)` | A text button's font and colors in the layout it had: the padding shows only in the state layer. Close, info and add buttons have Material's plain glyphs. `.custom` buttons are the app's own and stay as they are. |
| `UISegmentedControl` | A connected button group of tonal buttons, 40 points high, with the selected one as a capsule. |
| `UIStepper` | Material has none. This is a connected group of two tonal buttons, as wide as iOS's and 40 points high. |
| `UITextField` with `.roundedRect` | An outlined text field with a 2-point primary border while editing. It's outlined, not filled, as a `UITextField` has no label to fill the room a filled one keeps for it. 56 points is its intrinsic height; a frame or constraint can make it shorter. Other border styles stay as they are. |
| `UISwitch` | 52 × 32 points, with an outline when off. The thumb is 16 points when off, 24 when on and 28 while pressed. |
| `UISlider` | A 16-point track with a gap on either side of a narrow bar, and a dot at its end. Value images, ticks, neutral values and the app's own images still work. |
| `UIProgressView` | A gap between the filled part and the rest of the track, and a dot at its end. `.bar` has square ends. |
| `UIActivityIndicatorView` | Compose's turning arc, with its timing: 40 points for `.large`, 20 for `.medium`. |
| `UIPageControl` | 8-point dots in primary and outlineVariant. Material has no page dots, so these sizes and colors are ours. |
| `UIRefreshControl` | An arrow on a 40-point disc that becomes the turning arc. It still makes room above the content, as UIKit does, where Material's floats over it. |
| `UIVisualEffectView` with a `UIGlassEffect` | Not glass: a surface in the view's corners, surfaceContainerHigh with a shadow (one for Material's Level 1), as a search bar or an elevated chip over a map. `.clear` glass is 85% opaque, and glass with a `tintColor` is that color. `theme.controls.glass` holds these; without it, as in `.iOS`, glass blurs. |

```swift
var theme = UITheme.material
theme.controls.switch.onTrack.normal = .init(\.tertiary)    // follows theme.colors.tertiary
theme.controls.slider.trackCorner = .small                  // theme.shapes.small
theme.shapes.small = 6
```

- `onTintColor`, `minimumTrackTintColor`, `thumbTintColor` and so on win over the theme's colors, also when they're set
  through `appearance()`. Sliders and progress views are filled with `tintColor`. In a disabled control the app's color gets
  the theme's disabled opacity.
- In a button, the configuration's `cornerStyle`, `background`, `baseForegroundColor`, `baseBackgroundColor`, `imagePadding`
  and `contentInsets` win, as does a `tintColor` of its own: the button then has iOS's shades of it. So do a segmented
  control's `selectedSegmentTintColor` and title attributes. Without title attributes, the title on such a tint is black or white.
- A change of theme changes the controls' intrinsic sizes, so Auto Layout and stack views lay them out again. A control
  that had the old theme's size as its frame gets the new one's, except page controls, whose dots stay centered in it,
  buttons and text fields.
- Selected text has the tint behind it at `textSelectionOpacity`: 0.25 in `.iOS` and 0.4 in `.material`.
- Material's switch shows a state layer around its thumb while touched, under a pointer or focused, and buttons, segments
  and steppers show one over themselves, where iOS's dim
  ([ControlStateLayer.swift](Sources/UIKit/Implemented/Controls/ControlStateLayer.swift)). A press is a
  [ripple](#motion-in-themes).
- In `.material`, buttons, segmented controls, steppers, switches, sliders and page controls take touches in at least 48 × 48 points around their center
  (`minimumTouchTarget`), without taking more room. Other controls under the finger come first, and as always in UIKit a
  superview only passes on touches inside its own bounds.

#### Bars in themes

`theme.controls` also has `navigationBar`, `toolbar`, `tabBar` and `searchBar`
([UITheme+Bars.swift](Sources/UIKit/Implemented/Theme/UITheme+Bars.swift), which names the source of each Material value):

| Bar | In `.material` |
| --- | --- |
| `UINavigationBar` | A top app bar of 64 points. The title is at the leading side, unless the app sets `titleAlignment = .center` or a `titleView`. The back button is an arrow without the previous title, which screen readers still read; a `backButtonTitle`, `backBarButtonItem` title or back indicator image that the app sets shows. Icons are 24 points in touch targets of 48. Cancel items (`.cancel`) are the close icon, as in a full-screen dialog, and still read "Cancel" (`showsCancelAsClose`); in toolbars they keep their title. Instead of a blur and a line, the bar turns from clear to surfaceContainer when content scrolls under it. |
| Large titles | The medium flexible app bar: 112 points, or 136 with a subtitle, which collapse to 64 as iOS's do. |
| `UIToolbar` | A docked toolbar of 64 points in surfaceContainer. Items that don't fit at its spacing move closer together. |
| `UITabBar` | A short navigation bar of 64 points above the safe area, with a capsule behind the selected icon, or behind the icon and title where they're side by side. More than five tabs still get the More tab. |
| Badges | 16 points high, or a dot of 6, in error, on tabs and bar button items. |
| `UISearchBar`, `UISearchTextField` | A capsule of 56 points in surfaceContainerHigh. The scope bar looks like the segmented control. |

- `UINavigationBarAppearance`, `UITabBarAppearance` and `UIToolbarAppearance`, `barTintColor`, title attributes and images win
  over the theme. So does a `tintColor` on a bar, an item or anything they're in: icons then have it, and the selected tab's
  capsule is a light shade of it.
- In compact height (a phone held sideways) Material's bars are 48 points high, as high as a touch target, where Material
  itself keeps 64.
- The content's safe area and scroll insets follow the bars' heights when the theme changes.
- The text in bars doesn't follow the text size setting in any theme, as on iOS.

#### Lists in themes

`theme.controls.list` ([UITheme+Lists.swift](Sources/UIKit/Implemented/Theme/UITheme+Lists.swift), which names the source of each
Material value) is for `UITableView`, list layouts (`UICollectionLayoutListConfiguration`) and their cells' configurations:

| Part | In `.material` |
| --- | --- |
| Rows | Self-sizing rows are at least 56 points high, or 72 and 88 with two and three lines. Text is 16 points and secondary text 14, or 11 at the trailing side (`.value1`, `valueCell()`). Template images are onSurfaceVariant. |
| Inset grouped sections | Material's segmented lists: each row is a container with small corners, 2 points from the next, and the section's outer corners are large. Highlighted, selected and dragged rows have large corners all round. |
| Grouped and plain sections | Rows as wide as the list, so without round corners. Grouped ones have the same gaps, and plain ones nothing between them. |
| Separators | None, until the app sets `separatorStyle` or `separatorColor`, or in a list configuration `showsSeparators`, `separatorConfiguration` or `itemSeparatorHandler`. Then the lines take the gaps' place. `separatorInset` applies to them. |
| States | A state layer over highlighted and focused rows, secondaryContainer for selected ones, also in edit mode, and tertiaryContainer for rows being reordered. |
| Headers and footers | Headers are 14 points medium as they're written, not uppercase: primary in grouped lists and onSurfaceVariant in plain ones. Footers are 12 points. |
| Sidebars | A navigation drawer's rows: 14 points medium, in a capsule when selected. |
| Accessories | Material's 24-point icons, with checkboxes for `multiselect`. |
| Swipe actions | Error for destructive actions and secondary for the others, unless `backgroundColor` is set. |

- `rowHeight`, `heightForRowAt`, section heights, `selectedBackgroundView`, background colors, and what the app changes in a content or
  background configuration win. The rest of a configuration takes the theme's values when it's shown, so its properties
  still read as UIKit's. Cells laid out with constraints of the app's are as high as those say.
- Text in `.label` or `.secondaryLabel`, whoever set it, takes the color that goes with a selected or dragged row's background.
- The gaps are between rows, not in them, so a section is higher than its rows together. The positions of `rectForRow(at:)` include them, its heights don't.
- When the theme changes, rows on screen are styled and measured again, and the others as they come.
- SwiftUI's `List` and `Form` take the same rows: inset sections with the theme's corners at their ends, Material's
  segments with their gaps and no lines (a row's `listRowSeparator(.visible)` still draws one), headers in the theme's
  style, and the theme's row height as `defaultMinListRowHeight` unless the app sets one. They follow a change of theme too.
- The section index looks the same in every theme, in the tint. The keyboard's focus ring does too.

#### Alerts, menus, sheets and pickers in themes

`theme.controls` also has `alert`, `actionSheet`, `menu`, `editMenu`, `sheet`, `popover`, `scrim`, `picker`, `calendar`,
`compactDatePicker` and `searchToken`
([UITheme+Overlays.swift](Sources/UIKit/Implemented/Theme/UITheme+Overlays.swift), which names the source of each Material value):

| Part | In `.material` |
| --- | --- |
| `UIAlertController`, `.alert` | A basic dialog, 280 to 560 points wide, with its texts at the leading side. The actions are text buttons in a row at the trailing side, cancel first, or below each other with cancel last where they don't fit. Destructive ones are in error, and the `preferredAction` is bold. Text fields are outlined. |
| `.actionSheet` | A bottom sheet with a drag handle and the actions as rows of 56 points, cancel last. The handle only marks it as a sheet: as on iOS, an action sheet can't be dragged. In regular widths it's a popover. |
| Menus | 112 to 280 points wide in surfaceContainer, with rows of 48. Images are before the titles. So are checkmarks, or after them in a group with images. Lines are between groups, not rows. Submenus still open in place. |
| Edit menus | Android's floating toolbar: 48 points high, without an arrow. |
| Sheets | Large corners at the top and the scrim behind them. The screen behind doesn't shrink. The grabber, which shows only with `prefersGrabberVisible`, is Material's handle. surfaceContainerLow shows where the content has no background. |
| Popovers | surfaceContainer with medium corners and no arrow, 4 points from their source. |
| Calendars | One-letter weekdays, the selected day in primary and an outline around today. The month and year are still picked with wheels, not in Material's grid of years. |
| Compact date pickers | Outlined chips of 32 points, which open a card like Material's date picker. |
| Wheels | Material has none. These are iOS's, with a secondaryContainer band behind the selection. |
| Search tokens | Outlined input chips of 32 points, filled when selected. |

- `preferredCornerRadius`, a popover's `backgroundColor` and `popoverBackgroundViewClass` (which keeps its arrow),
  `tokenBackgroundColor`, and what the app changes in an alert's text fields win over the theme.
- A popover has no arrow even when the app sets `permittedArrowDirections`, as most apps use that to place it. It still goes
  to those sides, and `arrowDirection` says which.
- These follow a change of theme while they're on screen.

#### Motion in themes

`theme.motion` has the springs, durations and choices behind what UIKit moves by itself
([UITheme+Motion.swift](Sources/UIKit/Implemented/Theme/UITheme+Motion.swift) names the source of each Material value).
What the app animates (`UIView.animate`, its own transitions) keeps the app's timing in every theme.

| | `.iOS` | `.material` |
| --- | --- | --- |
| Switches, button corners, segments, the tab indicator | iOS's springs | Material's FastSpatial spring |
| Presses of controls, list rows, tabs, menu and dialog items | Dim, or a gray background | A ripple from the finger, clipped to the part's corners, also for quick taps ([Ripple.swift](Sources/UIKit/Implemented/Controls/Ripple.swift)) |
| Push and pop | The screen slides over the whole width | Android's activity transition: both screens move by 96 points and the upper one fades, mirrored in right-to-left layouts. The swipe from the edge follows the finger in both themes, and Android's back pops. |
| Alerts | Scale and fade | Rise and fade, as Android's dialogs |
| Menus, popovers, date picker cards | Grow from the middle, or fade | Grow from the side at their source, and fade faster |
| Sheets and action sheets | Slide, ease out | Slide, Material's DefaultSpatial spring in and FastEffects out |
| Tabs | No animation | No animation |
| Past a scroll view's edge (`overscroll`) | The content moves and bounces back | The content stretches from the edge, by the distances and spring of Android's `EdgeEffect` |
| After a fling (`fling`) | `decelerationRate` | Android's `OverScroller` curve, unless the app sets `decelerationRate` |

```swift
var theme = UITheme.material
theme.motion.switch = .spring(stiffness: 800, damping: 0.6)
theme.motion.overscroll = .bounce
```

In a theme file an animation is `{ "stiffness": 800, "damping": 0.6 }`, `{ "duration": 0.3, "damping": 0.8 }` or
`{ "duration": 0.3, "curve": [0.2, 0, 0, 1] }`.

- While the content stretches, `contentOffset` stays in range, as scroll positions do on Android, so `scrollViewDidScroll` isn't
  called. Touches and `convert` follow the stretch. Nothing stretches with `bounces = false`.
- A scroll view with a `refreshControl` still moves at the top, which is how the control is shown and pulled.
- The stretch scales all of the content evenly. Android's bends it, more at the edge than far from it; the far side moves
  equally far.
- A ripple's clip has one radius, so on a part with different corners it's rounded by the largest of them.
- During a push or pop, the sides that the screens move away from show the view's `backgroundColor`, where Android extends the pixels at
  the edge.
- With the device's animations removed (`UIAccessibility.isReduceMotionEnabled`), Material's overlays and presses only fade,
  controls change at once, and nothing stretches.
- The full-screen presentation styles and the sliding of bars are the same in every theme.

#### Phone makers' looks

The `UIKitThemes` product has presets after the looks of popular phones' Android versions:

```swift
import UIKitThemes

UITheme.current = .oneUI
UITheme.current = .matchingDevice       // the preset for the phone's maker, otherwise .material
```

| Preset | `matchingDevice` picks it on | Based on |
| --- | --- | --- |
| `.oneUI` | Samsung | The accent in [Samsung's One UI guidelines](https://developer.samsung.com/one-ui/color/system.html), and the greys and text sizes in a community copy of Samsung's androidx resources ([sesl-androidx](https://github.com/tribalfs/sesl-androidx)). |
| `.hyperOS` | Xiaomi, Redmi, POCO | Colors and text sizes of [Miuix](https://github.com/compose-miuix-ui/miuix), a community project. |
| `.colorOS` | OPPO, realme | Colors of [COUI-Kit](https://github.com/ItosEO/COUI-Kit), a community project. Some greys are ours. |
| `.oxygenOS` | OnePlus | `.colorOS`. |
| `.originOS` | vivo, iQOO | vivo's brand blue as listed by [Simple Icons](https://github.com/simple-icons/simple-icons). The rest is ours. |
| `.nothingOS` | Nothing, CMF | Black, white and red as [a design site](https://madegooddesigns.com/nothing-brand-guidelines/) describes the brand. Most greys are ours. |

- **They're our own approximations**, made from public sources and not checked against the phones. They aren't affiliated
  with or endorsed by the manufacturers, whose names only say which look a preset is after, and contain none of their
  fonts, icons or artwork. [Presets.swift](Sources/UIKitThemes/Presets.swift) names the source of each set of values, and says which are ours.
- They cover colors and text sizes. Controls are `.material`'s, with the few measurements the sources have: button corners
  in `.oneUI`, button and text field corners and the switch's size in `.hyperOS`, and the height and padding of buttons in
  `.colorOS` and `.oxygenOS`.
- On Android 12 and later they follow the device's own colors, as `.material` does, so on the same phone they differ
  mostly in text sizes. `.oneUI.withoutDeviceColors()` has the preset's colors on every phone.
- `make apk THEME=oneUI` works with them, as does `THEME=matchingDevice`, if the app links `UIKitThemes`.

#### Choosing the theme at build time

`make apk THEME=material` (also `make run` and `make install`) packages the app with a theme, without changing its code.
`THEME_FILE=mytheme.json` packages one written as JSON, with only the values that differ from its base:

```json
{
  "base": "Material",
  "name": "Brand",
  "colors": {
    "primary": { "light": "#006E1C", "dark": "#7EDB7B" },
    "separator": "#80808080"
  },
  "typography": { "headline": { "size": 18, "weight": "bold" } }
}
```

| Key | Value |
| --- | --- |
| `base` | The name of the theme to start from, as `UITheme.named(_:)` takes it. Without it, the default theme. |
| `name` | The theme's own name. Without it, its base's. |
| `seed` | A brand color, `"#34C759"`, to make Material's colors from, as `.material(seed:)` does. `base` can only be `Material` then. |
| `colors` | By the names in `UITheme.Colors`: `"#RRGGBB"` or `"#RRGGBBAA"` for both appearances, or an object with `light`, `dark` and `elevatedDark` (dark sheets and popovers). An appearance that's left out keeps the base's color, but a new `dark` replaces the base's `elevatedDark` too. |
| `shapes` | The corner radii that controls share: `extraSmall`, `small`, `medium`, `large`, `extraLarge`. |
| `controls` | By the names in `UITheme.Controls` (`button`, `segmentedControl`, `stepper`, `textField`, `switch`, `slider`, `progress`, `activityIndicator`, `pageControl`, `refreshControl`, `navigationBar`, `toolbar`, `tabBar`, `searchBar`, `list`, `glass`, `stateLayer`, `minimumTouchTarget`, `textSelectionOpacity`), an object with the properties that differ: `{ "switch": { "size": [56, 32], "corner": "medium", "onTrack": "tertiary" } }`. Corners are a name from `shapes`, `none`, `full` or a radius. Titles and other text take a `size`, a `weight` or both, as in `typography`. Colors are a name from `colors`, `tint`, `"#RRGGBB"`, an object with `light` and `dark`, or `{ "color": "onSurface", "opacity": 0.38 }`. Where a color goes by state, it's one of these for every state but disabled, or an object with `normal`, `hovered`, `focused`, `pressed` and `disabled`. Lengths are from 0 to 1000, and opacities from 0 to 1. |
| `typography` | By the names of `UIFont.TextStyle` (`largeTitle`, `title1`, `headline`, `body`, …): `size` (up to 1000), `weight` (`ultraLight`, `thin`, `light`, `regular`, `medium`, `semibold`, `bold`, `heavy`, `black`), or both. |

- UIKit reads it (`assets/AndroidKit/theme.json` in the APK) before it makes the app delegate. `UITheme.current` set in code wins.
- An app's own theme can be picked by name if the app registers it by the time it has launched, for instance in
  `didFinishLaunchingWithOptions`.
- Packaging fails if the file isn't JSON. At launch, an unknown key or a bad value is logged as an error that names it
  (`make logs`) and skipped. A file that can't be read as a theme, or has an unknown `base`, is logged and the app uses
  the default theme.
- `JSONDecoder` reads the same format into a `UITheme` (it needs `base` or `seed`), and `THEME_FILE` also takes a whole
  theme encoded with `JSONEncoder`.
- `UITheme.named(_:)` also asks a C function named `androidkit_theme_named`, if the app links one. `UIKitThemes` exports
  it, so UIKit finds the presets without depending on that module. [ThemeFile.swift](Sources/UIKit/Implemented/Theme/ThemeFile.swift)
  documents its signature.

### Controls

The standard controls live in [Sources/UIKit/Implemented/Controls](Sources/UIKit/Implemented/Controls) and
draw themselves to iOS's metrics and system colors, some of them to the theme's (see
[Controls in themes](#controls-in-themes)): `UISwitch`, `UISlider`, `UIStepper`,
`UISegmentedControl`, `UIProgressView`, `UIActivityIndicatorView`, `UIPageControl`, `UIColorWell` and
`UIButton`, both classic (`setTitle(_:for:)`, the system button types' glyphs, edge insets) and configured
(`UIButton.Configuration` with its styles, `configurationUpdateHandler`, `updateConfiguration()`, image
placement, subtitles and activity indicators; per-state titles and images set the classic way still win, as on
iOS, and a configured title wraps, so Auto Layout gives the button the height for its solved width, as it does
multi-line labels). They track touches through `UIControl`'s
`beginTracking`/`continueTracking`/`endTracking`, send their events to `UIAction`s and targets, dim when
disabled, follow `tintColor`, size themselves for Auto Layout and expose iOS's accessibility traits and
values (a stepper exposes its two halves as buttons, a segmented control one element per segment; the close,
info and add button types read as "Close", "More Info" and "Add"). A switch is mirrored right to left, a
momentary segmented control has a `selectedSegmentIndex` only while its actions run, and a sideways drag that
starts on a slider's thumb is kept from an enclosing scroll view's pan.
Shared pieces (per-state values, glyphs, drawing views) are in
[ControlSupport.swift](Sources/UIKit/Implemented/Controls/ControlSupport.swift). HelloUIKit's
[ControlsDemoViewController.swift](Examples/HelloUIKit/Sources/HelloUIKit/ControlsDemoViewController.swift)
shows each of them.

### Limits

- **No Objective-C runtime.** There's no `#selector`, `@objc` or `perform(_:)`. Target-action works with
  closures (`UIAction`, `addAction(_:for:)`, `CADisplayLink(handler:)`), or with targets that adopt
  `SelectorPerforming` (see [Selector.swift](Sources/UIKitFoundationShims/Selector.swift)), which the
  `ObjectiveC` macros write for you (see [ObjectiveC](#objectivec)). `canPerformAction(_:withSender:)`
  returns true for any `SelectorPerforming` responder, without asking its `responds(to:)`. Key-value observing works
  only for what announces its changes: in UIKit, `UIScrollView`'s (and so table, collection and text views')
  `contentOffset` and `contentSize`; `responds(to:)` on a UIKit view knows only cells' `contentView` and the scroll
  view's offset, size and inset (see [Key-value coding and observing](#key-value-coding-and-observing)).
- **Unavailable on Android.** API that has no Android counterpart at all, and could only stop the app, is marked
  `@available(Android, unavailable, message:)`, so using it is a compile error for Android that says why (on Linux,
  where the tests run, it still compiles). `UndoManager.prepare(withInvocationTarget:)` is one: its proxy needs
  Objective-C message forwarding, so register undo with a closure (`registerUndo(withTarget:handler:)`) or a
  `SelectorPerforming` target. Interface Builder code generation leaves out connections to such members, with a
  warning. Generated stubs for impossible API get the attribute from the lists in
  [Tools/UIKitStubGen/Unavailable](Tools/UIKitStubGen/Unavailable).
- **Overrides of `observeValue(forKeyPath:of:change:context:)` are strictly nonisolated.** On iOS, where it's an
  Objective-C method, a main-actor class's override may use the class's own `@MainActor` members in Swift 5 and gets
  only warnings in Swift 6. Here it's a Swift method, so that's an error: wrap the body in `MainActor.assumeIsolated`.
- **No storyboard or nib files.** Storyboards are registered in code (see [App controllers](#app-controllers)); a
  missing storyboard, scene or segue stops the app with iOS's exception message. `nibName` is kept but no nib is
  loaded: view controllers build their views in code (`loadView()` / `viewDidLoad()`), and
  `UINib.instantiate(withOwner:options:)` returns no objects and `Bundle.loadNibNamed(_:owner:options:)` nil, each
  logging a warning.
- **Accessibility gaps.** `accessibilityLanguage` isn't passed on, there's no `RangeInfo` (sliders read a
  percentage), a grid's column count comes from its visible cells, rotors are only custom actions, there's no text
  navigation by character or word, `accessibilityTextualContext`, `accessibilityContainerType` or
  `accessibilityUserInputLabels`, and all assistive services share one focus (so `focusedElement(using:)` is the
  screen reader's for any of them). Android has no setting for reduce transparency, shake to undo, on/off switch
  labels, button shapes or hearing devices, so they're reported off (video autoplay on);
  `accessibilityIgnoresInvertColors` is stored but Android inverts everything. Some status settings are hidden on
  some devices and read as off. Settings are re-read when the app comes back, regains window focus, its
  configuration changes or an accessibility service starts or stops, not the moment they change. Pausing and
  resuming assistive technology does nothing. `accessibilityDragSourceDescriptors` and
  `accessibilityDropPointDescriptors` are kept but not offered to TalkBack. `adb shell input` events skip
  TalkBack's touch exploration; drive it with `adb emu event mouse` instead.
- **Typed notification messages.** A message posted in typed form (`post(_:subject:)`) reaches only typed
  observers, not classic ones. Android's Foundation traps when it delivers a typed message to a catch-all classic
  observer (`addObserver(forName: nil, ...)`), so don't combine the two; and an observer registered by message type
  alone (`for: X.self`) hears UIKit's notifications only once the app has named some message identifier
  (`.keyboardWillShow`), which starts the bridge.
- **Keyboard focus gaps.** Only views and focus guides are traversed (a custom `UIFocusItem` that isn't a view can
  be focused programmatically but arrows don't find it), a path halo uses the path's bounds, `UIFocusMovementHint`s
  are never sent (no touch surface moves focus), and there's no focus sound.
- **Text input gaps.** The input method gets no cursor anchor info (`requestCursorUpdates`), so floating and
  handwriting keyboards don't know where the caret is; extracted-text monitoring and `takeSnapshot` aren't
  supported; rich content (images, stickers) from the keyboard isn't accepted; and `enablesReturnKeyAutomatically`,
  `keyboardAppearance`, `smartQuotesType` and the other traits Android has no counterpart for are ignored.
  `numbersAndPunctuation` and `webSearch` keyboards are the ordinary text keyboard (`webSearch` as a URL). Android
  has no digits-only keyboard: Gboard's number pad also has a minus, comma, period and space key, and UIKit doesn't
  filter what they type. Without the Java bridge (`hasCode="false"`) the input method sends key events only, and
  text committed without key codes is read from private framework fields, which a later Android release may change
  or block. An edit whose range splits an emoji's cluster (between an emoji and its skin-tone modifier) removes the
  whole cluster, as Foundation's attributed strings do on Linux and Android.
- **TextKit 2 gaps.** Layout is synchronous (`layoutQueue` is nil) and horizontal, left to right; the container's
  exclusion paths and line limit are ignored. `usesHyphenation`, `usesFontLeading`,
  `resolvesNaturalAlignmentWithBaseWritingDirection`, `limitsLayoutForSuspiciousContents` and
  `rotatesCoordinateSystemForLayoutOrientation` are stored without effect, `confined` changes nothing with one
  container, and the delegate isn't asked `shouldBreakLineBefore`. A custom `NSTextContentManager` subclass's
  `location(_:offsetBy:)` and `offset(from:to:)` can't be reached (Swift calls the protocol's default through the
  base class), so location math works with `NSTextContentStorage` and its subclasses only. Foundation on Android
  marks `.byWords` and `.bySentences` unavailable: pass `NSString.EnumerationOptions(rawValue: 3)` or `(rawValue:
  4)` to `enumerateSubstrings(from:options:using:)`. A text view on TextKit 2 lays out all its text after an edit
  (its scrollable height needs every line), and tables and text blocks aren't laid out. TextKit 2 objects don't
  decode from archives (`init(coder:)` returns nil).
- **Text services gaps.** Android has no grammar checker (`requestGrammarChecking` finds nothing) or completion
  dictionary (`completions` are learned words and the spell checker's suggestions). Writing Tools
  (`UIWritingToolsCoordinator.isWritingToolsAvailable` is false), Scribble (it never begins), keyboard extensions,
  dictation phrases, the shortcuts bar (`inputAssistantItem` is kept but not shown), password rules, and the system
  dictionary (`dictionaryHasDefinition` is false) aren't available. Formatting lists are typed as text and
  indentation as tabs, formatting styles show their key, as `LocalizedStringResource` has no text here, and the
  font picker ignores language filters.
- **Text view and field gaps.** There are no text replacement suggestions in the edit menu, a non-editable `UITextView` can't be selected, the edit menu doesn't
  follow text that scrolls (it's placed again after the keyboard moves), layout jumps rather than animating with
  the keyboard, and text is laid out left to right only. `textFieldDidEndEditing(_:reason:)` and
  `textFieldDidEndEditing(_:)` are both called.
- **TextKit 1 gaps.** `UITextView()` is on TextKit 1 (`textLayoutManager` is nil) unless you ask for TextKit 2,
  with one selection (`selectedRanges` holds one range). Layout is always contiguous and redone in full after a
  change; there's no hyphenation (`hyphenationFactor` is kept) and no vertical text. Text blocks nest one level
  deep, tables split their width evenly unless columns have widths, and collapsed borders aren't merged.
  `NSTextList.includesTextListMarkers` is false: markers are drawn in the indent, not part of the text. View
  provider classes registered with `registerViewProviderClass(_:forFileType:)` can't be made without the
  Objective-C runtime, so `viewProvider(for:location:textContainer:)` returns nil (with a warning) unless a
  subclass overrides it, and an attachment used more than once hosts its view at its first use. Data detectors find
  web links, email addresses and phone numbers only. A delegate's `primaryActionFor` returning nil can't be told
  apart from not implementing it, so the default action (or `shouldInteractWith`) follows. `fileWrapper(from:)`
  throws (RTFD needs file wrappers) and `data(from:)` writes plain text, HTML and RTF. `init(data:options:documentAttributes:)`
  (and `init(url:...)`) read plain text and HTML, the HTML the way `UIMarkupTextPrintFormatter` does (block and
  inline formatting, lists and entities, in the system font; no CSS, images, tables or link targets), and throw
  `CocoaError(.featureUnsupported)` for RTF and RTFD.
- **The clipboard holds text and URLs.** Images and other data stay in the app. `localOnly` has no effect, and
  `setItemProviders` keeps only what a provider gives right away (registered objects, and data its loaders hand
  back before returning), not representations that load later. Android lets only the focused app read the
  clipboard, and from Android 12 shows a toast when an app reads another app's copy.
- **Control gaps.** The color picker has no eyedropper and no extended-range colors (`supportsEyedropper` and
  `maximumLinearExposure` are kept). The glass button styles are drawn as plain capsules in the iOS theme, a slider's tick titles
  aren't drawn (ticks are dots on the track), and `UIProgressView.observedProgress` is polled every 0.1 s instead
  of observed. `UIRefreshControl` draws its own spinner rather than a `UIActivityIndicatorView`.
- **Few system symbols.** `UIImage(systemName:)` knows the symbols in
  [UIImage+Symbols.swift](Sources/UIKit/Implemented/Graphics/UIImage+Symbols.swift), drawn in one color
  (hierarchical, palette and multicolor configurations are kept but not drawn), without variable values; an image
  view's symbol effects move the whole image (see [Symbols](#symbols)); other names return nil and log a warning, so menus and bars show only the images they find.
  The layout-direction names (`chevron.forward`, `chevron.backward`) are drawn as in a left-to-right layout,
  without mirroring in a right-to-left one.
- **Interaction gaps.** Menus have no blur, only a solid panel. Pointer styles and accessories are kept but the
  pointer's icon isn't changed (Android's pointer icons need Java), and the pointer is never locked
  (`UIPointerLockState.isLocked` is false). Presses don't reach gesture recognizers (so a recognizer's
  `ignore(_:for:)` for a press does nothing), and there's no main menu bar
  (its key commands work and are listed while Ctrl is held). 3D Touch peeks (`registerForPreviewing`) show as
  context menus on a long press, and `UIPreviewInteraction` never begins. Context menu previews don't support drag
  and drop. A bar button item's menu actions get the item's button as their sender.
- **System gaps.** A URL or shortcut reaches a running app only when the manifest's activity is `UIKitActivity`
  with `launchMode="singleTask"` (plain NativeActivity drops `onNewIntent`, and the default launch mode starts a
  second activity instead). Remote notifications need a push service (`RemotePush.provider`). Alternate icons, extra scenes and HEIF encoding aren't supported,
  the badge number and shortcut icons aren't shown, symbol effects animate only on image views, and battery and orientation
  changes are polled rather than pushed. `canOpenURL` sees only what the manifest's `<queries>` names.
- **Dark mode reaches what resolves dynamic colors.** Views re-resolve their background color and redraw when the
  appearance changes; a color already turned into a `CGColor` (a layer's border, a bar's fixed background, a list
  content image's stroke, an alert button's highlight) stays as it was until the view sets it again in
  `traitCollectionDidChange(_:)`.
- **`Timer` and `RunLoop` don't run.** The main thread runs Android's looper, not a `RunLoop`, so a closure timer
  (`Timer.scheduledTimer(withTimeInterval:repeats:block:)`, or one added to `RunLoop.main`) never fires there. Use
  `DispatchQueue` / `DispatchSourceTimer` or `CADisplayLink` instead. Target-selector timers made on the main thread
  with `ObjectiveC` do fire (see [ObjectiveC](#objectivec)).
- **Drag and drop gaps.** Drags stay in the app: nothing goes to or comes from other apps, so
  `isRestrictedToDraggingApplication` changes nothing. A move the source doesn't allow becomes a copy. Text lifts
  after 0.3 s, `UIDragInteraction.isEnabledByDefault` is true, as on an iPad (an iPhone starts disabled), so lists'
  `dragInteractionEnabled` starts on. Band selection only follows a mouse (or other indirect pointer), as on iOS.
- **Scroll view gaps.** There's no status-bar tap to scroll to top, `keyboardDismissMode` is stored but unused, and
  `delaysTouchesEnded` isn't implemented yet. Scroll edge effects are drawn only for an edge that has a
  `UIScrollEdgeElementContainerInteraction` (a fade, or a band for `.hard`), as there are no system bars that draw
  their own. `contentAlignmentPoint` and the `transfers…ScrollingToParent` flags are stored but don't change
  scrolling, and `directionalPressGestureRecognizer` never fires.
- **List gaps.** Table row animations other than a fade (`.left`, `.top` and the rest fade too, while other rows
  slide), compositional layouts in right-to-left languages and constraints to a list cell's `separatorLayoutGuide`
  aren't implemented. Nib registrations register the class (there are no nibs), starting a second interactive
  layout transition cancels the first rather than throwing, and the reference data sources trap on identifiers that
  aren't `Hashable`. `contentHuggingElements` is stored but doesn't change the layout. The section index doesn't
  magnify or show a search glyph. A row swiped in an
  inset-grouped list is kept inside its section by covering the margins in the list's background color (lists with
  a background view or a see-through background show the row crossing them), and an inset-grouped table's first
  separator is drawn by its second row. With `separatorInsetReference = .fromAutomaticInsets`, the automatic
  insets are the content view's layout margins (16 pt on each side), not the readable width that
  `cellLayoutMarginsFollowReadableWidth` asks for on wide screens, and the built-in labels don't move with a
  larger `separatorInset` as they do on iOS. A collection view laid out before it had a size (Android lays views
  out at zero size before their real one) invalidates its layout once it has one, even if
  `shouldInvalidateLayout(forBoundsChange:)` says no, so a caching layout doesn't keep zero-size elements; iOS
  doesn't. Cell, header-footer and reusable-view subclasses must override every
  designated initializer of their superclass (`init(style:reuseIdentifier:)` or `init(reuseIdentifier:)`, or
  `init(frame:)`, plus `init(coder:)`) or declare none, so they inherit the `required` initializer registration
  uses. A subclass with only its own designated initializers doesn't compile.
- **Picker and search gaps.** Picker wheels approximate the cylinder with scaling (no 3D perspective) and give no
  haptics. A compact date picker's pop-up is an overlay card in the window, not a real popover, and the inline
  date-and-time picker's time has no keyboard entry. Built-in strings ("Today" in the date-and-time wheels and for
  TalkBack, "Time", "Cancel", "Search", "hours", "min", the wheels' TalkBack names) are English. The search bar and
  a compact date picker's buttons aren't mirrored for right-to-left layouts. Search tokens aren't characters in the
  text: text positions ignore them, `positionOfTokenAtIndex` gives the start of the text, and `textualRange` is all
  of the text. `searchSuggestions` show as a card under the field rather than a menu.
- **Navigation gaps.** A content view's safe area makes room for the fully expanded bar, so it doesn't shrink as a
  large title collapses. Symbol effects (bar button items keep them without animating), `navigationBarMinimization` (stored) and a search controller's scope bar aren't implemented.
  The search controller isn't presented modally, only shown in place, and setting its search bar's `text` in code
  doesn't call the results updater. The edge swipe starts within 44 points of the edge rather than at it, since
  Android's gesture navigation takes the outer edge. Right to left only mirrors the bars: screens still slide in
  from the right, and the edge swipe still starts at the left edge. `init(navigationBarClass:toolbarClass:)` makes
  the custom bars with `init(coder:)` (the only initializer a class value can call), so a subclass whose
  `init(coder:)` traps can't be used there.
- **Container gaps.** Bar backgrounds use a translucent color instead of a blur. `.pageCurl` page view controllers
  slide rather than curl. The More list can't be edited (`customizableViewControllers` is ignored), there's no
  sidebar (`UITabBarController.Sidebar.isAvailable` is false) or tab bar minimizing, and `UITab` view controller
  providers run as soon as the tabs are set rather than when each tab first shows. Split view controllers have no
  interactive column resizing, and `isDoubleSided` is ignored.
- **Appearance proxy gaps.** Recording a setter takes a call in the setter, as there's no Objective-C runtime to
  forward it, so a proxy ignores the appearance properties an app declares in its own subclasses (inherited UIKit
  properties work there), changes made in place to an object read from a proxy, and, apart from `tintColor`, text
  field and text view `font`, `textColor` and `keyboardAppearance`, and `sectionHeaderTopPadding`, properties
  UIKit doesn't mark. A subclass's proxy is made by running its `init(frame:)` (for a bar item, `init(coder:)`),
  so that initializer's side effects happen once more, and a subclass that has neither it nor an inherited one
  stops with Swift's "unimplemented initializer" message. That initializer can use its own class's proxies after
  `super.init`, but not from a `static let` it reads, which would wait for itself. When the light style comes back,
  a view whose dark proxy applied takes the general proxy's value at once; iOS leaves the dark one until the view
  enters a window again. Values are applied when a view enters a window, not when
  it moves between containers within one. Views inside UIKit's own controls keep the colors the control gives them.
  Bar items' vertical background adjustments are stored but not drawn.
- **Presentation gaps.** Sheets, alerts and popovers have no blur (`backgroundEffect` is stored), there's no live
  `UIViewPropertyAnimator` interruption (`interruptibleAnimator(using:)` isn't asked for), no partial curl (it
  covers vertically), flip horizontal is a flat squeeze rather than a 3D turn, and zoom transitions
  (`preferredTransition = .zoom`) apply to presentations, not navigation pushes. Interactive transitions scrub
  `UIView` animations only, not ones added straight to layers. `transitionCoordinator` is nil during the built-in
  navigation slide and in `viewWillAppear(_:)` of a custom navigation transition. The status bar's content color
  follows the top controller's `preferredStatusBarStyle` (through `childForStatusBarStyle`, updated by
  `setNeedsStatusBarAppearanceUpdate()`), its interface style by default, and turns light under a full-height
  sheet; `preferredStatusBarUpdateAnimation` is Android's own. Hiding the status bar can leave the safe area's top
  in place (the display cutout keeps it), and immersive mode shrinks the bottom safe area.
  `viewRespectsSystemMinimumLayoutMargins` is stored but doesn't widen `layoutMargins`.
- **View and window gaps.** `UIPencilInteraction` and its squeeze, tap and hover pose never fire
  (`prefersPencilOnlyDrawing` is false and the preferred actions `.ignore`), and `UIHingeInteraction` never fires:
  as on an iPhone without a Pencil or a hinge. `reservedRegions` is empty. `UIAction.captureTextFromCamera` is a
  disabled action and `canPerformAction` declines it. A pattern color fills with its image's average color. HDR
  colors (`init(…linearExposure:)`, `applyingContentHeadroom`) and `withProminence` keep their values but draw as
  SDR. `UIBackgroundExtensionView` extends its content's background color, not a mirrored, blurred copy.
  `CIImage(image:)` and `CIColor(color:)` keep only their source (there's no Core Image to filter them).
  `UIGraphicsImageRenderer.jpegData` is empty where no JPEG encoder is available (`pngData` always works).
  Motion effects and shakes read the accelerometer only while
  the app is active and a view in a window has a motion effect or a window is key. `UIColor.tintColor` resolves to
  the system blue rather than the view's (possibly dimmed) tint.
- **Services iOS has and Android doesn't.** These behave as on an iOS device without the feature:
  `UICloudSharingController` tells its delegate `failedToSaveShareWithError` (CloudKit's not-authenticated error)
  and dismisses; `UIVideoEditorController.canEditVideo(atPath:)` is false and a presented editor fails with
  `NSFeatureUnsupportedError`; scene activation requests fail with `multipleScenesNotSupported`, scene accessories
  and activation interactions are never available, and `UIEventAttribution`, conversation contexts and window scene
  placements are kept but go nowhere. `UIDevice.playInputClick()` plays Android's click.
- **Android's share sheet doesn't say what was picked.** After "More...", `completed` reports whether the share
  sheet was shown and the activity type is nil. `excludedActivityTypes` applies to the built-in activities only.
- **Documents and media gaps.** Picked and opened documents are copies, so writes don't reach the original. Exporting
  reports the saved file's `content://` URL, the only handle Android gives, whose last path component needn't be the
  file's name. The
  document browser works on the app's Documents folder. `UIManagedDocument` can't open (there's no Core Data; it
  fails with `CocoaError.featureUnsupported`). The image picker has no editing UI (`editedImage` is the original),
  and `takePicture()` and video capture controls do nothing, since the camera app runs the capture.
- **Printing gaps.** There's no printer picker or direct printing: `UIPrinterPickerController` doesn't present,
  `UIPrinter.contactPrinter` reports false and `print(to:)` fails with `.notAvailable`; `UIPrintServiceExtension`
  offers no printers. With several `printingItems` only the first PDF prints (images print one per page). PDFs have no shadows, a gradient's alpha is dropped, and clear blending
  is skipped.
- **Notification and web view gaps.** `UILocalNotification`'s actions, categories' buttons, badges, region triggers
  and custom sounds aren't shown (the default sound plays for any `soundName`); `UNUserNotificationCenter` shows
  categories' actions (see [UserNotifications](#usernotifications)). `UIScene.ConnectionOptions.notificationResponse`
  is always nil: the response that launched the app goes to the notification center's delegate. A web view always draws above UIKit's views,
  and `stringByEvaluatingJavaScript(from:)` returns nil (the script runs asynchronously).
- **SVG color glyphs aren't supported.** COLR and bitmap (CBDT, sbix) color fonts are.
- **State restoration is UIKit's own.** It's saved when the app goes to the background, not in the activity's saved
  instance state, and view controllers aren't re-created from restoration classes: the app builds them as usual and
  they decode their state.
- **The keyboard comes back after a rotation, a return from the background and an activity recreation** while a
  text input is first responder, even if the user had hidden it with the back gesture or the input method's own
  button, since native code isn't told why it went away.
- **Drawing gaps.** Layers and contexts draw 8-bit RGBA: `CALayer.contentsFormat` is kept but doesn't change the
  backing store. A `CGLayer` takes its scale from the reference context's current transform (at least 1) when it's
  made, rather than from the device, and ignores `auxiliaryInfo`, as iOS does.
- **Animation gaps.** Curl transitions are drawn as flips. Vibrancy only fades the content view, and the blur is an
  approximation (without blit support on the surface, Vulkan shows a frosted tint instead). UIKit Dynamics
  collisions are approximate (contacts along normals, little torque), and there's no collection-view dynamic
  animator. `UIDynamicAnimator` is `@MainActor`. The `.layoutSubviews` animation option lays out every window.
  Stopping a property animator at `.start` restores layer values, not UIView-only state. Touches hit animating
  views where their model puts them, not where they're drawn (`isManualHitTestingEnabled` is stored but unused),
  and `UIUpdateLink` ignores `requiresContinuousUpdates`. `UIGlassEffect` has no refraction, and its rim is an even
  hairline rather than a highlight that moves with the light; glass views in a `UIGlassContainerEffect` don't merge,
  and layers draw circular corners whatever their `cornerCurve`. Shape layers with animated paths or strokes and gradients
  with animated colors are drawn again on the CPU every frame. A layer's `duration`, `repeatCount` and
  `autoreverses` are ignored (its `beginTime`, `speed` and `timeOffset` work).
- **Custom `NSObject` attribute values.** Foundation on Linux and Android keeps attributed-string attributes in
  CoreFoundation dictionaries, and `CFEqual` can halt on a Swift `NSObject` subclass whose first stored word has
  bits 8–17 clear. UIKit's value classes start with `private let _cfHeader = _cfSwiftObjectHeader` for this.
  App-defined `NSObject` subclasses used as attribute values need the same (see `_cfSwiftObjectHeader` in
  [Unimplemented.swift](Sources/UIKit/Implemented/Unimplemented.swift)).

## Other frameworks

These modules build for Android and Linux like the rest of the package. OSLog, CryptoKit, Combine,
ObjectiveC, CommonCrypto, zlib, Compression, OpenGLES, Security, LocalAuthentication, CoreLocation, UserNotifications, Core Media, Contacts, EventKit,
Intents, CoreSpotlight, CoreData and the system frameworks other than DeclaredAgeRange and Accessibility don't depend on UIKit
(Core Image needs only Core Graphics). CoreLocation, UserNotifications, Contacts, EventKit, Network and CoreTelephony
depend on UIKitPlatform, for their platform services and the platform that provides them, and with it on the
Compositor and Rasterizer targets, so they bring those into an app that uses no UIKit. SwiftUI, MapKit, WebKit, GLKit,
SafariServices, AVFoundation, AVKit, Photos, PhotosUI, PassKit, MessageUI, StoreKit, ContactsUI, EventKitUI,
Messages, UserNotificationsUI, DeclaredAgeRange and Accessibility are built on UIKit, as their types are views, view
controllers or take UIKit's types, and AppIntents and WidgetKit on SwiftUI (DeclaredAgeRange too, for its
environment actions; WidgetKit also on AppIntents, for widgets configured with an App Intent). The frameworks that need Android's Java
APIs call AndroidKit's Java helpers through JNI. Like UIKit, they keep iOS's names and signatures so code that
imports them compiles unchanged, with the exceptions listed under each module's limits.

### Imports and re-exports

Each module re-exports what its iOS counterpart does (checked against the iOS SDK's module maps and Swift
interfaces), so a file that imports only one framework sees the same names as on iOS:

| `import` | Also brings |
| --- | --- |
| `UIKit` | Foundation, FoundationNetworking, CoreGraphics, QuartzCore, Security, Combine, Observation, CoreLocation, UserNotifications, Core Image, CoreText, DeveloperToolsSupport (`Preview`, `PreviewTrait`, `ColorResource`, `ImageResource`) and UIKitFoundationShims |
| `SwiftUI`, `MapKit`, `WebKit`, `SafariServices`, `PassKit`, `MessageUI`, `StoreKit`, `Messages`, `AVKit`, `PhotosUI`, `ContactsUI`, `EventKitUI`, `UserNotificationsUI` | UIKit and all it brings; also AVKit AVFoundation, PhotosUI Photos, ContactsUI Contacts, EventKitUI EventKit, UserNotificationsUI UserNotifications, MapKit CoreLocation, and PassKit Contacts |
| `CoreLocation`, `UserNotifications`, `Contacts`, `EventKit`, `CoreMedia`, `CoreImage`, `QuartzCore`, `CoreTelephony`, `DeviceCheck`, `AppTrackingTransparency`, `AdSupport`, `MetricKit`, `Accessibility`, `AppIntents`, `Intents`, `WidgetKit`, `CoreSpotlight`, `LinkPresentation`, `CoreData`, `Symbols` | Foundation, FoundationNetworking and UIKitFoundationShims; also EventKit, CoreMedia, CoreImage, Accessibility, Intents and LinkPresentation Core Graphics, EventKit and Intents CoreLocation, CoreSpotlight UniformTypeIdentifiers, and MetricKit `os` |
| `AVFoundation`, `Photos` | Foundation, FoundationNetworking, UIKitFoundationShims, Core Media, Core Graphics, QuartzCore and UniformTypeIdentifiers; also Photos AVFoundation and CoreLocation |
| `UniformTypeIdentifiers` | Foundation and FoundationNetworking |
| `LocalAuthentication` | Foundation |
| `GLKit` | Foundation, Core Graphics, UIKit and all it brings, and OpenGLES |
| `OpenGLES` | Foundation; on Android also the EGL and OpenGL ES 3.0 C calls and constants |
| `OSLog`, `os`, `os.log` | Foundation; `os` and `os.log` also OSLog and the C library (see [OSLog and os](#oslog-and-os)) |
| `CoreGraphics` | Foundation |
| `CoreText` | CoreGraphics, and through it Foundation |

As on iOS, `Network`, `Security`, `Combine`, `CryptoKit` and `DeclaredAgeRange` bring no Foundation,
and neither `UIKit` nor `SwiftUI` brings `Logger` or `os_log`: a file that uses them imports `OSLog` or `os`, or its
module has an `@_exported import OSLog` in some file, which Swift applies to the whole module, here as on iOS.

Android's Foundation keeps `URLSession`, `URLRequest`, `HTTPURLResponse` and the rest of the URL loading system in
FoundationNetworking, which the modules above re-export where iOS's would bring Foundation. UIKitFoundationShims
holds what Android's Foundation lacks and iOS's has (`String(localized:)`, `LocalizedStringResource`, `Selector`,
key-value coding and observing, `NSItemProvider`, `UndoManager`, `NotificationCenter.notifications(named:object:)`,
`Thread.main`, `ProcessInfo.isiOSAppOnMac` and `isMacCatalystApp`, `NSUserActivity` with
`NSUserActivityTypeBrowsingWeb`, the `#bundle` macro, `NSLocale.countryCode`, and
`AutoreleasingUnsafeMutablePointer`, which the standard library has only with the Objective-C runtime; `&value`
doesn't convert to it, so pass nil or wrap an `UnsafeMutablePointer`).

Swift Testing declares cross-import overlays (`_Testing_CoreGraphics`, `_Testing_UIKit`, `_Testing_CoreImage`) that
only Apple's toolchains have, so a test file that imported `Testing` beside a plain `import UIKit` used to fail with
"no such module '_Testing_CoreGraphics'". `CoreGraphics`, `UIKit` and `CoreImage` depend on empty modules with those
names (`Sources/_Testing_*`), so that file builds; it gets none of the attachment support Apple's overlays add.
`ReexportTests` has a file per framework that imports only it and uses Foundation's names.

**Limits:**

- **`import Foundation` alone has no URL loading.** A file that imports only Foundation needs
  `import FoundationNetworking` for `URLSession` and `URLRequest`, or one `@_exported import FoundationNetworking` in
  a file of its module. AndroidKit can't make Android's Foundation re-export it. The same goes for `XMLParser`
  (FoundationXML), which no module here re-exports.
- **`import Foundation` alone brings less than on iOS.** iOS code that imports only Foundation, or a module that
  re-exports it, can still use the C library (Darwin: `uname`, `dlopen`), Core Foundation's constants
  (`kCFBundleVersionKey`), Combine's `ObservableObject` and `@Published`, and Observation's `@Observable`. Here they
  are in modules of their own: `Android`, `CoreGraphics`, `Combine` and `Observation`, beside `FoundationNetworking`
  and `UIKitFoundationShims` (`NSUserActivity`, `NotificationCenter.notifications(named:)`). Rather than add imports
  to every file, a package can import them into all of a target's files (see
  [Importing a module into a whole target](#importing-a-module-into-a-whole-target)), if the target depends on
  `UIKit` (which builds them all).
- **`NotificationCenter.notifications(named:object:)` observes from the moment it's called.** As on iOS, the
  observation starts when the sequence is made and buffers until it's iterated; the iterators of one sequence share
  its buffer, and the observation ends when the sequence and its iterators are released. A cancelled iteration ends
  with `nil`.
- **`UIKit` doesn't bring Accessibility, and LinkPresentation doesn't bring UIKit,** as they do on iOS: those
  modules sit on the other side of UIKit here (Accessibility depends on UIKit, and UIKit on LinkPresentation), and
  a module can't re-export one that depends on it.
- **Core Text has no `CGFont` calls.** `import UIKit` brings `CoreText` as on iOS, with its fonts, glyphs, lines,
  runs and frames (see [CoreText and text layers](#coretext-and-text-layers)), but not the calls that take or give a
  `CGFont`.
- **Some imports bring more than on iOS.** `import CoreGraphics` brings all of Foundation (and so does `import CoreText`, through it), `import os` brings
  Foundation, and `SwiftUI` and `UIKit` bring Combine's `AnyCancellable` and the rest of Combine. Code that compiles on
  iOS compiles here; code written here may need an extra import on iOS.
- **The cost.** Every module above that brings FoundationNetworking links it (on Android
  `libFoundationNetworking.so`, about 16 MB uncompressed per ABI). UIKit and Combine already did. `OSLog` and `os`
  don't, as packages that check `canImport(os)` (swift-syntax, swift-java) then import them.

### Importing a module into a whole target

A module that only the Android build needs (`ObjectiveC`, or `FoundationNetworking` and `Combine` in files
that import only Foundation) can be imported into every file of a target, instead of with an `import` in each file
under `#if canImport(...)`. The Swift frontend's `-import-module` flag does that. Declare the dependency as before
and add the flag to the target's `swiftSettings`, for Android only:

```swift
.target(
    name: "MyApp",
    dependencies: [
        .product(name: "UIKit", package: "AndroidKit", condition: .when(platforms: [.android])),
        .product(name: "ObjectiveC", package: "AndroidKit", condition: .when(platforms: [.android])),
    ],
    swiftSettings: [
        .unsafeFlags(["-Xfrontend", "-import-module", "-Xfrontend", "ObjectiveC"], .when(platforms: [.android])),
    ]
),
```

Each file then sees the module as if it began with `import ObjectiveC`: its types, functions and macros
(`#Selector`, `@SelectorTarget`) resolve, and the iOS build, which doesn't get the flag, doesn't see it. Repeat the
pair of `-Xfrontend` flags for each module. The flag doesn't add the dependency: a module the target doesn't depend
on, directly or through a product that builds it, fails with "no such module". [ObjCMigrate](#migrating-objective-c-code)'s
`--no-imports` leaves out the `import ObjectiveC` it would otherwise add to each file.

SwiftPM accepts `unsafeFlags` in the root package and in packages it depends on by path, branch or revision, and
refuses a package it depends on by version that has them ("contains unsafe build flags"). Put the flags in the
app's own manifest.

### Bundle and resources

With `PACKAGING=gradle`, an app's iOS resources go into `Bundle.main`, so `NSLocalizedString`,
`String(localized:)`, `Bundle.main.url(forResource:withExtension:)`, `path(forResource:ofType:)`, `infoDictionary`,
`bundleIdentifier`, `preferredLocalizations`, and `UIImage(named:)`, `UIColor(named:)` and `NSDataAsset` work as
on iOS. `RESOURCES` lists files and folders (separated by spaces), searched the way Xcode copies them:

- `*.lproj` folders hold localized files. `.strings` tables of the same name and language are merged, and
  `.stringsdict` entries are added to their table.
- `*.xcassets` asset catalogs go to `assets/<name>.xcassets`, where UIKit reads images, colors and data assets.
  As in the catalog Xcode compiles, a group folder adds nothing to its assets' names (`Icons/star.imageset` is
  `UIImage(named: "star")`), so it's left out of the packed path; a folder with Provides Namespace keeps its
  name (`UIImage(named: "Flags/us")`).
- `*.bundle` folders, and SwiftPM's `*.resources` bundles (see the limits), are copied whole. Other files, in any other folder, go to the bundle's top level.
- `INFO_PLIST` becomes the bundle's `Info.plist`, with `$(PRODUCT_BUNDLE_IDENTIFIER)`, `$(MARKETING_VERSION)`,
  `$(CURRENT_PROJECT_VERSION)`, `$(PRODUCT_NAME)`, `$(EXECUTABLE_NAME)`, `$(DEVELOPMENT_LANGUAGE)` and
  `$(PRODUCT_BUNDLE_PACKAGE_TYPE)` filled in from the manifest. The version comes from the manifest, except a
  dotted `CFBundleVersion` (`27.1.0.0`) the Info.plist gives, which Android's integer `versionCode` can't express.

[Tools/BundlePacker](Tools/BundlePacker) writes the files under `assets/AndroidKit/Bundle` with an index. When the
activity is created, before the app's code runs, AndroidKit copies them once (again only when the APK changes) into
`files/AndroidKit/Bundle` and lays out `Bundle.main` there
([MainBundle.swift](Sources/UIKitPlatform/MainBundle.swift)). `Bundle(for:)` gives `Bundle.main` too, as
the app is one library.

**Limits:**

- Foundation on Android has one preferred language (always English with the SDK's own `libFoundationEssentials.so`;
  see [Packaging](#packaging)), so the bundle holds one localization: the best match for the
  device's languages (or the app's own language setting), filled in from its fallbacks (`fr-CA` from `fr`,
  `zh-HK` from `zh-Hant`), then the development region, then `Base`. `localizations`, `preferredLocalizations`
  and `developmentLocalization` all report it. A language change takes effect at the next launch. The other
  localizations' folders are inside that one's, so `path(forResource: "fr", ofType: "lproj")`, a `Bundle` made
  from it, and `inDirectory: "fr.lproj"` (or `"Base.lproj"`) lookups still find them, unfilled; but
  `forLocalization:` lookups for them find nothing, since Foundation doesn't count them as localizations.
- `Locale.current` (and so `Calendar.current`, `DateFormatter`, `NumberFormatter` and the format styles by default)
  is the device's language and region only in an APK that packages the `libFoundationEssentials.so` that
  `make foundation` rebuilds (see [Packaging](#packaging)); with the SDK's own library it's the bundle's language
  with the region `001` (World), such as `en_001`: metric, weeks from Monday and the day first in dates
  (`Sun, 27 Dec`). It's read once, at its first use, so a language or region change takes effect at the next
  launch, and it's the device's language, not a per-app language Android 13 lets the user pick. It has none of the
  user's own overrides iOS keeps beside the region (first weekday, measurement system, temperature unit, 12- or
  24-hour time, number and date formats), as Android has none.
- Foundation on Android gives `nil` from `Bundle.main.object(forInfoDictionaryKey:)` for every key, though
  `infoDictionary` holds them all. AndroidKit reads Info.plist values (`UIAppFonts`, `CFBundleName`,
  `CFBundleDevelopmentRegion`) through `MainBundle.infoValue(_:in:)`, which falls back to `infoDictionary` and then
  the bundle's `Info.plist` file; an app's own `object(forInfoDictionaryKey:)` calls should read
  `infoDictionary?[key]` instead.
- A file the bundle's index lists but the APK lacks (packaged another way) is left out of `Bundle.main`, with a
  warning in logcat.
- Foundation on Android crashes on a `.stringsdict` lookup, so a `.stringsdict` entry is packed as its `other` form
  in the `.strings` table (what `NSLocalizedString` returns), with its rules beside it in
  `<Table>.androidkit-plurals`. Formatting that `other` form picks each number's form with the CLDR plural rules
  of the table's language (and `zero` for 0 when the entry has it, as on iOS), through
  `String.localizedStringWithFormat`, `String(format:)` and `String(format:locale:)` with one to three arguments,
  `String(localized:)`, `LocalizedStringResource`, SwiftUI's `Text` and
  `NSString.localizedUserNotificationString(forKey:arguments:)`. Those `String` calls are UIKitFoundationShims'
  overloads, which Swift prefers to Foundation's: a file that imports only Foundation, a call with more
  arguments or with an `any CVarArg` value, `String(format:arguments:)`, `NSString(format:)` and
  `NSString.localizedStringWithFormat` use Foundation's and get the `other` form. The rules are found by the
  format string rather than by key, so a plain format string equal to an entry's `other` form gets its rules too,
  and two entries with the same `other` form share the first one's rules (BundlePacker warns). Only `Bundle.main`'s
  tables, and the bundle given to `String(localized:)` and `Text`, are read. A width rule
  (`NSStringVariableWidthRuleType`) gives its widest form.
- All resources share one bundle. Where two have the same path, the first in `RESOURCES` wins (with a warning).
  `Bundle(for:)` doesn't tell an app's modules apart (it gives `Bundle.main`); give each module's tables their own
  names. Foundation's `#bundle` macro (in UIKitFoundationShims, as Android's Foundation lacks it) gives
  `Bundle.module` in a SwiftPM target with resources and `Bundle.main` otherwise, where iOS would find a
  framework's own bundle (and stops the build in a SwiftPM target without resources).
- `Bundle.module` (SwiftPM's accessor for a target's resources) looks for `<Package>_<Target>.resources` in
  `Bundle.main`'s folder and stops the app with `fatalError` if it isn't there. Add those folders, from the Android
  build's output folder (`.build/<triple>/<config>/`), to `RESOURCES`: they're copied whole, like `.bundle` folders.
  Their own `.lproj` folders, like a `.bundle`'s, follow Foundation's choice (English or the development region),
  not the device's languages.
- Storyboards, XIBs, `.xcstrings` string catalogs and Metal files are left out, with a warning. Core Data models (`.xcdatamodeld`, `.xcdatamodel`) are copied as they are, for CoreData to read.
  Convert string catalogs to `.strings` and `.stringsdict` first (Xcode exports them).
- Only the build settings above are filled in `Info.plist`.
- `Bundle.main` is set up once, when the activity is created: code that runs before (static initializers in
  `JNI_OnLoad`) sees the app's files folder instead.
- Asset catalogs from every resource folder share one namespace: `UIImage(named:in:)` ignores the bundle.

### swift-java

[swift-java](https://github.com/swiftlang/swift-java) builds for Android and works in an AndroidKit app:
`make apk SWIFT_JAVA=1` adds its `SwiftJava` library to HelloUIKit (statically, inside `libmain.so`), and the System
demo reads `android.os.Build` through `@JavaClass` wrappers
([SwiftJavaDemo.swift](Examples/HelloUIKit/Sources/HelloUIKit/SwiftJavaDemo.swift)). `JavaVirtualMachine.shared()`
picks up the app's VM; no setup is needed. Apps can call Java libraries from `DEPENDENCIES` the same way, with
wrappers written by hand or by its `swift-java wrap-java` tool.

swift-java's SwiftJavaJNICore picks its lock with `#if canImport(os)`. In an app that also uses AndroidKit's `os`
module that check is true (SwiftPM puts every module of a build in one folder), so the `os` module provides
`os_unfair_lock` and re-exports the C library, as Apple's does (see [OSLog and os](#oslog-and-os)). Other packages
that check `canImport(os)` for `os_unfair_lock` build the same way; ones that use other parts of Apple's `os`
(`os_signpost`, `os_activity`) don't.

AndroidKit's own Java services stay on plain JNI for now: swift-java brings swift-syntax, swift-system,
swift-log, swift-collections and swift-subprocess into every app, it pins one of its packages to a branch, which
keeps AndroidKit from versioned releases, and generating wrappers needs a JVM and the libraries' classes at build
time. Its version is pinned to a commit in HelloUIKit's [Package.swift](Examples/HelloUIKit/Package.swift).

### OSLog and os

`Logger`, `OSLogMessage` with its privacy and formatting options, the `OSLog` handle, `os_log` with printf-style
formats, `os_log_type_enabled`, signposts (`OSSignposter`, `OSSignpostID`, `os_signpost`), `OSLogStore` for reading
back what the process logged, and `OSAllocatedUnfairLock`. The `os` module re-exports `OSLog`, so `import os` and
`import OSLog` both see all of it, as on iOS. Like Apple's, `os` also re-exports the C library and has
`os_unfair_lock` (`os_unfair_lock_lock`, `_trylock`, `_unlock`, `_assert_owner`, `_assert_not_owner`), which
packages that build for Apple's platforms and Linux pick with `#if canImport(os)`.

Each message becomes a logcat entry, through `__android_log_write` (off Android, a `tag: message` line on standard
error). The tag is the logger's subsystem, or `OSLog` when it's empty (`OSLog.default` and `Logger()`), and each
entry reads `[category] message`, without the prefix when the category is empty. `make logs` doesn't show these
tags; run `adb logcat -s <subsystem>`. Levels map to logcat priorities:

| Level | Logcat priority |
| --- | --- |
| `debug`, `trace` | DEBUG (3) |
| `info`, `notice`, `log`, `default` | INFO (4) |
| `warning`, `error` | ERROR (6) |
| `critical`, `fault` | FATAL (7), which doesn't end the process |

`OSLogType.androidPriority` gives the priority of a level. Messages longer than logcat's entry limit (about
4000 bytes, tag included) are split into several entries, each with the category prefix. A split falls after the
last line break that fits, otherwise between characters (grapheme clusters), and only between Unicode scalars when
a single character is too long. A category longer than half the limit is cut to that.

Values that are hidden are written as `<private>`, or with `mask: .hash` as `<mask.hash: '...'>`, a base64
FNV-1a hash. With the default privacy (`.auto`), strings, descriptions, errors and type names are hidden and
integers, floating-point numbers and Booleans are shown, as on iOS; in `os_log` formats `%s`, `%S` and `%@` are
hidden and numbers shown, and `{public}`, `{private}`, `{sensitive}` and `{mask.hash}` override that.

**Signposts** go to Android's system trace through the NDK's ATrace calls: an interval (`beginInterval`/`endInterval`,
`withIntervalSignpost`, `os_signpost(.begin/.end)`) is an async section named `category:name`, which may end on
another thread and pairs up by its signpost ID, and an event is an empty section. Perfetto and Android Studio's
profiler show them while a trace records (`ATrace_isEnabled`); otherwise ATrace drops them at almost no cost.
`makeSignpostID()` gives IDs unique in the process, `makeSignpostID(from:)` and `OSSignpostID(log:object:)` the
object's address, and `OSSignpostIntervalState` is `Codable`, so an interval can end where its state is decoded.
Ending an interval twice records nothing the second time. `signpostsEnabled` and `isEnabled` are false only for the
disabled log and signposter.

**The log store.** `OSLogStore(scope: .currentProcessIdentifier)` reads back what this module wrote in the process:
each message of `Logger` and `os_log` that was written (not those of a disabled log or below `minimumType`) and each
signpost is also kept in memory, the newest `OSLogSettings.storeCapacity` of them (5000 by default; 0 keeps none).
`getEntries(with:at:matching:)` returns them oldest first (newest first with `.reverse`), from a position
(`position(date:)`, `position(timeIntervalSinceEnd:)`, `position(timeIntervalSinceLatestBoot:)`), filtered by an
`NSPredicate`. Messages are `OSLogEntryLog` (level, subsystem, category, thread, process), signposts
`OSLogEntrySignpost` (type, name, ID), and both carry the message as written (`composedMessage`, hidden values as
written), a format string with placeholders (`"Synced %lld items for %{private}s"`, or `os_log`'s own) and its
`components`, one per placeholder with the literal text before it and the argument's value (`.undefined` for a hidden
one).

`OSLogSettings` is AndroidKit's own, since iOS leaves these to the logging system:

- `OSLogSettings.revealsPrivateValues` writes hidden values as they are. It's on by default in debug builds of the
  `OSLog` module and off in release builds.
- `OSLogSettings.minimumType` drops messages below a level (`.debug`, so nothing, by default).
- `OSLogSettings.storeCapacity` is how many entries `OSLogStore` keeps (5000 by default).

Both can be changed from any thread.

**Limits:**

- **`os.log` is the only submodule.** `import os.log` works: `Sources/OSSubmodules` holds a module map of a C module
  `os` whose submodule `log` is an empty header, and the Swift `os` module is its overlay, so the import brings
  everything `import os` does. Plain `import os` and `canImport(os)` still find the Swift module first. Apple's other
  submodules (`os.signpost`, `os.activity`, `os.lock`) don't exist; write `import os`.
- **`import os` brings Foundation**, through OSLog, which re-exports it as on iOS; Apple's `os` doesn't.
  `import OSLog` doesn't bring FoundationNetworking (see [Imports and re-exports](#imports-and-re-exports)).
- **`os_unfair_lock` is a pthread mutex** (`pthread_mutex_t`). It doesn't record its owner, so
  `os_unfair_lock_assert_owner` checks only that some thread holds it, and `os_unfair_lock_assert_not_owner` checks
  nothing. A recursive lock deadlocks rather than crashing as on iOS.
- **Messages are built at run time.** iOS checks and packs them when compiling. Interpolated values are evaluated
  only when a message is written: not for `OSLog.disabled` or levels below `minimumType`. When it is written,
  hidden values are evaluated too.
- **Interpolation accepts more than on iOS:** any `Error` (iOS takes errors as `NSError`), and any other value,
  optionals included, written with `String(describing:)`. Code that compiles on iOS compiles here, but not always
  the other way round.
- **Hashes and privacy.** A `mask.hash` value is the same across runs and devices, unlike iOS's. `.sensitive` is
  treated like `.private`, and `revealsPrivateValues` reveals both.
- **Formatting.** The default float format is `%f`, six decimal places (`2.500000`). `os_log` formats take `%d`
  `%i` `%u` `%o` `%x` `%X` `%c` `%C`, `%f` `%F` `%e` `%E` `%g` `%G` `%a` `%A`, `%s` `%S` `%@`, `%p` `%P`, `%n`
  and `%%`, with flags, widths and precisions (including `*`). Of the length modifiers, `hh` and `h` truncate
  integers to 8 and 16 bits; the others, and none, leave the full 64-bit value (a 64-bit `Int` isn't cut to 32 bits
  for `%d`). `{bool}` writes `true`/`false` and `{BOOL}` `YES`/`NO`; other brace keywords are ignored. A conversion
  without an argument is written as `<missing>`. As in printf, `% o` is a conversion. `%@` and `%s` take a `String`,
  a C string pointer or any value's description; a `String` argument needs Foundation's `CVarArg` conformance, which
  `import OSLog` and `import os` bring. `dso` is ignored.
- **Extended formats are approximations** of what Apple's log viewers show. `darwinErrno` and `darwinSignal` use the
  running platform's numbers and descriptions, `machErrno` is written in hex, `timeval`, `timespec` and `sockaddr`
  pointer formats as hex bytes, and IPv6 addresses without `::` shortening.
- **Accepted but ignored:** the `attributes:` parameter of interpolations and `OSAllocatedUnfairLockFlags`
  (`.adaptiveSpin`). `OSLog.Category` (`.pointsOfInterest` and the others) is an ordinary category, so messages
  read `[PointsOfInterest] ...`. Animation intervals (`beginAnimationInterval`, `os_signpost(.animationBegin, ...)`)
  are ordinary intervals. The `os` constants (`OS_LOG_TARGET_HAS_10_1x_FEATURES`, `OS_TRACE_TYPE_*`,
  `maxOSLogArgumentCount`) have iOS's values and change nothing.
- **The store holds only this module's entries,** in memory: not the app's Java or NDK logcat lines, not earlier
  runs, and not other processes (iOS's store has the process's whole log). Entries are never `OSLogEntryActivity` or
  `OSLogEntryBoundary` (AndroidKit has no activities, and their identifiers are 0), and `storeCategory` is always
  `.shortTerm`. `NSPredicate(block:)` filters; a format predicate (`NSPredicate(format:)`) needs Android's
  Foundation to support it. The entries aren't `NSSecureCoding`.
- **Signposts need a trace to be seen.** ATrace's async-section cookie is 32 bits, so signpost IDs are folded to 32
  bits there (two IDs that fold alike could pair up wrongly in a trace, not in the store). Signpost metadata is in the
  store but not in the trace, which takes only names.
- **Formatting arguments are read when the message is written:** `minDigits:`, `precision:` and `columns:` are
  autoclosures, as on iOS, so `.right()` without `columns:` doesn't compile, as on iOS.
- **`OSAllocatedUnfairLock` is a pthread mutex**, not an unfair lock. It isn't recursive, as on iOS.
- **Unavailable on Android** (a compile error there): `OSLogStore(url:)` and `OSLogStore(URL:)`, as there are no
  `.logarchive` files; `WorkGroup` and `WorkGroupParallel` (os_workgroup, which joins threads through Mach ports);
  and `os_trace_payload_object_t` (XPC).
- **`NSObject` values** are written through their description (when they're `CustomStringConvertible`) or
  `String(describing:)`; there's no `NSObject` overload. `os_log` with `%@` and an `NSObject` argument works only if
  it's `CVarArg` in Android's Foundation.

### CryptoKit

The `CryptoKit` module re-exports `Crypto` from Apple's [swift-crypto](https://github.com/apple/swift-crypto), which
implements CryptoKit's API on BoringSSL away from Apple's platforms. Code that imports CryptoKit compiles
unchanged: SHA-2, SHA-3, `Insecure.SHA1` and `Insecure.MD5`, HMAC, HKDF, `SymmetricKey`, `AES.GCM`, `ChaChaPoly`,
P-256, P-384, P-521, Curve25519, HPKE, ML-KEM, ML-DSA and X-Wing.

On top of swift-crypto, the module adds what CryptoKit has and swift-crypto 4 doesn't, in Swift (it depends on
Security and LocalAuthentication for the Secure Enclave keys' `SecAccessControl` and `LAContext`):

- **The span API.** `HashFunction.update(bytes:)` and `hash(bytes:)`, `HMAC.update(bytes:)` and
  `authenticationCode(for:using:)` over a `RawSpan`, HKDF's `deriveKey(...output:)`, `extract(...salt:)` and
  `expand(...into:)` with `OutputRawSpan`, `SymmetricKey(copying:)`, `SymmetricKey(copyingWithZeroing:)` (which zeroes
  the source), `SymmetricKey(size:initializingWith:)` and `SymmetricKey.bytes`, the nonces' `init(copying:)`, `bytes`
  and `count`, and in-place `AES.GCM` and `ChaChaPoly` `seal(inPlace:...)` and `open(inPlace:...)`. They copy through
  swift-crypto's buffer API, so they give the same results with one more copy.
- **One-time KEM keys.** `KEMOneTimePrivateKey` and the noncopyable `MLKEM768.OneTimePrivateKey`,
  `MLKEM1024.OneTimePrivateKey` and `XWingMLKEM768X25519.OneTimePrivateKey`, whose `decapsulate` consumes the key.
  They wrap swift-crypto's ordinary keys.
- **Secure Enclave keys in the Android Keystore.** `SecureEnclave.P256.Signing.PrivateKey` and
  `SecureEnclave.P256.KeyAgreement.PrivateKey` make a P-256 key in the Keystore (in StrongBox where the device has
  it and can make such a key, otherwise in the TEE), through Security's JNI calls: the private key never leaves the
  Keystore, which signs (ECDSA, over the SHA-256 digest of the data or a digest given) and agrees (ECDH, from
  Android 12) there. The key's `dataRepresentation` names its Keystore alias, so `init(dataRepresentation:)` opens
  the same key in a later launch. `compactRepresentable` (true by default) makes keys until the public key has a
  compact representation, as on iOS. `SecureEnclave.isAvailable` says whether the Keystore keeps keys in secure
  hardware (asked once per process, by making a key and reading its `KeyInfo`); it's false on Linux.

**Limits:**

- **Secure Enclave keys.** On Android their private key is in the Keystore, not in an enclave: a device whose
  Keystore is software only (`isAvailable` false, as on many emulators) still makes them. A key stays in the
  Keystore until the app is uninstalled or its data cleared, as nothing on iOS deletes one: an app that drops a
  `dataRepresentation` leaves its key behind. An access control that asks for the user (`.userPresence`,
  `.biometryAny`, `.devicePasscode` and the like) throws `CryptoKitError.underlyingCoreCryptoError` with
  `errSecUnimplemented`, as nothing here shows the BiometricPrompt a key bound to authentication needs before each
  use; the other access controls and `authenticationContext` are accepted and change nothing. Failures are
  `CryptoKitError.underlyingCoreCryptoError` with a Security result code: `errSecParam` for a
  `dataRepresentation` that isn't one, `errSecItemNotFound` when the Keystore no longer has the key,
  `errSecInternalComponent` when the Keystore fails (key agreement before Android 12), and `errSecUnimplemented`
  on Linux. The keys' types don't conform to `DiffieHellmanKeyAgreement` or `HPKEDiffieHellmanPrivateKey`, whose
  requirements swift-crypto declares with typed throws. A shared secret is made as a software ECDH secret whose
  bytes are then replaced with the Keystore's, as swift-crypto has no way to make one from bytes.
- **Not available on Android** (a compile error that says why): `SecureEnclave.MLKEM768`, `MLKEM1024`, `MLDSA65`
  and `MLDSA87`, as the Android Keystore has no ML-KEM or ML-DSA keys (on Linux, making or opening one throws
  `errSecUnimplemented`), and `CorecryptoCurveType`, a type of Apple's corecrypto library.
- **swift-crypto 4.x.** The package takes swift-crypto from 3.0 up to, not including, 5.0. From 5.0 swift-crypto
  re-exports any `CryptoKit` module it can see, and this one is in the same build folder, so rebuilding swift-crypto
  after this module was built fails with a circular dependency between `Crypto` and `CryptoKit`.
- **swift-crypto's own behaviour.** Where swift-crypto differs from CryptoKit on iOS, it differs here too; see its
  documentation. For example, opening a `ChaChaPoly` box with a wrong tag throws BoringSSL's error
  (`CryptoKitError.underlyingCoreCryptoError`), not `.authenticationFailure`. Its extra APIs (`_CryptoExtras`) aren't
  re-exported.

### Combine

`UIKit` re-exports this module, and the toolchain's `Observation`, because iOS's Foundation makes `ObservableObject`,
`@Published` and `@Observable` visible to files that import only UIKit. Files that import only Foundation still need
`import Combine` or `import Observation` here: Android's Foundation can't re-export them.

A Swift implementation of Combine for Android and Linux: publishers, subscribers and `Subscribers.Demand`,
`AnyCancellable`, subjects, `ObservableObject` and `@Published`, `Just`, `Future`, `Deferred`, `Empty`, `Fail`,
`Record` and the sequence, `Optional` and `Result` publishers, the operators (transforming, filtering, reducing,
error handling, debugging, encoding and decoding, combining, sharing and timing), the `Scheduler` protocol with
`ImmediateScheduler` and the `DispatchQueue`, `RunLoop` and `OperationQueue` schedulers, `Timer.publish`,
`NotificationCenter.publisher(for:object:)`, `URLSession.dataTaskPublisher(for:)` and `values` for
`for await`, `buffer(size:prefetch:whenFull:)`, `collect(_:options:)` by time or by time and count, `Future`'s
`async` `value` and `Cancellable.store(in:)`. The publishers and values compare with `==` and hash as on iOS, and
`AnyPublisher`, `AnySubscriber`, `Sink` and `Assign` describe themselves to debuggers and playgrounds. As on iOS,
`Just`, `Optional.Publisher`, `Result.Publisher` and `Publishers.Sequence` have their own versions of the operators,
which work on the values at once and return the simpler publisher (`Just(1).map { $0 + 1 }` is a `Just<Int>`,
`[1, 2].publisher.filter { $0 > 1 }` a `Publishers.Sequence<[Int], Never>`); `Map.map`, `Filter.filter`,
`CompactMap.compactMap` and their throwing kinds fold into one operator; a merge merged with more publishers is one
wider merge; and `merge(with:)` of a publisher of the same type is a `MergeMany`. It's pure
Swift on Foundation and Dispatch: nothing in it needs Android. It has no Objective-C runtime, so there are no KVO
publishers (`publisher(for: \.keyPath)`). No Combine API is unavailable on Android.

The default `objectWillChange` is kept in a table keyed by the object's identity, as Android has no associated
objects; a weak reference tells a live object's entry from a dead one's. The first time it's read, reflection hands
it to the object's `@Published` properties, its superclasses' included. A class that declares its own
`objectWillChange` (of any type) isn't sent anything by `@Published`, as on iOS.

On Android the main thread runs Android's looper, not a `RunLoop`. So `RunLoop.main`'s scheduler methods and
`Timer.publish(..., on: .main, ...)` use the main dispatch queue (the timer a `DispatchSourceTimer`), whatever the
mode. Other run loops use Foundation timers, which fire only while their thread runs its run loop.

**Limits:**

- **`objectWillChange` without `@Published`.** A class with no `@Published` properties gets the same publisher each
  time it reads `objectWillChange`, so sending it by hand works.
- **`@Published`** sends `objectWillChange` first, then the new value to `$property` subscribers, then stores it: a
  subscriber reads the old value from the property, and `didSet` runs afterwards. Setting an equal value publishes
  again.
- **Demand.** `$property` and `CurrentValueSubject` send the current value once a subscriber has demand; one that
  ran out of demand gets the latest value when it asks again, not every value it missed. `PassthroughSubject` drops
  values for subscribers without demand. Requesting `.none` does nothing rather than trapping, and demand
  arithmetic saturates (past `Int.max` is `.unlimited`, below zero `.none`).
- **Completion.** A completed subject sends new subscribers `Subscriptions.empty` and the completion; values sent
  after it, including setting `CurrentValueSubject.value`, are ignored. `Publishers.Sequence` and `Record` finish
  right after the last element without waiting for demand, and an empty sequence finishes on subscription.
  `prefix(0)` and an empty `output(in:)` range finish, cancelling upstream, as soon as the subscriber attaches.
- **Threads.** Deliveries to a subscriber are serialized with a recursive lock: re-entrant `send`, `request` and
  `cancel` on one thread work, and, as on iOS, a subscriber that blocks in `receive` waiting on another thread that
  sends to it deadlocks. `AnyCancellable` and the subjects aren't `Sendable` (the module builds in Swift 5 mode).
- **`Future`** runs its closure in `init`. A failure is sent without waiting for demand, a value waits for it. The
  promise keeps the `Future` alive.
- **Reducing operators** (`reduce`, `collect()`, `count`, `contains`, `allSatisfy`, `min`, `max`, `first`, `last`)
  ask upstream for unlimited values once the subscriber has its subscription. The result waits for the subscriber's
  first request; a failure is sent at once.
- **Debugging.** `breakpoint` and `breakpointOnError` run their closures but never stop the process (iOS stops in the
  debugger when one returns true), since a trap would kill an app with no debugger attached; put a debugger
  breakpoint in the closure instead. `print(_:to:)` without a stream writes to standard output, which logcat doesn't
  show: pass a `TextOutputStream` that writes to the log. Its lines follow Apple's format (`tag: receive value:
  (5)`), unchecked against a device. `assertNoFailure`'s message is worded differently.
- **`retry`** starts each attempt from inside the failing one, so with a publisher that fails synchronously the stack
  grows by a level per attempt. Keep the number of attempts modest for those.
- **`TopLevelEncoder` and `TopLevelDecoder`** are this module's own protocols; `JSONEncoder`, `JSONDecoder`,
  `PropertyListEncoder` and `PropertyListDecoder` adopt them.
- **Schedulers.** `DispatchQueue`'s one-shot `schedule(after:tolerance:options:)` ignores tolerance; the repeating
  form uses it as a `DispatchSourceTimer`'s leeway, and runs once for a zero or negative interval. Deadlines at or
  past `Int64.max` nanoseconds never fire. `OperationQueue`'s delayed actions wait on a dispatch timer and then add
  an operation, ignoring tolerance for one-shot ones. The `RunLoop` and `OperationQueue` schedulers ignore their
  (empty) options. `ImmediateScheduler`'s clock never moves: every stride is zero.
- **`DispatchQueue.SchedulerTimeType.Stride`** literals are seconds, and `Stride * Stride` multiplies nanosecond
  counts. To scale a duration, multiply by an `Int` value: a bare literal is a stride in seconds, so
  `.milliseconds(250) * 4` multiplies by 4 seconds.
- **Timing operators.** `debounce` drops a value still waiting when upstream completes, and delivers the completion
  through the scheduler; `throttle` sends a waiting value and then the completion. Cancelling `delay` or
  `receive(on:)` after upstream completed but before the completion is delivered drops it. `timeout`'s clock starts
  at subscription and restarts at the first downstream request and at each value.
- **Combining operators.** `merge`, `combineLatest` and `zip` pass each piece of downstream demand to every upstream.
  `merge` buffers extra values until there's demand; a failure is sent at once and the buffer dropped.
  `combineLatest` keeps only the latest combination while there's no demand, and finishes when every upstream has,
  or when one finishes without sending a value. `zip` finishes when an upstream has finished and its queued values
  are used. `flatMap` asks each inner publisher for one value at a time, buffering at most one each, and asks
  upstream for `maxPublishers` at the start and one more as each inner publisher finishes. `switchToLatest` asks
  upstream for unlimited values, gives each new inner publisher the demand still outstanding, and ignores values from
  a replaced one.
- **`drop(untilOutputFrom:)` and `prefix(untilOutputFrom:)`** subscribe to the trigger before handing the subscriber
  its subscription, so a trigger that sends at once lets every value through `drop` and finishes `prefix` before
  any value. When the trigger finishes without a value, `drop` drops until upstream completes; `prefix` ignores the
  trigger's completion either way. These cases aren't checked against iOS.
- **Sharing.** `share()` asks upstream for unlimited values through a `PassthroughSubject`, so a subscriber without
  demand at that moment misses the value. When the last subscriber cancels, the upstream subscription is cancelled,
  and the next subscriber subscribes again; once upstream has completed, later subscribers get only the completion.
  `Multicast.connect()` while connected returns the existing connection, and after it's cancelled subscribes again
  with the same subject.
- **`values`** asks for one value per `next()`. Cancelling the waiting task cancels the subscription and `next()`
  returns nil (the throwing form doesn't throw `CancellationError`). A failure is thrown once, then `next()` returns
  nil. Calling `next()` while a call is waiting is a precondition failure, and dropping the iterator cancels.
- **Lifetimes, as on iOS.** A subject's subscription keeps the subject alive until it's cancelled or completes, and a
  `Timer.publish` connection keeps its publisher, and the timer, running until it's cancelled.
- **`buffer`.** `.keepFull` asks upstream for `size` values at once and one more as each buffered value goes
  downstream; `.byRequest` asks for unlimited values and keeps at most `size`. A full buffer drops the new value
  (`.dropNewest`), the oldest (`.dropOldest`), or cancels upstream and fails with the closure's error once the
  values already buffered are delivered (`.customError`). An upstream failure drops what's buffered.
- **`collect` by time** asks upstream for unlimited values (`byTime`) or for `count` values per array downstream
  wants (`byTimeOrCount`), and sends an interval's values on the scheduler's repeating timer. An interval without
  values sends nothing; one that ends while downstream has no demand keeps its values for the next. Finishing sends
  what's left, a failure drops it.
- **`Future.value`** subscribes once per read and waits for the promise; the throwing form throws the failure.
- **`ImmediateScheduler.SchedulerTimeType.Stride`** encodes as a single integer.
- **Foundation publishers.** `NotificationCenter.Publisher` delivers on the posting thread and drops notifications
  posted while the subscriber has no demand. `URLSession.DataTaskPublisher` turns an `NSError` in the URL error
  domain into a `URLError` with the same code, any other error into `URLError(.unknown)` and a missing response into
  `URLError(.badServerResponse)`.

### SwiftUI

A SwiftUI that draws with UIKit, so screens written in SwiftUI run on Android, inside `UIHostingController`s or
next to UIKit views. It re-exports `UIKit`, `Combine` and `Observation`. It has:

- **Views and builders.** `View`, `@ViewBuilder` (`if`, `if let`, `switch`, `for` loops), `ForEach`, `Group`,
  `AnyView`, `EmptyView`, `TupleView`, `ViewModifier` and `ModifiedContent`, `Text` (localized keys and
  interpolation, `AttributedString` with Markdown's inline intents (bold, italic, code, strikethrough), links and
  background colors, concatenation, images in text with `Text(Image)`), `Image` (asset names,
  SF Symbols names through Symbols, `UIImage`), `Label`, `Button` and button styles (`.plain`, `.borderless`,
  `.bordered`, `.borderedProminent`, `.glass`, `.glassProminent` and your own), `Toggle`, `TextField`, `SecureField`, `TextEditor`, `Picker`,
  `Menu`, `Stepper`, `Slider`, `ColorPicker` (a `UIColorWell`), `ProgressView`, `Link`, `Divider`, `Color` (with
  `mix(with:by:in:)`), gradients, shapes (not isolated to the main actor, as on iOS) with `fill`, `stroke`
  and `strokeBorder` (also chained, as in `Circle().fill(.red).stroke(.blue)`) and as `.rect`, `.circle` and the
  like, `Canvas`, `TimelineView`, `AsyncImage`, `DisclosureGroup`, `ContentUnavailableView`, and `ImageRenderer`,
  which draws a view into a `CGImage` or `UIImage` at a scale (or into a Core Graphics context) the way a UIKit
  snapshot does.
- **More controls and containers.** `GroupBox`, `LabeledContent` (also with a value and a format),
  `ControlGroup`, `Gauge` (the linear, capacity and circular accessory styles), `DatePicker` (a `UIDatePicker`
  in its compact, inline or wheel style) and `MultiDatePicker` (a month calendar), `ProgressView` with labels,
  `Progress` objects and timer intervals, `Slider` with value labels, enabled bounds and ticks it snaps to,
  `OutlineGroup` and `List` over trees, `Section(isExpanded:)`, `EditButton` with `onDelete`, `onMove` and
  `ForEach(_:editActions:)`, the style protocols and configurations of these (`GaugeStyle`, `FormStyle`,
  `DisclosureGroupStyle` and the rest), the initializers that take sources, formatters and formats, and custom
  containers with `ForEach(subviews:)`, `ForEach(sections:)`, `Group(subviews:)`, `Group(sections:)` and
  `ContainerValues`.
- **State.** `@State`, `@Binding`, `@Environment` with `EnvironmentValues` keys of your own and `@Entry`,
  `@Observable` models read through `@Environment`, `@Bindable` and plain properties (bodies update for the
  properties they read), `@StateObject`, `@ObservedObject`, `@EnvironmentObject`, `@FocusState`, `@ScaledMetric`
  and `@Namespace`, and `@Animatable` (with `@AnimatableIgnored`), which makes `animatableData` from a type's stored
  properties.
- **Layout.** Proposal-based layout as SwiftUI does it: `VStack`, `HStack`, `ZStack`, `Spacer`, `padding`,
  `frame` (fixed and flexible), `fixedSize`, `layoutPriority`, alignment guides, `aspectRatio`, `offset`,
  `position`, `containerRelativeFrame`, `scenePadding`, `GeometryReader`, the `Layout` protocol, `ViewThatFits`, `Grid`, `LazyVGrid` and `LazyHGrid`, `ScrollView` with
  `ScrollViewReader` and `defaultScrollAnchor`, `List` and `Form` with `Section`s (and `listRowInsets`, also edge by
  edge), `ignoresSafeArea`,
  `safeAreaInset` and `safeAreaBar`.
- **Effects and events.** `background`, `overlay`, `opacity`, `cornerRadius`, `clipShape`, `mask`, `shadow`,
  `hidden`, `disabled`, `onAppear`, `onDisappear`, `task`, `onChange`, `onReceive`, `onTapGesture`,
  `onLongPressGesture` and gestures (taps, spatial taps, long presses, drags, magnify, rotate and raw spatial events,
  composed with `simultaneously`, `sequenced` and `exclusively`, with `@GestureState`; `simultaneousGesture`'s
  recognize along with the views' own, such as a map's pan), `flipsForRightToLeftLayoutDirection`, `onGeometryChange`,
  `onScrollGeometryChange`, `visualEffect`,
  `scrollTransition`, `onScrollVisibilityChange`, `onScrollTargetVisibilityChange`, `glassEffect`, preferences, and the
  accessibility modifiers (labels, hints, values, identifiers, traits, hidden, `accessibilityElement(children:)`,
  actions, `accessibilityActions` made from buttons, custom content, and the older `accessibility(label:)` family),
  which make a UIKit accessibility element TalkBack reads.
- **Navigation and presentation.** `NavigationStack` (with a `NavigationPath`, whose `codable` form saves its
  `Codable` elements as type names and JSON, or an array path), `NavigationLink`,
  `navigationDestination`, `navigationTitle`, `navigationSubtitle` and `toolbar` items on a `UINavigationController`; `TabView` on a
  `UITabBarController` (with `tabItem` views or the `Tab` and `TabSection` content of iOS 18), or a paging scroll view
  in the page style; `Table` (columns in a regular width, its first column as a list in a compact width); `ShareLink`
  presenting a `UIActivityViewController`; `sheet`, `fullScreenCover` and `popover`
  presenting hosting controllers, with `presentationDetents`; `alert` and `confirmationDialog` as
  `UIAlertController`s; `dismiss`.
- **UIKit interop.** `UIHostingController` (with `sizingOptions` and `safeAreaRegions`), `UIHostingConfiguration`
  for cells, `UIViewRepresentable` and `UIViewControllerRepresentable` with coordinators.

Each shown view has a node that keeps its state. When state changes, the nodes that read it are marked and updated
together before the next layout, outermost first; writing a value equal to the one there changes nothing. A view is
compared with its last description and isn't updated again when it's equal (for `Equatable` views and views of
plain values) and its environment is unchanged. An environment modifier that sets the values already there passes
the same environment on, so views below `.font`, `.foregroundStyle`, `.buttonStyle` and the like can skip too.
When a sheet, cover or popover is dismissed, a pushed screen is popped or a hosting controller is released, its
views are removed: `onDisappear` runs, tasks are cancelled and representables are dismantled. Nodes
create UIKit views only where something is drawn or handles touches: text is a `UILabel`, a color or shape a view
with a shape layer, and stacks, padding and frames only position their children.

**Limits:**

- **No implicit animation.** `withAnimation`, `animation` (and `animation(_:body:)`, which applies its modifiers at
  once), transitions and `matchedGeometryEffect` change state at once. Pushes, presentations and their dismissal
  animate as UIKit's do. What can drive its own frames does move: `KeyframeAnimator` and `keyframeAnimator` re-render
  their content on an animation timeline with `KeyframeTimeline`'s values (linear, cubic, spring and move keyframes),
  and `PhaseAnimator` steps through its phases for each phase's animation's duration, switching rather than
  interpolating. `Animation`'s curves, springs and `CustomAnimation`s compute their values (`animate(value:time:context:)`),
  as do `UnitCurve` and `Spring` (`value(…)`, `velocity(…)`, `update(value:velocity:target:deltaTime:)`), so a
  `TimelineView(.animation)` that samples them moves. A `Transition`'s `apply(content:phase:)` renders any phase;
  inserted and removed views only ever show the identity phase. `GeometryEffect`s apply their affine part.
- **Fields are one line.** `TextField`'s `axis: .vertical` initializers compile, and the field stays one line.
- **`Button(role:action:)`** (iOS 26) is labelled with its role's name, Cancel, Close, Done or Delete, where iOS may
  show a symbol.
- **Lazy stacks and grids aren't lazy.** `LazyVStack`, `LazyHStack`, `LazyVGrid`, `LazyHGrid` and `List` make all
  their rows at once, so very long lists cost memory and time. `List` draws rows, separators and section headers in
  a scroll view, not a `UITableView`: no swipe actions, selection or `refreshable`. In edit mode (from an
  `EditButton` in the list) rows with `onDelete` get a delete button and rows with `onMove` up and down buttons,
  where iOS has a drag handle.
- **`onAppear` runs when the view is first shown**, including views in a scroll view that aren't scrolled into view
  yet; `onDisappear` when it's removed. A hosting controller that's dismissed or popped and then shown again starts
  its content over, with new state, where iOS keeps it. Tab switches and covering a screen don't run
  `onDisappear`.
- **What counts as unchanged.** State writes and environment values are compared when they're `Equatable`, plain
  values, the same object, or the same copy; other values (closures, most structs holding objects or existentials)
  count as changed, so their views update. `onReceive` keeps its subscription while it's given the same publisher
  (by `Equatable` or bit for bit, such as `model.$value`), and subscribes again when it's given another one.
- **`task` takes a `@Sendable` action** that runs on the actor it's written on (the main actor in a `body`),
  rather than iOS's `sending`, `@isolated(any)` one, and has no `name:`, `file:` or `line:` parameters. Actions
  that capture non-`Sendable` values from outside the main actor don't compile.
- **`ForEach` with repeated ids** matches the repeated elements to the old views in order rather than warning.
- **Layout details.** Stacks use a spacing of 8 between any two views rather than spacing per pair of view kinds.
  A modifier on a group of several views applies to the group as one view. `safeAreaInset` stacks its content
  next to the view instead of insetting the view's safe area, and `ignoresSafeArea` grows a view into the host's
  safe area only on edges where it touches it. `GeometryReader` and `onGeometryChange` update on layout passes, not
  while a scroll view scrolls; `visualEffect`, `scrollTransition` and the scroll visibility callbacks update on
  layout and as the scroll view they're in scrolls. `containerRelativeFrame` sizes from the nearest scroll view, or
  else the hosting view's safe area, without the scroll view's content margins. `scenePadding` is 16 points.
- **Visual effects.** `visualEffect` and `scrollTransition` apply offset, scale, rotation, opacity and
  `transformEffect` (split into a rotation, a scale and a rotation; a projection's perspective row is dropped, and
  `rotation3DEffect` is flattened as the view modifier's is); blur, brightness, saturation, `blendMode` and the other
  effects do nothing. Interactive scroll transitions blend the identity and
  edge phases' effects as the view crosses the threshold, and `.centered` counts as half visible.
- **Scroll targets.** `scrollTargetBehavior(.paging)` pages as UIKit does; other behaviors, `.viewAligned` and your
  own, get `updateTarget(_:context:)` called when a drag ends, with the proposed resting place. View alignment lines
  up with the frames of the scroll view's laid-out views (the level with the most of them), not only those under
  `scrollTargetLayout()`.
- **Scroll visibility.** `onScrollTargetVisibilityChange` reports the ids of `ForEach` elements in the scroll view
  inside, not views with `.id(_:)` or `scrollTargetLayout()`.
- **Liquid Glass.** `glassEffect` draws a translucent fill of the system background (or the tint) in the shape,
  without blur, refraction or morphing; `GlassEffectContainer`, `glassEffectID` and `glassEffectUnion` lay out
  their content as it is. `.glass` and `.glassProminent` buttons look like `.bordered` and `.borderedProminent`.
  `scrollEdgeEffectStyle` and `scrollEdgeEffectHidden` draw no edge effect.
- **Representables are sized from `sizeThatFits(_:uiView:context:)`** when given, otherwise from the UIKit view's
  intrinsic content size, filling the offer where it has none.
- **Custom accessibility content** has no rotor on Android: content of `.high` importance is read after the value,
  and the rest after the hint, as "label: value". Action categories are ignored; `accessibilityActions` takes its
  actions from the buttons in its content and ignores other views.
- **Rendering images.** `ImageRenderer` lays its content out in a hosting view of its own each time it renders, so
  the content's `onAppear` and `onDisappear` run once per render. `render(rasterizationScale:renderer:)` draws a
  bitmap, not vector commands; `colorMode` is always sRGB and `isObservationEnabled` doesn't make it re-render.
- **Color pickers** show AndroidKit's own `UIColorPickerViewController` (Android has none), and the `CGColor`
  binding gets sRGB colors. `Color.mix`'s `.perceptual` space is Oklab; gradients interpolate their sRGB
  components whatever `Gradient.colorSpace(_:)` says.
- **Sizing and regions.** `presentationSizing` does nothing: Android's sheets span a phone's width as compact-width
  sheets do on iOS, and AndroidKit's span tablets too, with their height from `presentationDetents`.
  `GeometryProxy.reservedRegions(kind:)` is always empty, as Android tells native code of no hinge (it's only in
  Jetpack WindowManager), matching UIKit's `reservedRegions(kind:)`. `GeometryProxy.safeAreaInsets` is zero.
  `defaultScrollAnchor` places the initial offset once, on the scroll view's first layout, and its `.sizeChanges`
  anchor moves the offset by the anchor's share of each change of the content size, wherever the user scrolled.
  `safeAreaBar` is laid out as `safeAreaInset` is, with no edge effect; `labelIconToTitleSpacing` and
  `labelReservedIconWidth` apply to the default label style. `sharedBackgroundVisibility` does nothing, as toolbar
  items have no shared background.
- **Private API.** Of the underscored environment values and modifiers that apps reach for on iOS, only
  `EnvironmentValues._lineHeightMultiple` is there: `Text` applies it, and `lineSpacing`, through a paragraph style
  that keeps the text's alignment. The others aren't; use a UIKit label instead.
- **Text.** Markdown in localized strings isn't parsed; `AttributedString(markdown:)` is, for inline syntax only
  (see [Text](#text)). `TextField` is a single-line `UITextField`, also with
  `axis: .vertical`. `Text(Image)` is a text attachment; symbols take the font's size and the text color, and sit
  on the baseline rather than centered on the capital height.
- **Pickers** read each option's value from a `.tag(_:)` on the option itself, not one inside it or from
  `ForEach` ids.
- **Shapes and `Canvas`.** `Path.trimmedPath(from:to:)` trims a flattened copy of the path, so curves come back as
  lines. Shapes compose (`offset`, `scale`, `rotation`, `transform`, `size`), and `fill`, `stroke` and `strokeBorder`
  return `FillShapeView`, `StrokeShapeView` and `StrokeBorderShapeView`; boolean operations (`union`, `intersection`
  and the like) aren't there. `Path.strokedPath(_:)` and `CGPath.copy(strokingWithWidth:…)` outline the stroke as polygons filled with the
  nonzero rule, flattening curves, rather than as iOS's curves. `@Animatable` takes the type of
  each property from its annotation, or from a floating-point literal or `CGFloat(…)` initializer, and leaves out
  (with a warning) any other property without one, and properties with attributes such as property wrappers.
  `Canvas`'s `GraphicsContext` is a value with its own transform, opacity, blend mode, clips (also inverse, and
  `clipToLayer` masks) and filters: while a filter or mask is on, each drawing operation is drawn offscreen, filtered
  pixel by pixel (color matrices, brightness, contrast, saturation, hue rotation, inversion, luminance to alpha,
  alpha threshold, box-approximated blur, shadows, projection transforms' affine part) and composited. It draws
  paths, text (`resolve(_:)`, `draw(_:at:anchor:)`), images (template images in their shading), `drawLayer` groups
  and the views in `Canvas(symbols:)` tagged for `resolveSymbol(id:)`. Shadings are colors, styles, linear, radial
  and conic gradients and tiled images; gradient options are ignored, `.backdrop` draws nothing, and Metal shaders
  (`Shader`, `ShaderLibrary`, the shader filters and `colorEffect`-style effects) are unavailable on Android.
- **`AsyncImage`** loads each time the view appears, with no cache beyond `URLSession`'s; `_AsyncImageLoader.load`
  (and `_AsyncImageLoader.loadRequest`, for `AsyncImage(request:)` with headers or another method) can be replaced
  to load images another way.
- **Tabs.** `Tab`s in a `TabSection` go in the tab bar after the tabs before them, without the section's header, as a
  phone's tab bar has no sections or sidebar; the search role's tab is an ordinary tab with a magnifying glass. Tab
  customization (`TabViewCustomization`, a codable value that keeps what you write into it, `customizationID`, `customizationBehavior`, `defaultVisibility` for the
  sidebar), `tabPlacement`, `help`, `contextMenu`, `swipeActions`, drag and drop, and `sectionActions` on tabs are
  accepted and do nothing; `hidden`, `disabled`, `badge` and the accessibility label, hint, value and identifier
  reach the tab bar item.
- **Bottom accessory, section actions, find and text selection.** `tabViewBottomAccessory` shows its content in a
  capsule above the tab bar, and the pages' safe area ends above it; the tab bar never minimizes, so
  `tabViewBottomAccessoryPlacement` is always `.expanded` inside it (and nil in the pages and in a paged tab view,
  which shows no accessory). `sectionActions` puts its content at the trailing end of the section's header line,
  in the tint color with the borderless button style; a section without a header gets a header of just the
  actions. A `TextEditor` has UIKit's find navigator: `findNavigator(isPresented:)` shows and closes it,
  `findDisabled` removes it and `replaceDisabled` leaves out its replace row. The `selection:` forms of
  `TextField` and `TextEditor` keep the binding on the selection and move the selection when it's set; of a
  multi-range selection only the first range is used, and the field or editor reports selection changes only while
  it's being edited.
- **Tables.** A `Table` in a compact width (a phone, unless the environment's `horizontalSizeClass` says regular)
  shows its first column as a list, as iOS does on iPhone; in a regular width it shows every column under a header
  row, in a plain list. Tapping a sortable column's header sorts by it, the second tap reversing the order. Column
  customization and `TableColumnCustomization` are kept and not used, and columns can't be resized or reordered.
  `TableColumn`'s string columns compare with `String.StandardComparator.lexical` by default, where iOS uses
  `.localizedStandard`, which Foundation on Android doesn't have. Columns of optional values sort rows without a
  value first, and Boolean columns sort false first. A row's `contextMenu` is kept and, like a view's,
  not shown yet; row `draggable`, `dropDestination`, `itemProvider` and `onInsert` do nothing.
- **`ShareLink`** shares `String`s, `URL`s and `AttributedString`s as themselves and exports other `Transferable`
  items to files in the temporary directory first; a `message` is shared as text before the items and a `subject` is
  the subject for the activities that take one. A `SharePreview`'s title titles the sheet; its image and icon aren't
  shown.
- **Touches.** A tap gesture's area is the view's whole frame, whatever its shape, and the content it draws outside
  that frame (an `offset` view), as on iOS.
- **Tint and gestures.** As on iOS, `Button`s, `Color.accentColor` and `tint` with no style follow the tint color the hosting
  view inherits from UIKit, and change when it does. A gesture in progress keeps its recognizer while the view
  updates; `DragGesture`'s `minimumDistance` is the distance a pan moves before it begins (10 points by default
  here).
- **Materials are flat** translucent colors, and blur, `blendMode`, `drawingGroup` and similar effects draw nothing
  extra.
- **Navigation.** A pushed or presented screen gets the environment of the view that showed it, and updates when
  that view does. `NavigationSplitView` shows its columns side by side in a regular width (the sidebar 320 points
  wide unless `navigationSplitViewColumnWidth` says otherwise) and as one stack in a compact width, starting at
  `preferredCompactColumn`. `toolbar` items go in the navigation bar or the bottom toolbar; keyboard toolbars
  aren't shown, and `toolbarTitleMenu` and `toolbarOverflowMenu` are menus in the bar. Toolbar customization,
  minimization and vertical toolbars are accepted and do nothing. Menu-style pickers show a `UIMenu`; the wheel and
  inline styles show one too.
- **Apps and scenes.** `@main struct MyApp: App` starts the app through UIKit's application and scene delegates
  and shows the first `WindowGroup`; Android shows one window, so `openWindow` and `dismissWindow` do nothing,
  other window groups and the scene modifiers about window size and placement are kept and not used, and
  `Commands` are built and never shown. `scenePhase` follows the app's state. `onOpenURL` and
  `onContinueUserActivity` get the URLs and activities the scene delegate receives. `statusBarHidden`,
  `persistentSystemOverlays` (immersive mode) and `defersSystemGestures` reach the hosting controller.
- **Core Data.** `@FetchRequest` and `@SectionedFetchRequest` fetch from the environment's `managedObjectContext`
  (a context with no store, which finds nothing, until one is set) and fetch again when the context reports changed
  objects or the request's predicate, sort descriptors or section key path change. Changes aren't animated, whatever
  `animation` or `transaction` says. When a parent makes the view again, its initializer's request replaces changes
  made through `$property` or the results only if it differs from the one it gave before; format predicates and
  key-based sort descriptors made the same way count as the same, and ones made from closures only if they're the
  same objects. `sortDescriptors` reads back only `SortDescriptor`s that were set as such: Android's Foundation has
  no key-value coding to turn an `NSSortDescriptor` into one. As on iOS, a section is a run of neighbouring objects
  with the same identifier, so sort by it first.
- **Storage.** `@AppStorage` reads and writes `UserDefaults` (the `defaultAppStorage` store, or `.standard`) and
  updates the view when the value changes, in this view or elsewhere. `@SceneStorage` keeps its values for the
  life of the process only, as Android restores no scene state.
- **Search.** `searchable` puts a `UISearchController` in the navigation item inside a `NavigationStack`, and a
  search bar above the content elsewhere. Tokens, scopes, suggestions (shown as a menu), `isSearching`,
  `dismissSearch` and `searchFocused` work; the toolbar and activation behaviors are accepted and do nothing.
- **Dialogs.** `alert` and `confirmationDialog` for an item or an error show a `UIAlertController`, as the other
  forms do; dialog icons, severities and suppression toggles aren't shown. `inspector` is a sheet.
  `dismissalConfirmationDialog` asks before a sheet is swiped or backed away.
- **Focused values** are published while the view publishing them is on screen (there is no keyboard focus to
  follow), the latest publisher winning.
- **Drag and drop and files.** `onDrag`, `draggable`, `onDrop` and `dropDestination` use UIKit's in-app drag and
  drop. `fileImporter`, `fileExporter` (for `Transferable` items) and `fileMover` show the document picker. The
  file dialog options are macOS options and do nothing. `Transferable` and `TransferRepresentation` are there;
  document-based apps (`DocumentGroup`, `FileDocument`) aren't.
- **Not shown yet:** `swipeActions` (whose `onPresentationChanged` is then never called), `contextMenu`,
  `onScrollPhaseChange`, `symbolEffect` and `keyboardShortcut` are accepted and do nothing. `refreshable` puts its
  action in the environment's `refresh`, which a view can call, but nothing pulls to refresh. Gesture `inputKinds` matter only when they leave out direct touches, the only kind Android reports, and
  then the gesture never runs. Images' `variableValue` isn't drawn. `#Preview` and `@Previewable` expand to nothing, as previews
  don't run on Android (see [Previews](#previews)).
- **Menus and control groups.** `menuStyle(_:)` takes your own `MenuStyle`s, whose `makeBody(configuration:)` can
  show `Menu(configuration)`; the built-in styles show the platform's menu button. `ControlGroup`'s `.menu` and
  `.compactMenu` styles put the controls in a menu opened from the group's label, one per row (Android's menus can't
  put them side by side), and `.navigation` shows them side by side as borderless icons.
- **Date formats.** `.timer(countingDownIn:)`, `.timer(countingUpIn:)` and `.stopwatch(startingAt:)` write a clock
  (`4:59`, `1:04:59`, `0:05.32`), with hours only from an hour on (minutes go past 59 when `showsHours` is false).
  `.offset(to:)` writes months and years as weeks and days, as Android's Foundation can't name them in a length of
  time, and `.reference(to:)` names one field (the largest that isn't zero) and doesn't use `thresholdField`.
  `Text(timerInterval:)` shows the time when the view updates rather than counting by itself.
- **Controls.** `MultiDatePicker` and the graphical date picker style draw a plain month grid. `TextField`'s
  `selection:` initializers don't report the selection, and formatter initializers read text back only with
  number and date formatters. A collapsed `Section` hides its rows behind its header, which toggles it. Gauges, date
  pickers, group boxes, forms and the other styled controls read their style from the environment, where the style
  modifiers (`gaugeStyle(_:)` and the like) put it.
- **Not on Android:** Assistive Access, the camera capture and external accessory scenes, and Apple Pencil's
  preferred actions.
- **Rotors.** TalkBack has no rotors, so the `accessibilityRotor` modifiers (with entries, entry models, text
  ranges or a system rotor) and `accessibilityRotorEntry(id:in:)` return the view unchanged and never call the
  entries closure. `AccessibilityRotorEntry`, `AccessibilityRotorContent`, `AccessibilityRotorContentBuilder` (with
  `ForEach`, `Group`, `if`, `switch` and `for`) and `AccessibilitySystemRotor` are there, so views that add rotors
  compile and draw as on iOS. UIKit's custom rotors do reach TalkBack, as actions (see
  [Accessibility](#accessibility)).
- **Anchors.** `anchorPreference` and `transformAnchorPreference` give anchors in window coordinates, and `Anchor`
  values are rectangles and points as they were made, not converted to the reading view's space.
- **Transforms.** `transformEffect` and `projectionEffect` transform the view's drawing about its top-leading
  corner; a projection's perspective row is dropped. `rotation3DEffect` draws the rotated view flattened onto the
  screen, without perspective, so a turn about x or y only narrows the view along the other axis.
- **Feedback and hints.** `sensoryFeedback` plays Android haptics through UIKit's feedback generators (success,
  warning and error as notifications, the impacts as impacts and the rest as a selection change or an impact)
  when its trigger changes and its
  condition, if any, holds. `help` becomes the view's accessibility hint, as there is no pointer to hover with.
  `onContinuousHover` follows a mouse or stylus that hovers (`UIHoverGestureRecognizer`).
- **Settings kept in the environment.** `badgeProminence`, `buttonSizing`, `lineHeight`, `materialActiveAppearance`,
  `springLoadingBehavior`, `symbolColorRenderingMode`, `symbolVariableValueMode`, `textSelectionAffinity`,
  `toolbarTitleAlignment`, `allowedDynamicRange`, `writingToolsBehavior`, `listItemTint`, `containerShape`, the
  text alignment and writing direction strategies and `typesettingLanguage` set their environment values, which
  AndroidKit's own views don't read yet; the `Image` and `Text` forms return the view as it is.
  `typeSelectEquivalent`, `interactionActivityTrackingTag`, `hueRotation`, `backgroundExtensionEffect`, the text
  input border and formatting controls, `sliderThumbVisibility`, `scrollGestureAxisLock`, `scrollInputBehavior`,
  `copyable`, `cuttable`, `pasteDestination`, the tab view sidebar's header,
  footer and bottom bar, `searchDictationBehavior`, `paletteSelectionEffect` and the selection form of
  `contextMenu` are accepted and do nothing. `environment(\.undoManager)` is one `UndoManager` for the app.
- **Navigation transitions and tab bar behavior.** `navigationTransition` (`.automatic`, `.zoom`, `.crossFade`),
  `matchedTransitionSource`, `glassEffectTransition`, the symbol transitions, `tabBarMinimizeBehavior` and the tab
  bar placements are accepted; pushes and presentations use the standard transitions and the tab bar stays at the
  bottom.
- **`ConcentricRectangle`.** AndroidKit's containers have square corners, so a concentric corner takes its minimum
  radius, or none, and a fixed corner its radius.
- **Hover, split arrangements and other platforms' input.** `hoverEffect`, `hoverEffectDisabled` and
  `defaultHoverEffect` draw nothing (`HoverEffect` is a plain value), and `searchSelection` (the search field
  doesn't report its selection), the split arrangement and overlay arrangement modifiers and
  `containerCornerOffset` are accepted and do nothing. `textScale(.secondary)` draws
  text at the smaller sizes measured on iOS, in the same line height; between the measured sizes it interpolates,
  so a glyph run can be a fraction of a point wider or narrower than on iOS.
  TalkBack has no direct touch areas, drag and drop points, labeled pairs, linked groups or default focus, so
  those accessibility modifiers are accepted and do nothing too. `environment(\.rename)` is the action
  `renameAction(_:)` set.

### Previews

Xcode previews compile and are left out of the app: Android has no canvas to show them on. As on iOS, the preview
types are DeveloperToolsSupport's ([Previews.swift](Sources/DeveloperToolsSupport/Previews.swift)), which UIKit and
WidgetKit re-export (and SwiftUI through UIKit), and each framework declares the `#Preview` forms for its own
content:

- **UIKit** ([Previews.swift](Sources/UIKit/Implemented/App/Previews.swift)): a `UIView` or a `UIViewController`,
  optionally named, with traits, and with `arguments:`. A file that imports only UIKit can declare them.
- **SwiftUI** ([Macros.swift](Sources/SwiftUI/Core/Macros.swift)): a view, its body a `@ViewBuilder` (several views,
  `@Previewable` state), with traits (`.modifier` of a `PreviewModifier` too) and `arguments:`. `PreviewProvider`
  and the `preview*` view modifiers are there too.
- **WidgetKit** ([Previews.swift](Sources/WidgetKit/Previews.swift)): a widget `as:` a family (`.systemSmall`, …,
  `.accessoryInline`), with a `timeline:` of entries (`PreviewTimelineBuilder`) or a `timelineProvider:`.

Traits are `.defaultLayout`, `.sizeThatFitsLayout`, `.fixedLayout(width:height:)` (and with `depth:`), the four
orientations and `.assistiveAccess`.

DeveloperToolsSupport also has Xcode's library items ([Library.swift](Sources/DeveloperToolsSupport/Library.swift)):
`LibraryItem` with its categories, `LibraryContentBuilder` and `LibraryContentProvider`, whose `views` and
`modifiers(base:)` are empty unless the provider lists items. They're plain values, as Xcode reads them from the
source: a provider gives back what it lists, and an item's snippet is never run. `PreviewArguments` is there for
`#Preview(arguments:)` (not `Sendable`, as on iOS), and `ColorResource` and `ImageResource` compare and hash by name
and bundle.

**Limits:**

- **Previews never run.** `#Preview` expands to nothing: its arguments and body are type-checked, so a preview that
  doesn't compile on iOS doesn't here either, but none of it is in the app. `@Previewable` does nothing. Traits
  carry no value, and `PreviewRegistry` types are never looked for (the deprecated `preview` they have by
  default is an empty `Preview`). As on iOS, a widget preview's `timeline:` must list at least one entry.
- **Not provided:** `Preview`'s initializers (which the macro expansions call on iOS; WidgetKit's widget forms are
  there, kept by type only), `PreviewCamera`, the `__designTime*` functions Xcode's preview builds use, and the widget
  previews that need relevance or Live Activities, which WidgetKit doesn't have here.

### ObjectiveC

Android has no Objective-C runtime, so `#selector` doesn't compile and nothing can find a method by its name.
UIKit's target-action APIs take a target that adopts `SelectorPerforming` instead (see
[Selector.swift](Sources/UIKitFoundationShims/Selector.swift)). `ObjectiveC`'s macros write that conformance
from the class's methods:

- `#Selector(...)` stands in for `#selector(...)` and expands to `Selector("...")`, named as the Swift compiler
  names `@objc` members. The reference is type-checked, so a typo is a compile error.
- `@SelectorTarget` on a class writes `perform(_:with:)` and `responds(to:)` from the instance methods and
  properties in its body, and adopts `SelectorPerforming` and `SelectorResponding`.
- `@SelectorName("name:")` replaces `@objc(name:)`. `@objc(name:)` left in code shared with iOS is honoured too,
  also when it's kept for iOS inside `#if _runtime(_ObjC)`.
- `@SelectorName(sameAs: "load(data:)")` gives a method the selector of the method with that Swift name
  ("loadWithData:", and the bare "load"). A method in the class body that calls one declared in an extension
  forwards that one's selector, since `@SelectorTarget` can't see extensions.

Then target-action (`UIControl`, `UIBarButtonItem`, gesture recognizers, key commands, accessibility custom actions,
`CADisplayLink`) reaches the methods, and so do the selector forms of `NotificationCenter.addObserver`, `Timer`,
`Thread.detachNewThreadSelector(_:toTarget:with:)`, `Thread(target:selector:object:)` and
`perform(_:with:afterDelay:)`, which `ObjectiveC` adds, and `responds(to:)` on any `NSObject`. `objc_setAssociatedObject`,
`objc_getAssociatedObject` and `objc_removeAssociatedObjects` are there too. `#KeyPath(\CALayer.opacity)` stands in
for `#keyPath(CALayer.opacity)`, which needs the ObjC runtime, and gives the same string, "opacity".

`UIKit` doesn't re-export `ObjectiveC`, as iOS's UIKit and Foundation re-export Apple's. Its macros need swift-syntax, which would then be built (for the build
machine) by every app and test that imports UIKit, macros or not, and by UIKit's own builds; that costs minutes on a
clean build. A file that uses `#Selector` or `@SelectorTarget` changes anyway (`#selector` and `@objc` don't compile),
so adding `import ObjectiveC` there is part of the same edit. A target can also import it into all its files
for Android with `-import-module` (see [Importing a module into a whole target](#importing-a-module-into-a-whole-target)),
which leaves the files' imports as they are on iOS.

**Why the macros have names of their own.** `#selector`, `#keyPath`, `@objc` and `@IBOutlet` are built into the
compiler, which handles them before it looks for a macro: a macro of the same name, in an imported module or in the
same file, is never used, and without the Objective-C runtime they stay errors ("'#selector' can only be used with
the Objective-C runtime", "Objective-C interoperability is disabled", "'@IBOutlet' property cannot have non-'@objc'
class type"). The frontend's `-enable-objc-interop` doesn't help either: `#selector` then looks for `Selector` in
the `ObjectiveC` module itself (this one has it from UIKitFoundationShims, which the compiler doesn't follow), and
the generated code would need the Objective-C runtime, which Android's Swift runtime is built without; with a
`Selector` declared there, Swift 6.4.3's frontend crashes generating the code. So the macros are `#Selector`,
`#KeyPath` and `@SelectorTarget`, and code shared with iOS keeps the built-in spellings inside `#if _runtime(_ObjC)`.

**Why the module is called `ObjectiveC`.** It has Apple's module name, so `import ObjectiveC` (for associated objects,
say) is the same line on iOS and Android, and module-qualified names such as `ObjectiveC.objc_getAssociatedObject`
keep working. The difference from iOS: `canImport(ObjectiveC)` is true on Android too, wherever this module is in
the build (SwiftPM builds every module into one folder, so also in packages that don't depend on it). It no longer
tells whether there's an Objective-C runtime; `_runtime(_ObjC)` does, and is what code shared with iOS should check
(`#if _runtime(_ObjC)` around `@objc`, swizzling and other runtime calls). An `#if canImport(ObjectiveC)` that guards
only `import ObjectiveC` can stay. [ObjCMigrate](#migrating-objective-c-code) rewrites the other `canImport(ObjectiveC)`
conditions.

Some Interface Builder attributes compile without the Objective-C runtime and need no change: `@IBAction` on a
method that takes exactly one argument (`@IBAction func tapped(_ sender: UIButton)`; with none or two Swift reports
"@IBAction methods must have 1 argument"), `@IBInspectable`, `@IBDesignable` and `@IBSegueAction`. `@IBOutlet`
compiles only on a property of type `AnyObject` or `Any` (or an array of them), not on one of a class or protocol
type, which most outlets are.

**Migrating.** Import `ObjectiveC`, put `@SelectorTarget` on the class and drop `@objc`:

```swift
// iOS
class ProfileViewController: UIViewController {
    @objc func close() { dismiss(animated: true) }
    @objc(legacyTap:) func tapped(_ gesture: UITapGestureRecognizer) { /* ... */ }

    override func viewDidLoad() {
        super.viewDidLoad()
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }
}

// Android
import ObjectiveC

@SelectorTarget
class ProfileViewController: UIViewController {
    func close() { dismiss(animated: true) }
    @SelectorName("legacyTap:") func tapped(_ gesture: UITapGestureRecognizer) { /* ... */ }

    override func viewDidLoad() {
        super.viewDidLoad()
        closeButton.addTarget(self, action: #Selector(close), for: .touchUpInside)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #Selector(tapped(_:))))
    }
}
```

| iOS | Android (`ObjectiveC`) |
| --- | --- |
| `#selector(handleTap(_:))` | `#Selector(handleTap(_:))`, giving `Selector("handleTap:")` |
| `#selector(getter: prop)`, `#selector(getter: MyType.prop)` | `#Selector(getter: prop)`, `#Selector(getter: \MyType.prop)` (a key path for an instance property named through its type) |
| `#selector(setter: title)` | `#Selector(setter: title)`, giving `Selector("setTitle:")` |
| `@objc func close()` | `func close()` in a `@SelectorTarget` class |
| `@objc(legacyTap:) func tapped(_:)` | `@SelectorName("legacyTap:") func tapped(_:)` |
| `#keyPath(CALayer.opacity)`, `#keyPath(UIView.layer.cornerRadius)` | `#KeyPath(\CALayer.opacity)`, `#KeyPath(\UIView.layer.cornerRadius)`, giving the same strings |

Names follow the compiler's rules: the first argument label is capitalised after "With" (`load(data:)` is
`loadWithData:`), except when the label's first word or the base name's last word is a preposition, which leaves
"With" out (`move(to:)` is `moveTo:`, `value(forKey:)` `valueForKey:`, `scrollTo(point:)` `scrollToPoint:`).

A method can be performed when it takes nothing, or takes the sender first and nothing else that needs a value:
later parameters must be optional (they get nil) or have defaults. The sender is cast to the first parameter's type
with `as?`; `Any` and `Any?` take it as it is, optional parameters accept nil, and `Notification` and
`NSNotification` convert either way. Overloads by sender type are tried most specific first. A setter (`setTitle:`)
assigns the cast sender; a getter is only reported by `responds(to:)`, since its value can't be returned. A
subclass marked `@SelectorTarget` overrides its superclass's methods and passes on the selectors it doesn't know.

In the Swift 6 language mode, a main-actor class (any `UIResponder` subclass) declares
`@preconcurrency SelectorResponding` in its inheritance clause, and the macro adds the rest itself:

```swift
@SelectorTarget
class ProfileViewController: UIViewController, @preconcurrency SelectorResponding { /* ... */ }
```

`@SelectorTarget(preconcurrency: true)` does the same without naming the protocol, for code shared with iOS, where
`SelectorResponding` doesn't exist and the attribute sits inside `#if !_runtime(_ObjC)`.

The Swift 5 mode needs nothing extra. In a class that isn't main-actor isolated, a `@MainActor` member is called
through `MainActor.assumeIsolated`, so its selector arriving off the main thread stops the app, the same check that
`@objc` thunks make in the Swift 6 mode on iOS.

`SelectorDispatch.failureHandler` hears of selectors that go wrong: unknown ones (iOS stops with "unrecognized
selector"), a nil or wrong-typed sender for a non-optional parameter, and calls that can't be made. Its default
writes to standard error, which logcat doesn't show, so set your own, e.g. one that writes through `Logger`.

**Limits:**

- **swift-syntax may see AndroidKit's `os`.** swift-syntax's SwiftSyntaxBuilder, which the macros use, imports
  `os` under `#if canImport(os)`, and SwiftPM puts every module of a build in one folder. In a build that also builds
  AndroidKit's `os` for the same machine (a Linux `swift test`, say), whether that check is true depends on which
  module finished first, and SwiftSyntaxBuilder has no build edge to `os`, so an incremental build can fail once and
  pass when run again. The macro library declares every swift-syntax product it loads (SwiftParser included), so
  its own edges are complete; the race is in swift-syntax's. Setting `SWIFT_BUILD_SCRIPT_ENVIRONMENT=1` in the
  environment of the build makes swift-syntax's manifest leave the `os` import out
  (`SWIFTSYNTAX_NO_OSLOG_DEPENDENCY`), at the cost of turning on swift-syntax's internal assertions, which slow the
  macros down; it isn't shown to remove every such failure.
- **Only the class body is read.** `@SelectorTarget` doesn't see methods declared in extensions and can't be put on
  an extension: move `@objc` methods from extensions into the class. Its conformances go in an extension at file
  scope, so a marked class nested in another type can't be `private` (make it `fileprivate`), and neither can a type
  it's nested in. A subclass of a hand-written
  `SelectorPerforming` class whose `perform` is in an extension can't be marked, as that `perform` can't be
  overridden.
- **What's left out.** Generic, `async`, throwing, static and unavailable methods, ones whose first parameter is
  variadic, `inout` or `some`, ones with a later parameter that's neither optional nor defaulted (such as a
  non-optional `UIEvent`), properties without a type annotation, and `get async` or `get throws` getters. They warn
  only when they have `@SelectorName` or `@objc(...)`; otherwise their selector is reported as unrecognized when it
  arrives.
- **A wrong sender isn't passed.** iOS would call the method anyway; here it isn't called, and the failure handler
  hears of it.
- **Names.** A bare `#Selector(name)` gives only the base name. Generated tables accept it when one method has that
  base name, but write the labels when comparing selectors (`removeTarget`, `canPerformAction`). Names never get
  "AndReturnError:" or "error:" for throwing methods. Overrides of UIKit methods declared in Objective-C answer to
  the Swift spelling (`touchesBegan:with:`, not `touchesBegan:withEvent:`); add `@SelectorName` with the iOS name
  where it has to match.
- **`perform(_:)` and `perform(_:with:)` return nothing**, where iOS returns `Unmanaged<AnyObject>!`. The result can't
  come back through `perform(_:with:)`, and an `Unmanaged` that's always nil would compile and then crash in
  `takeUnretainedValue()`. `_ = target.perform(selector)` compiles either way; code that uses the result doesn't
  compile, which shows where it needs changing. They exist only on selector targets, not on every `NSObject`.
- **`responds(to:)` and `perform` on `AnyObject`.** iOS lets code call any `@objc` method on an `AnyObject`
  (`target.responds(to: action)` with `target` typed `AnyObject`); Swift without the ObjC runtime doesn't. Cast first: `(target as? NSObjectProtocol)?.responds(to:)` or `selectorTarget(_:responds:)`. Class
  methods (`SomeClass.responds(to:)`, `instancesRespond(to:)`) aren't provided.
- **Responder chain.** In `sendAction(_:to: nil, ...)`, UIKit gives the action to the first responder that adopts
  `SelectorPerforming`, whether or not it handles it. Override `canPerformAction(_:withSender:)` with
  `responds(to:)` where a responder shouldn't take actions it doesn't handle.
- **`NotificationCenter`.** `addObserver(_:selector:name:object:)` needs a `SelectorPerforming` observer; others are
  reported and not registered. The observer isn't retained, and is dropped once it's gone. Remove it with the new
  `removeObserver(_: AnyObject)` and `removeObserver(_: AnyObject, name:object:)` overloads: an observer typed `Any`
  reaches Foundation's own, which only knows block tokens, and leaves the registration in place. Cast it to
  `AnyObject` or call `removeSelectorObservers(_:)`.
- **`Timer`.** The target gets the timer and is retained until a one-shot timer fires or a timer run from the main
  queue is invalidated. On the main thread, `scheduledTimer` runs from the main dispatch queue (Android's main thread
  runs Android's looper, not a `RunLoop`) and checks `isValid` and `fireDate` at least every 0.25 s, so invalidating,
  or moving `fireDate` to pause and resume, takes effect within that time. On Android, so does a timer made with an
  initializer on the main thread, from the moment it's made: `RunLoop.current.add(timer, forMode:)` afterwards, as iOS
  code does, changes nothing (Foundation's `add` can't be replaced), so the mode is ignored, a timer that's never added
  fires anyway, and one made on the main thread and added to another thread's run loop fires on both. If something
  runs the main `RunLoop` too, it and the queue don't fire the same fire date twice. Elsewhere (Linux), such timers wait
  for a run loop, as on iOS. A repeating timer made with an initializer off the main thread and invalidated while its
  target holds it keeps the target alive until the timer is released. `userInfo` stays nil (Foundation's is
  read-only): read `selectorUserInfo`.
- **Threads.** `detachNewThreadSelector(_:toTarget:with:)` and `Thread(target:selector:object:)` need a
  `SelectorPerforming` target; others are reported to the failure handler, and the thread does nothing.
- **Delayed perform.** `perform(_:with:afterDelay:)` uses the main queue on the main thread and the current run loop
  elsewhere; run-loop modes are ignored. `cancelPreviousPerformRequests` matches arguments with `==` for hashable
  values and by identity for objects. `performSelector(onMainThread:...)` works, and `perform(_:on:...)` for the
  main and current threads; another thread is reported and the call runs on a background queue.
- **Associated objects** are kept in a locked table keyed by the object's identity, with a weak reference to the
  owner, so a new object at a reused address never sees a dead one's values. Values are released when the table
  next notices the owner is gone, not at its `deinit` (they can still be read and cleared there), and each entry
  holds its owner's memory, not the object, until then. `OBJC_ASSOCIATION_ASSIGN` holds objects weakly, so they read
  as nil once deallocated, where iOS leaves a dangling pointer. `COPY` uses `NSCopying` when the value adopts it.
  Value-type owners are ignored.
- **`#KeyPath`** takes a key path with its root type (`\CALayer.opacity`), where `#keyPath` took a dotted name. In
  `\Module.Type.property`, the capitalised names before the last are taken for the module and type and left out, as
  the macro can't tell them from properties. The string joins the Swift names, so a property ObjC declares with
  `getter=` gives its Swift name: `#KeyPath(\CALayer.isHidden)` is `"isHidden"`, where `#keyPath(CALayer.isHidden)`
  is `"hidden"` on iOS. QuartzCore's animation keys take both, but code comparing the string with an observed key
  path or passing it to `value(forKey:)` on its own objects should use the ObjC name.
- **Not provided:** method swizzling (`method_exchangeImplementations`, `class_addMethod`), and the runtime's
  introspection (`class_copyPropertyList`, `class_copyMethodList`). Key-value coding and observing are in
  [Key-value coding and observing](#key-value-coding-and-observing).

### Migrating Objective-C code

[ObjCMigrate](Tools/ObjCMigrate) rewrites an app's Swift so that it compiles without Objective-C interop, against
[ObjectiveC](#objectivec). It's a separate package built on swift-syntax, like the stub generator, and runs
on the Mac or in the container. It reads every file it's given before changing any, since a `#selector` in one file
can make a class in another a selector target:

```sh
make objc-migrate SOURCES=Sources/MyApp ARGS=--dry-run       # print the change as a diff
swift run -c release --package-path Tools/ObjCMigrate objc-migrate Sources/MyApp   # rewrite in place
```

`--output <dir>` keeps a migrated copy of the files there instead (see
[Migrating at build time](#migrating-at-build-time)), `--check` exits with 1 if anything would change, and
`--report <file>` writes the counts and findings as JSON. `--no-imports` adds no `import ObjectiveC` to the
files, for a target that imports it with `-import-module` (see
[Importing a module into a whole target](#importing-a-module-into-a-whole-target)); by default each file that needs
the module gets the import. It prints what it couldn't migrate, by file and line,
then a summary, on standard error, so the `--dry-run` diff on standard output applies with `git apply` or `patch`.
Running it again changes nothing, and reports the same findings.

By default (`--mode shared`) the files keep building for iOS: what only iOS needs stays inside
`#if _runtime(_ObjC)`, and what only Android needs goes inside `#if !_runtime(_ObjC)` (`import ObjectiveC`
needs no `#if`, as iOS has a module of that name too). First, each `canImport(ObjectiveC)` in an `#if` condition
becomes `_runtime(_ObjC)`, except in an `#if` that only imports `ObjectiveC`, since `canImport(ObjectiveC)` is true
on Android here (see [ObjectiveC](#objectivec)). `--mode android` writes a
copy that only the Android build uses, without either. Each `#if` clause is weighed for Android (where
`os(Android)` is true and `os(Linux)`, `_runtime(_ObjC)`, `targetEnvironment(simulator)` and the Apple
platforms are false) and for the Apple platforms (where `_runtime(_ObjC)` is true, and which of them it is
isn't known). Code that only the Apple platforms compile (`#if os(iOS)`, `#if _runtime(_ObjC)`), or none
(`#if os(Linux)`), is left as it is; code that only Android compiles (`#if os(Android)`,
`#if !_runtime(_ObjC)`) gets the Android forms; and code both may compile (`#if !os(macOS)`,
`#if !targetEnvironment(macCatalyst)`, `#if !os(Linux)`, the `#else` of `#if os(iOS)`, `#if DEBUG`) is treated as
shared.

| iOS | Shared (the default) | `--mode android` |
| --- | --- | --- |
| `@objc`, `@objc(name:)`, `@objcMembers`, `@nonobjc` | Kept inside `#if _runtime(_ObjC)` (nested in an `#if` among the attributes, as in `#if DEBUG @objc #endif`). | Removed. `@objc(name:)` on a selector target's method becomes `@SelectorName("name:")`. |
| `#selector(...)`, `#keyPath(Type.path)` | The statement or member that holds it is written twice: with `#selector` under `#if _runtime(_ObjC)`, with `#Selector` (or `#KeyPath(\Type.path)`) under `#else`. A method with a name of its own (`@objc(refreshNow:)`) is named by it, `Selector("refreshNow:")`, as `#selector` names it on iOS. | `#Selector`, `#KeyPath`, `Selector("refreshNow:")`. |
| A class whose method a `#selector` names, `@objc` or made so by satisfying an `@objc` protocol's requirement | `@SelectorTarget` inside `#if !_runtime(_ObjC)`, with `preconcurrency: true` on main-actor classes. A `private` class nested in another type becomes `fileprivate` (directly in a `private` or `fileprivate` extension, it loses its `private`, as `fileprivate` there would be redundant), in one form for both platforms: the macro's extension is at file scope, where a `private` nested type can't be named. | `@SelectorTarget`; a nested `private` class becomes `fileprivate` the same way. |
| That method declared in an extension | A private forwarder in the class body, with `@SelectorName(sameAs:)` (or the method's own `@SelectorName("name:")`), inside `#if !_runtime(_ObjC)`. | The forwarder. |
| `@objc protocol` | `@objc` kept inside `#if _runtime(_ObjC)`, with `AnyObject` added when nothing else makes it class-bound. | A plain protocol, made `AnyObject` the same way. |
| An `@objc protocol` with `optional` requirements | Written twice: as it was under `#if _runtime(_ObjC)`, and under `#else` as a plain protocol whose optional requirements get defaults in an extension. | The plain protocol and its defaults. |
| `delegate?.method?(x)`, `delegate!.method!(x)` | The statement is written twice: as it was for iOS, and `delegate?.method(x)` (for a requirement that returns a value, `(try? delegate?.method(x))`) for Android. | `delegate?.method(x)`, `(try? delegate?.method(x))`. |
| `@IBOutlet`, and `@IBAction` on methods without exactly one argument | Kept inside `#if _runtime(_ObjC)`; private outlets, `@IBInspectable` properties and actions become internal, as `ibcodegen strip-outlets` makes them (those in a private extension move to one without the modifier). | Removed, as `ibcodegen strip-outlets` does. |
| `@IBAction` on a method with one argument, `@IBInspectable`, `@IBDesignable`, `@IBSegueAction` | Left as they are, as Android compiles them; a `private` method or property among them becomes internal, for the code IBCodegen generates. Such a method stays one that `#selector` names, so its class still becomes a selector target. | The same. |
| `@objc dynamic var` | A `didSet` that announces the change with `KeyValueObservers.didChange`, on Android only. | The same, without `#if`. |
| `Timer`, `NotificationCenter` and `Thread` with selectors, `perform(_:with:afterDelay:)`, `cancelPreviousPerformRequests`, associated objects | `import ObjectiveC`, which has them (none with `--no-imports`). | The same. |

Swift has no `#if` inside an expression, so a statement with a `#selector`, or with a call of an optional
requirement, is written twice; attributes and members can be wrapped by themselves. On iOS the protocols stay
`@objc`, so outlets typed by them, `NSHashTable`, `#selector(Protocol.method)` and Objective-C callers keep working.

An optional requirement that returns nothing gets an empty default. One that returns a value is declared `throws`,
which an implementation that doesn't throw still satisfies; its default throws `CocoaError(.featureUnsupported)`,
and calls through the protocol become `try?`, nil when the conformer lacks it, as the optional call was. An optional
property of an optional type defaults to nil; one of another type becomes `{ get throws }`.

**Limits:**

- **Targets are found by name.** A `#selector(name)` written in a class is looked for in that class and its
  superclasses among the files given, and one written outside a class in every class with an `@objc` method of that
  name (or one that satisfies a requirement of an `@objc` protocol the class adopts). One that names no method of
  the app's is reported, unless the app has a method of that name without `@objc` (an override of a framework
  method, which AndroidKit's class answers to). Selectors made from strings (`Selector("name:")`) don't make a class
  a target: add `@SelectorTarget` by hand.
- **Optional calls are told from closure properties by the receiver's declared type.** When a closure property
  of the app's has the name of an optional requirement, `x?.name?(a)` is only rewritten when `x` is a property of
  the enclosing class (or a superclass) typed by the protocol; with another receiver it's reported.
  Methods of a framework class's extension (`extension UIViewController`) are forwarded from the class that uses the
  selector on `self`; with another target they're reported.
- **Forwarders** are reported instead of written for `private` methods declared in another file, and for `async`,
  throwing, generic and variadic ones, which `@SelectorTarget` can't call.
- **Overriding extension methods.** Without Objective-C, a method declared in an extension can't be overridden. Such
  overrides are reported, not moved: move the method into the class body.
- **Optional requirements behave differently** in three cases, each reported: a superclass that adopts the protocol
  without a requirement makes calls through the protocol reach the default, not a subclass's implementation; a check
  with `responds(to:)` or `!= nil` no longer tells whether the conformer implements it; and an optional settable property of a type that isn't
  optional becomes required. Reading a `{ get throws }` property through the protocol needs `try?` by hand.
- **Edits to shared code** that holds a selector have to be made in both copies. The closure APIs (`UIAction`,
  `addAction(_:for:)`) avoid the copies.
- **Reported, not migrated:** method swizzling (`method_exchangeImplementations` and the rest), the runtime's
  introspection (`class_copyPropertyList`, `NSClassFromString`, `object_getClass`), `@convention(block)`,
  `@NSManaged`, uses of `perform(_:)`'s result, `#keyPath` without a type, and computed or `lazy` `dynamic`
  properties, whose changes key-value observing on Android only hears of when announced (see
  [Key-value coding and observing](#key-value-coding-and-observing)).
- **Main-actor classes** are recognized by their superclass (UIKit's views, controllers, bar items, gesture
  recognizers) or `@MainActor`. `--no-preconcurrency` writes plain `@SelectorTarget`, which is enough in the Swift 5
  language mode.

#### Migrating at build time

An app that keeps building for iOS from the same sources has two ways to use the tool. Shared mode, in place,
changes the iOS sources themselves: every outlet, `@objc` and `#selector` gets an `#if`, which is most of the change
an app's history then shows. The other way, recommended when the iOS sources should stay as they are, leaves them
alone and migrates a copy for the Android build only, each time it builds:

```sh
objc-migrate --mode android --no-imports --output .build/objc --base . Sources/App Sources/AppKit
make objc-migrate MODE=android OUTPUT=.build/objc BASE=. SOURCES="Sources/App Sources/AppKit" ARGS=--no-imports
```

The Android targets then compile the copy (`.build/objc/Sources/App`, …), and the iOS project the sources, which
keep only the changes a person made for Android: code iOS doesn't compile goes in `#if os(Android)`, and iOS-only
code in `#if !os(Android)` (the tool leaves code that only one platform compiles as that platform needs it).

- **The copy** holds every Swift file under `--output`, at its path relative to the folder it was found in, or to
  `--base` when there are several (two files that would land on one path are refused). Each is what an in-place
  `--mode android` run leaves, migrated or not. Nothing else is copied: point the target's resources and other
  files at the sources.
- **Runs are incremental.** `<dir>/.objc-migrate.json` records each source's and copy's hash, the options and the
  tool. When none of them changed, a run does nothing but print the last run's findings and summary, in about a
  second for a few thousand files. Otherwise every file is migrated again (a change in one file can change
  another's migration), but only the copies whose text changed are written, so the build's own checks see the
  others as unchanged. Copies the last run wrote whose sources have gone are removed, with the folders they leave
  empty; files the manifest doesn't list are left alone. A copy edited by hand is written again.
- **Keep the copy out of the sources** (`--output` inside a folder given, or one where the copies would overwrite
  the sources, is refused) and out of version control. A
  build step before the Swift build runs it: in a Makefile, a rule the build target depends on; with SwiftPM, a
  symbolic link from the target's folder to the copy, or `path:` set to it.
- **Give [IBCodegen](#interface-builder-files) the copy** (`--swift-sources <Module>=<copy>`), not the sources: it generates
  the same code from it as from sources migrated in place, as the copy's outlets and actions are internal. From the
  sources, a private outlet that another module's document connects is left out, with a warning.

### Key-value coding and observing

On iOS every `NSObject` has these through the ObjC runtime. Here [KeyValueCoding.swift](Sources/UIKitFoundationShims/KeyValueCoding.swift)
and [KeyValueObserving.swift](Sources/UIKitFoundationShims/KeyValueObserving.swift) provide them from what Swift can
see. They're in UIKitFoundationShims, which `UIKit` and `ObjectiveC` both re-export, so either import brings
them, with iOS's names and signatures:

- `responds(to:)` on any `NSObject` (and `NSObjectProtocol` value). Selector targets answer from their table; other
  `SelectorPerforming` objects answer true; UIKit's views know a few getters (cells' `contentView`); and every object
  answers to `NSObject`'s own selectors and to `encode(with:)`, `copy(with:)` and `mutableCopy(with:)` when it adopts
  `NSCoding`, `NSCopying` or `NSMutableCopying`. The `responds(to:)` `@SelectorTarget` writes falls back to the same
  checks, so the answer doesn't depend on the receiver's static type.
- `value(forKey:)`, `value(forKeyPath:)`, `setValue(_:forKey:)` and `setValue(_:forKeyPath:)`. Reading finds stored
  properties by reflection, in the class and its superclasses, private ones too (and `_name` for `name`), and goes
  through structures in a key path. Setting goes through a selector target's setter (`@SelectorTarget` writes
  `setTitle:` for each `var` with a type annotation). `KeyValueCodingUndefinedKeys` stands in for overriding
  `value(forUndefinedKey:)` and `setValue(_:forUndefinedKey:)`. Foundation's containers use their own key-value
  coding, as on iOS: `UserDefaults` reads and sets (or, for nil, removes) the default, `NSDictionary` reads and
  `NSMutableDictionary` sets the entry, and `NSArray` reads each element's value into an array and sets the key on
  every element.
- `observe(\.keyPath, options:changeHandler:)`, returning an `NSKeyValueObservation` that ends the observation when
  it's invalidated or released, and `addObserver(_:forKeyPath:options:context:)` with
  `observeValue(forKeyPath:of:change:context:)`, which `UIResponder` declares so view and view controller subclasses
  override it as on iOS. `NSKeyValueObservingOptions`, `NSKeyValueChangeKey` and `NSKeyValueObservedChange` are iOS's.
- An object announces a change with `KeyValueObservers.didChange(_:key:from:to:)`, or `didChangeValue(forKey:)`, which
  reads the new value with `value(forKey:)`. UIKit announces `UIScrollView`'s `contentOffset` and `contentSize`.

**Limits:**

- **Only announced changes are observed.** iOS observes any `@objc dynamic` property by changing the object's class
  at run time; here an object has to announce its changes, and UIKit announces only the scroll view's offset and
  content size. Observing anything else compiles but never hears of a change. Other frameworks' objects (players,
  operation queues) announce nothing.
- **Key paths are re-read.** `observe(\.x)` can't tell which key a Swift key path names, so on every announcement for
  the object it reads its key path again, and calls the handler when the value differs from the last one it saw
  (any announcement, for values that aren't `Equatable`). `addObserver(_:forKeyPath:...)` matches the announced key
  exactly: a dotted key path isn't followed.
- **Notifications** come on the thread that announced, after the change. `willChangeValue(forKey:)` sends the
  `.prior` notifications of `addObserver(_:forKeyPath:...)` observers and reads the old value
  `didChangeValue(forKey:)` then sends; `observe(\.x)` handlers get no prior notification, as their key isn't known.
  In an
  `Operation` subclass the pair is Foundation's own (Android's Foundation declares it on `Operation`), which tells
  these observers nothing. Collection
  mutations (`indexes`, `mutableArrayValue(forKey:)`) aren't observed. The change dictionary holds values as their own
  type (`CGSize`), where iOS boxes them in `NSValue`; `as? CGSize` works on both.
- **Observers** of `addObserver(_:forKeyPath:...)` need `observeValue(forKeyPath:of:change:context:)` to be reachable:
  responders override it; any other class adopts `KeyValueObserving` (an `NSObject` subclass can't `override` it, as
  `NSObject` here has no such method). Observers aren't retained, and removing one that isn't registered does nothing
  (iOS raises an exception).
- **Key-value coding** reads stored properties only: computed ones, and setting anything on an object that isn't a
  selector target, go to `KeyValueCodingUndefinedKeys` or `KeyValueCoding.undefinedKeyHandler` (where iOS raises
  `NSUnknownKeyException`), and read as nil. Private keys of UIKit's classes that iOS code sometimes sets aren't
  known. A lazy property reads as nil until it's first used, and a property-wrapper property (`@Published var
  name`) reads as its wrapper (`Published<String>`), not its value. Foundation classes other than `UserDefaults`,
  `NSDictionary` and `NSArray` are read by reflection like any other object, which rarely finds what iOS would.
  There are no collection operators (`@count`, `@sum`), no `@`-prefixed dictionary keys, and no class-object KVC
  (`SomeClass.value(forKey:)`).
- **Declared on `NSObjectProtocol`**, not as overridable `NSObject` methods, so a class can declare its own
  `responds(to:)` or `value(forKey:)` (as `@SelectorTarget` does) without `override`; code that writes `override`
  for them doesn't compile. A class that adopts `SelectorResponding` must write `responds(to:)` itself.

### CommonCrypto

`import CommonCrypto` gives CommonCrypto's C API, as a C module whose functions are written in Swift on
[swift-crypto](https://github.com/apple/swift-crypto) ([Sources/CommonCryptoSupport](Sources/CommonCryptoSupport)), so
iOS code that calls it with raw pointers compiles unchanged:

- `CCCrypt` with AES (`kCCAlgorithmAES`, `kCCAlgorithmAES128`) and 128-, 192- or 256-bit keys, in CBC mode (the
  default; a null IV is all zeros) through `AES._CBC`, or ECB (`kCCOptionECBMode`) through swift-crypto's AES block
  function, with or without `kCCOptionPKCS7Padding`. The status codes are iOS's: `kCCBufferTooSmall` (with the size
  needed in `dataOutMoved`), `kCCAlignmentError`, `kCCDecodeError` for bad padding
  (and for decrypting nothing with padding), `kCCKeySizeError`.
- `CC_MD5`, `CC_SHA1`, `CC_SHA256`, `CC_SHA384` and `CC_SHA512`, with their `_DIGEST_LENGTH` constants.
- `CCHmac` with SHA-1, MD5, SHA-256, SHA-384 and SHA-512, and `CCRandomGenerateBytes`.
- On Android, `bzero` and `bcopy`, which code calling CommonCrypto often uses on its key buffers and which come with
  Darwin on iOS. Android's C library defines them as function-like macros that Swift can't call, so the CommonCrypto
  header declares them as inline functions. On Linux they're glibc's.

It's a C module rather than a Swift one so that swift-crypto's own `#if canImport(CommonCrypto)` can't see it in the
shared build folder, which would make swift-crypto call it (see [CryptoKit](#cryptokit)'s limits for the same
problem).

**Limits:**

- **AES only.** DES, 3DES, CAST, RC4, RC2 and Blowfish return `kCCUnimplemented`.
- **One-shot calls only.** There's no `CCCryptorCreate` / `CCCryptorUpdate` / `CCCryptorFinal`, no incremental
  digests (`CC_SHA256_Init` and the like), no `CCHmacInit`, no key derivation (`CCKeyDerivationPBKDF`) and no GCM or
  CTR modes. Use CryptoKit for those.
- **No SHA-224.** swift-crypto lacks it: there's no `CC_SHA224`, and `CCHmac` with `kCCHmacAlgSHA224` writes nothing.
- **Copies.** Input and output are copied through Swift arrays, so `CCCrypt` uses about twice the data's size in
  memory; `dataIn` and `dataOut` can be the same buffer.
- **`bzero` and `bcopy` come with `import CommonCrypto`** on Android, not with `import Foundation`: a file that
  calls them without importing CommonCrypto still doesn't compile there.
- **Edge statuses** (a null key, an unknown option bit) are this module's choice and may differ from iOS's.

### zlib

`import zlib` gives the C library's API (`compress2`, `uncompress`, `deflate`, `inflate` with `z_stream`, `crc32`,
`adler32`, `Bytef`, `Z_OK` and the rest), as on iOS. On Android the module re-exports the Android SDK's `zlib` module,
over the NDK's libz; on Linux it re-exports the system's zlib through the `CZlib` module map, which needs the zlib
headers (`zlib1g-dev` on Debian and Ubuntu).

**Limits:**

- **The library's version is the platform's**, not iOS's (`zlibVersion()` differs), and the module is the C API only.
  Apple's `Compression` C API is the `Compression` product (see [Compression](#compression)).

### Compression

`import Compression` gives Apple's C API with the names, types and raw values Swift sees on iOS:
`compression_algorithm` and its `COMPRESSION_*` constants, the buffer calls (`compression_encode_buffer`,
`compression_decode_buffer` and their scratch sizes) and the stream calls (`compression_stream`,
`compression_stream_init`, `compression_stream_process` with `COMPRESSION_STREAM_FINALIZE`,
`compression_stream_destroy`, and the `COMPRESSION_STATUS_*` results), so the usual loop over a fixed output buffer
compiles and runs unchanged. Their results are discardable, as C functions' are in Swift, so
`defer { compression_stream_destroy(&stream) }` builds without a warning. `COMPRESSION_ZLIB` is raw DEFLATE (RFC 1951, no zlib header or checksum), as on iOS,
written and read with the platform's zlib at iOS's level 5, so data compressed on either platform decompresses on
the other.

The Swift API is there too: `Algorithm` (`.zlib`, `.lzfse`, …, with the C constants as raw values),
`FilterOperation`, `FilterError`, `OutputFilter` (data written to it in any pieces comes out of its closure in
chunks of up to `bufferCapacity` bytes, then `nil` when it's finalized, by `finalize()` or by writing `nil` or empty
data) and `InputFilter` (reads its input from a closure and hands out `readData(ofLength:)` pieces, `nil` at the end).
They run on the stream calls. Writing after `finalize()` throws `FilterError.invalidState`, and input that isn't valid
or stops short throws `FilterError.invalidData`.

**Limits:**

- **Only `COMPRESSION_ZLIB` works.** LZFSE, LZ4 (and `COMPRESSION_LZ4_RAW`), LZMA, Brotli, LZBITMAP, and iOS 27's
  buffer-only `COMPRESSION_LZRAVEN` and `COMPRESSION_LZMESH` are Apple's own formats or need libraries Android
  doesn't ship: `compression_stream_init` returns `COMPRESSION_STATUS_ERROR` for them and the buffer calls return 0,
  as iOS does for an algorithm it doesn't know, and making a filter with them throws `FilterError.invalidState`.
- **`NSData.compressed(using:)` and `decompressed(using:)`** (Foundation's) aren't provided.
- **The scratch buffers aren't used.** The scratch sizes are 0 and zlib allocates its own state, so a buffer call
  allocates memory where iOS's wouldn't.
- **The encoder's output isn't byte-for-byte iOS's**, though it's valid DEFLATE at the same level.

### GLKit

`import GLKit` gives GLKit's math, which is plain Swift and works the same on Android: `GLKVector2`, `GLKVector3`,
`GLKVector4`, `GLKMatrix2`, `GLKMatrix3`, `GLKMatrix4` and `GLKQuaternion` with their named fields (`x`, `r`, `s`,
`m00`, `m30`, ...) over the same storage (`v`, `m`, `q`), and all their functions: arithmetic, dot and cross
products, normalizing, interpolation, matrices made from rows, columns, quaternions, rotations, scales, translations,
perspective, frustum, orthographic and look-at projections, inverses, products with vectors and vector arrays,
`GLKMathProject` and `GLKMathUnproject`, `GLKQuaternionSlerp`, the `NSStringFromGLK...` descriptions,
`GLKMathDegreesToRadians` and `GLKMathRadiansToDegrees`. `GLKMatrixStack` (`GLKMatrixStackCreate`, push, pop,
load, multiply, translate, scale, rotate and the inverse and normal matrices of the top) builds transforms for a
scene's hierarchy. Matrices are column-major, as on iOS.

It also draws with OpenGL ES, on the `OpenGLES` module, which GLKit re-exports as on iOS. `EAGLContext(api:)` and
`EAGLContext(api:sharegroup:)` make an EGL context (`.openGLES2` or `.openGLES3`; contexts in one `EAGLSharegroup`
share textures and buffers), `EAGLContext.setCurrent(_:)` makes it current on the thread, and the `gl...` calls and
`GL_...` constants are the NDK's OpenGL ES 3.0 ones. `GLKView` draws into its own framebuffer in the context
(the color, depth, stencil and 4x multisample formats it's asked for), calls `draw(_:)` or its delegate's
`glkView(_:drawIn:)` with the framebuffer bound, and shows the result in a `TextureView` that AndroidKit keeps
over the view on screen, as it does a web view or a video ([GLSurfaceBridge.java](Android/java/com/soumyamahunt/androidkit/GLSurfaceBridge.java)).
`display()`, `setNeedsDisplay()` (when `enableSetNeedsDisplay` is on), `bindDrawable()`, `deleteDrawable()`,
`drawableWidth` and `drawableHeight` (in pixels, by `contentScaleFactor`) and `snapshot` (the drawing read back as a
`UIImage`) work as on iOS. `GLKViewController` makes a `GLKView` its view and its delegate, and while it's on screen
runs a `CADisplayLink` at `framesPerSecond` (`preferredFramesPerSecond` rounded to a divisor of the screen's rate):
each frame calls its delegate's `glkViewControllerUpdate(_:)` (or the subclass's `update()`) and then displays the
view, with `isPaused`, `framesDisplayed`, the `timeSince...` intervals and `pauseOnWillResignActive` and
`resumeOnDidBecomeActive`. `GLKTextureLoader` loads files, URLs, asset names, data and `CGImage`s (and six faces as a
cube map) into 2D textures in the current context, or in a sharegroup's with the completion-handler and async
calls, with the `GLKTextureLoaderGenerateMipmaps`, `GLKTextureLoaderOriginBottomLeft`,
`GLKTextureLoaderApplyPremultiplication` and `GLKTextureLoaderSRGB` options, and `GLKTextureInfo` describes the
result.

The effects draw OpenGL ES 1's fixed-function look with shaders AndroidKit writes. `GLKBaseEffect`'s
`prepareToDraw()` makes the program for what's switched on current in the current context and sets its uniforms:
`transform` (model-view, projection and the derived normal matrix), up to three lights (`light0`...`light2`:
directional, point and spot lights with attenuation, each placed by its own `transform`), lit per vertex or per pixel
(`lightingType`), `material` or the vertex color (`colorMaterialEnabled`), `lightModelAmbientColor`,
`lightModelTwoSided`, the constant or vertex color when unlit (`useConstantColor`, `constantColor`), the two 2D
textures (`texture2d0`, `texture2d1`, in `textureOrder`, each replacing, modulating or decaling) and `fog` (exp, exp2
or linear). Draw with the vertex attributes at the `GLKVertexAttrib` indexes (position, normal, color, tex coord 0
and 1). `GLKReflectionMapEffect` adds a cube map (`textureCubeMap`, turned by `matrix`) reflected about the normal,
and `GLKSkyboxEffect` draws a cube map around `center` at `xSize`, `ySize` and `zSize` with its own vertex buffers
(`draw()` after `prepareToDraw()`).

**Limits:**

- **The view is drawn over UIKit, not in it.** A `GLKView`'s drawing is a separate Android view placed over the
  UIKit window where the `GLKView` is, like a web view: UIKit views on top of it are hidden under it, it isn't
  clipped by a scroll view or rounded corners, it doesn't take part in `CALayer` transforms, opacity or animations,
  and touches go to UIKit below it as usual. It's only there while the view is in a window, visible and not hidden.
  On Linux hosts there's no OpenGL ES: contexts are made with nothing behind them, nothing is drawn, the texture
  loader throws `invalidEAGLContext`, and `snapshot` is a transparent image of the view's size.
- **No OpenGL ES 1.** `EAGLContext(api: .openGLES1)` returns nil (Android's EGL may not have a fixed-function
  context, and iOS's `ES1` calls aren't in the module). The calls are OpenGL ES 3.0's: Apple's extensions
  (`glRenderbufferStorage` with an `EAGLDrawable`, `CAEAGLLayer`, `presentRenderbuffer(_:)`, `APPLE_` calls) aren't
  there, as `GLKView` makes and shows its framebuffer itself.
- **The effects are shaders, not ES 1's pipeline.** Each combination of features compiles its own GLSL ES 1.00
  program the first time it's prepared, kept per EGL context, so the first draw of a new combination takes longer.
  Their colors follow ES 1's equations but needn't match iOS to the bit (lighting is in floats, per vertex or per
  pixel as asked). `prepareToDraw()` does nothing when no context is current (and on Linux hosts). An effect
  binds its own program and textures: units 0 and up for the textures it uses, in order, then the cube map. The
  skybox draws with vertex attribute 0, which it leaves disabled, restores the buffer bindings, and makes its cube's
  buffers in the context of its first `draw()`, so draw each skybox in one context (or contexts of one sharegroup). The ModelIO meshes (`GLKMesh`, `GLKMeshBuffer`, `GLKMeshBufferAllocator`, `GLKSubmesh`,
  `GLKVertexAttributeParametersFromModelIO` and the ModelIO types they take) are unavailable on Android, as there's no
  ModelIO: using them is a compile error that says so.
- **Texture loading** decodes with `UIImage`, so it reads the formats Android decodes (PNG, JPEG, WebP and the
  others, but no PVRTC or KTX files). `GLKTextureLoaderGrayscaleAsAlpha` is ignored, every texture is RGBA, and the textures are
  unpremultiplied unless `GLKTextureLoaderApplyPremultiplication` is on. The sharegroup calls load on the main
  thread, then call the handler on the queue given (the main queue for nil).
- **The math types are Swift structs**, not imported C unions: the named fields are computed properties over the
  tuple storage, and the types have no other initializers than `init()` and the storage one (`init(v:)`,
  `init(m:)`, `init(q:)`, and `GLKMatrix2`'s `init(m2:)`). They're not SIMD-accelerated.
- **`GLKMatrixStack` is a Swift class**, not a Core Foundation type: `GLKMatrixStackCreate` ignores the allocator
  and returns it retained, as on iOS (`takeRetainedValue()` it), and `GLKMatrixStackGetTypeID()` is AndroidKit's
  own number.
- **The `NSStringFromGLK...` descriptions** print the components with `%f` in braces, a matrix by columns
  (`{{m00, m01}, {m10, m11}}`); they aren't guaranteed to match iOS's text.

### CoreText and text layers

CoreText's lines, runs and frames are set by UIKit's text engine, the TextKit typesetter that labels and text views
use, so a framesetter breaks lines where a `UILabel` of the same width would. `import UIKit` re-exports CoreText, as
on iOS. Its fonts, glyphs and font files are FreeType and HarfBuzz (the `TextEngine` module), on the fonts Android
ships in `/system/fonts` and the ones an app registers.

- **Fonts.** `CTFont` is a class, and `UIFont` is its subclass, so a `UIFont` passes to any `CTFont…` function and
  the functions that make fonts (`CTFontCreateWithName`, `…WithFontDescriptor`, `…UIFontForLanguage`,
  `…CopyWithSymbolicTraits`, `…ForString` and the rest) give `UIFont`s once UIKit's engine is there, which work in
  labels too. Names resolve as on iOS where they can: a registered font's PostScript name, the system font's
  `.SFUI-…` names, an installed family name with an optional `-Bold`/`-Italic`… style, and the common iOS families
  mapped to Android's (Helvetica and Arial to the system sans serif, Times and Georgia to its serif, Courier and Menlo
  to its monospace); an unknown name gives the system font, as iOS gives Helvetica. Metrics, names (`CTFontCopyName`
  with every name key, localized names), traits, the character set, languages, tables (`CTFontCopyTable`,
  `CTFontCopyAvailableTables`), OpenType features and variation axes come from the font file.
- **Glyphs.** `CTFontGetGlyphsForCharacters`, advances, bounding and optical rects, vertical translations, glyph
  names, `CTFontCreatePathForGlyph` (the outline as a `CGPath`), `CTFontDrawGlyphs` (outlines filled in the fill
  color; color emoji drawn as images) and `CTFontGetLigatureCaretPositions`.
- **Descriptors and collections.** `CTFontDescriptor` (which `UIFontDescriptor` subclasses) with its attributes,
  matching (`CTFontDescriptorCreateMatchingFontDescriptors`, the async `…WithProgressHandler`), copies with traits,
  family, features and variations; `CTFontCollection` and `CTMutableFontCollection` over the installed fonts, with
  queries, sorting and attribute lists.
- **The font manager.** `CTFontManagerRegisterFontsForURL` and the rest register fonts from files, URLs, data and
  descriptors (for the process, whatever the scope), with iOS's errors and the registered-fonts-changed notification;
  registered fonts work in `UIFont(name:size:)` by PostScript name. As on iOS, the fonts the app's `Info.plist`
  lists under `UIAppFonts` are registered at launch, before the app delegate is made; a listed path the bundle
  doesn't have at that place is found by its file name anywhere in the bundle (BundlePacker doesn't keep Xcode's
  flat layout for every folder), and one it doesn't have at all is skipped with a warning in logcat.
  `CTFontManagerCreateFontDescriptorsFromURL` and `…FromData` read font files without registering them.
- **Lines, runs and frames.** `CTFramesetter…`, `CTFrame…`, `CTLine…` and `CTRun…` as before, plus each run's shaped
  glyphs (`CTRunGetGlyphs`, `…Positions`, `…Advances`, `…StringIndices` and their `…Ptr` forms, base advances,
  status, image bounds, `CTRunDraw`), `CTLineCreateTruncatedLine`, `CTLineCreateJustifiedLine`,
  `CTLineEnumerateCaretOffsets`, `CTLineGetBoundsWithOptions` and `CTTypesetter` (line and cluster breaks).
  `CTLineGetImageBounds` is the glyphs' ink. A frame's line origins follow the paragraph's alignment and indents.
- **Paragraph styles and the rest.** `CTParagraphStyle` with every specifier (UIKit's engine reads it as an
  `NSParagraphStyle`), `CTTextTab`, `CTGlyphInfo`, `CTRubyAnnotation`, `CTRunDelegate` (its width, ascent and descent
  reserve space in the line), the adaptive-image-glyph calls with a `CTAdaptiveImageProviding`, every `kCT…`
  constant and enum, the SFNT table structs, and Foundation's `AttributeScopes.CoreTextAttributes`.

Drawing puts glyphs upright in a y-up user space with the line's origin at the context's `textPosition` (new on
`CGContext` here, the text matrix's translation), as on iOS: flip a UIKit context first. A run is a span of a line
with one set of attributes, and `CTRunGetAttributes` gives the string's own attributes keyed by their names, so it
casts to `[String: Any]` or bridges to `NSDictionary` as on iOS. A run stays valid after its line is released, and
the functions' results are discardable, as C functions' are in Swift.

QuartzCore's `CATextLayer` draws its `string`, a `String` or an `NSAttributedString`, with the same engine: a plain
string in `font` (a `UIFont` or a font name; Helvetica, or the system font where there's none, by default) at
`fontSize` in `foregroundColor`, an attributed string in its own attributes. `isWrapped`, `truncationMode` and
`alignmentMode` work, `fontSize` and `foregroundColor` animate, and the text is drawn on the CPU at
`contentsScale` whenever it changes (in `render(in:)` too). UIKit installs the engine when the app launches, and
every `UIFont` carries it, so text with a font is set before then.

**Limits:**

- **Not there:** `CTFontCopyGraphicsFont`, `CTFontCreateWithGraphicsFont`,
  `CTFontManagerRegisterGraphicsFont`/`…UnregisterGraphicsFont` (there's no `CGFont` yet),
  and `CTFontManagerRegisterFontsWithAssetNames` (no asset catalogs). `AttributedString.AdaptiveImageGlyph` keeps
  its image data; its `contentIdentifier` is made from the data and its `contentDescription` is empty, as
  Android's image decoders don't read either from the image.
  `CTFontManagerRequestFonts` downloads nothing: it reports the descriptors that aren't installed.
- **CoreFoundation types are Swift's,** as elsewhere here (`CFString` is `String`, `CFArray` an array), so the calls
  that hand back an `Unmanaged<CFString>` or `Unmanaged<CFArray>` on iOS (`CTFontCopyLocalizedName`'s language,
  `CTRubyAnnotationCreate`'s texts, the deprecated `…ForURLs` errors) take `Unmanaged<NSString>` and
  `Unmanaged<NSArray>`. `CTRunDelegateCallbacks`' members are Swift closures. The `kCT…` key names are `NSString`s,
  so both `kCTFontAttributeName as NSAttributedString.Key` and `as String` compile, and the calls that take a key also
  take an `NSString`. `kCTForegroundColorAttributeName` takes a `CGColor` or `UIColor`. `kCTUnderlineColorAttributeName`
  and `kCTStrokeColorAttributeName` are UIKit's names (`NSUnderlineColor`, `NSStrokeColor`) rather than iOS's
  `CTUnderlineColor` and `CTStrokeColor`, so the text engine draws them; give them a `UIColor`.
- **PostScript names are made up** as Family-Style (`Roboto-Bold`) for installed fonts, as `UIFont.fontName` gives;
  registered fonts have their own.
- **A font's matrix, variations and feature settings** apply in CoreText's own calls (glyph paths, drawing,
  advances), but are dropped when the font is turned into a `UIFont` for a label or a line.
- **Runs split only at attribute changes,** not at font fallback or bidirectional level changes: a fallback glyph is
  in its run's glyphs.
- **Frames are rectangles:** text is set in the path's bounding box, and the frame attributes are kept but ignored.
  Ruby annotations aren't drawn, a typesetter's offset only shortens the line, and optical bounds are the ink bounds.
- **Before the app launches, text with no font finds no engine:** lines are empty and text layers draw nothing.
- **`CATextLayer.font` is `Any?`,** not `CFTypeRef?`, so a font name can be set as a `String`.
  `allowsFontSubpixelQuantization` is stored only. A text layer's delegate isn't asked to draw.

### CoreFoundation names

Android's Foundation keeps CoreFoundation to itself, so CoreGraphics (which iOS's re-exports CoreFoundation, and
which UIKit re-exports) declares the names apps use: `CFRange` and `CFRangeMake`, `CFIndex`, `CFNumber`,
`CFAttributedString`, `CFAllocator` with `kCFAllocatorDefault`, `CFURLCreateStringByReplacingPercentEscapes`, the
bundle keys (`kCFBundleVersionKey`, `kCFBundleIdentifierKey`, `kCFBundleNameKey` and the rest) alongside the
`CFString`, `CFArray`, `CFDictionary` and `CFTypeRef` it already had. UIKitFoundationShims adds `NSInteger` and
`NSUInteger` (`Int` and `UInt`, as on iOS). `CFNetworkCopySystemProxySettings` is in Network (see
[Network](#network)).

**Limits:**

- **They're Swift and Foundation types:** `CFString` is `String`, `CFDictionary` a Swift dictionary, `CFAllocator` a
  placeholder class. A file that imports Foundation alone doesn't see them (as with Security's).
- **`import CoreFoundation` is the toolchain's C module,** with the real `CFGetTypeID`, `CFBooleanGetTypeID` and the
  rest, which work on Foundation's objects (an `NSNumber` holding a `Bool` is a `CFBoolean`). Its `CFString` and
  `CFRange` are other types than these, so a file that imports it and UIKit sees both and has to qualify them.

### Symbols

The SF Symbols effects as values: `BounceSymbolEffect`, `PulseSymbolEffect`, `VariableColorSymbolEffect`,
`ScaleSymbolEffect`, `AppearSymbolEffect`, `DisappearSymbolEffect`, `ReplaceSymbolEffect` (with `MagicReplace`),
`AutomaticSymbolEffect`, `WiggleSymbolEffect`, `RotateSymbolEffect`, `BreatheSymbolEffect`, `DrawOnSymbolEffect`
and `DrawOffSymbolEffect`, with their modifiers (`.up`, `.byLayer`, `.clockwise`, `.custom(angle:)`, …), the
`SymbolEffect` protocols and the static names (`.bounce`, `.replace.downUp`), `SymbolEffectConfiguration`, and
`SymbolEffectOptions` (`.repeat`, `.speed`, `.nonRepeating`, `RepeatBehavior`). An effect keeps what it was built
with, so effects and options compare and hash by their settings, as on iOS.

`UIImageView.addSymbolEffect` plays them as view animations of the image view
([UIImageView+SymbolEffects.swift](Sources/UIKit/Implemented/Views/UIImageView+SymbolEffects.swift)): bounce,
wiggle, pulse, breathe, rotate and variable color move or fade it, with the options' speed and repeats, and call
the completion when they end or are removed; scale, appear, disappear, draw on and draw off hold their end state
until `removeSymbolEffect(ofType:)` or `removeAllSymbolEffects()`.

**Limits:**

- **The whole symbol moves.** Symbols are drawn as one image, so `byLayer`, variable color's layers and magic
  replace's morphing act on all of it, and draw on and draw off fade rather than stroke.
- **Image views only.** Bar button items keep their effects without playing them, a content transition swaps the
  image at once, and SwiftUI's `symbolEffect` does nothing.
- **Defaults.** Bounce and wiggle play once unless the options repeat them; pulse, breathe, rotate and variable color
  repeat until removed. A new effect replaces the one playing.

### CoreLocation

Coordinates (`CLLocationCoordinate2D`, `CLLocationCoordinate2DIsValid`, `kCLLocationCoordinate2DInvalid`), the unit
type aliases and accuracy constants, `CLLocation` with `distance(from:)`, `CLError` bridged to `NSError` in
`kCLErrorDomain`, `CLAuthorizationStatus` and `CLAccuracyAuthorization`, `CLRegion` and `CLCircularRegion`,
`CLPlacemark` with its Contacts `postalAddress`, `CLHeading`, `CLLocationManager` with its delegate, and `CLGeocoder`
with its completion-handler and `async` forms. `distance(from:)` is the geodesic on the WGS 84 ellipsoid (Vincenty's
formula). The Swift concurrency API is there too: `CLLocationUpdate.liveUpdates(_:)`, `CLMonitor` with circular
conditions, `CLServiceSession` and `CLBackgroundActivitySession`, plus the beacon and visit types
(`CLBeaconRegion`, `CLBeaconIdentityConstraint`, `CLBeacon`, `CLVisit`) and `CLLocationPushServiceError`.

The module doesn't depend on UIKit; it depends on Contacts for `CNPostalAddress`, which doesn't depend on it. It
runs on UIKitPlatform's `LocationServicesProviding`
([LocationServices.swift](Sources/UIKitPlatform/LocationServices.swift)): a `LocationService`, a `GeocoderService`
and a `RegionMonitoringService`. On Android, NDKPlatform provides them through `JNILocation`
([AndroidJNIServices/Location.swift](Sources/AndroidJNIServices/Location.swift)) and
[LocationBridge.java](Android/java/com/soumyamahunt/androidkit/LocationBridge.java). Headings run on a
`HeadingService` ([HeadingServices.swift](Sources/UIKitPlatform/HeadingServices.swift)), which NDKPlatform provides
from the NDK's sensors ([NDKPlatform+Heading.swift](Sources/NDKPlatform/NDKPlatform+Heading.swift)) and
`GeomagneticField` ([AndroidJNIServices/Geomagnetic.swift](Sources/AndroidJNIServices/Geomagnetic.swift)):

- **Authorization** is the location runtime permissions. `requestWhenInUseAuthorization()` asks for
  `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION`; `requestAlwaysAuthorization()` asks for those, or, once one is
  granted, for `ACCESS_BACKGROUND_LOCATION` (Android 11 and later send the user to Settings for it). Granted is
  `.authorizedWhenInUse`, or `.authorizedAlways` with background location; only coarse location is
  `.reducedAccuracy`. Not granted is `.denied` when the user's last answer in the permission dialog was a refusal,
  and `.notDetermined` otherwise: before the app asks, while the dialog is up, if the dialog couldn't be shown, and
  after a one-time grant expires or the user sets "Ask every time" in Settings, so the app can ask again, as with
  iOS's "Allow Once". With location turned off for the device, a granted app is `.denied`, as on iOS. The status is
  read again when the app becomes active, so a change made in Settings reaches the delegate.
- **Locations** come from `LocationManager`'s providers: GPS and network for `desiredAccuracy` below 100 m, network
  then GPS below 1 km, and network (or passive) above, with `distanceFilter` as the minimum distance.
  `requestLocation()` uses `LocationManager.getCurrentLocation`. A recent last-known location (under two minutes old)
  is reported as soon as updates start. As on iOS, where the system keeps the last fix, a manager's `location` is the latest
  location any manager in the app received until it gets its own, so a map's user location (or a new manager) has
  it straight away.
- **Geocoding** is `android.location.Geocoder`, off the main thread, with up to five results. A placemark's `name` is
  the address's feature name when that's more than the house number, else its premises, street address or first line.
- **Region monitoring** is `LocationManager.addProximityAlert`, for `CLCircularRegion`s up to 100 km.

- **`CLLocationUpdate.liveUpdates(_:)`** runs a `CLLocationManager` on the main thread for as long as the sequence
  is iterated, asking for when-in-use permission first when it's not determined. The configuration sets the
  manager's `activityType` (and best accuracy for navigation and fitness). Each update carries the location or the
  reason there's none (`authorizationDenied`, `authorizationDeniedGlobally`, `accuracyLimited`,
  `locationUnavailable`, `authorizationRequestInProgress`). `stationary` is AndroidKit's guess, as Android doesn't
  say: a fix within the larger of 5 m and its accuracy of the last one, at under 0.5 m/s, gives one stationary
  update, and the next fix that moves ends it.
- **`CLMonitor`** watches `CircularGeographicCondition`s with the same proximity alerts as region monitoring. Each
  condition's first state comes from a one-off location fix; events after that are crossings. A monitor's
  conditions and their last events are kept in the app's user defaults under its name, so `CLMonitor(_:)` with the
  same name in a new process watches them again. Conditions in a state that matches `assuming:` send no first event.
- **`CLServiceSession`** asks for the permission its requirement names (`whenInUse`, or `always` through
  `requestAlwaysAuthorization()`), and with a full-accuracy purpose key asks for precise location once. Its
  `diagnostics` report the authorization as it changes. `CLBackgroundActivitySession` only reports diagnostics.

Set `LocationServicesOverride.location`, `.geocoder` or `.regionMonitoring` (UIKitPlatform) to use another backend,
such as Google Play services' fused location provider and Geofencing API, or fakes in tests.

The app's manifest must declare the permissions it uses:

```xml
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<!-- Only for requestAlwaysAuthorization and monitoring regions in the background. -->
<uses-permission android:name="android.permission.ACCESS_BACKGROUND_LOCATION" />
```

**Limits:**

- **Needs UIKit's platform on Android.** The backend comes from NDKPlatform, which UIKit installs at launch, and from
  LocationBridge, so the APK needs AndroidKit's Java (not `hasCode="false"`). Without them the status is `.denied`,
  `locationServicesEnabled()` is false and starting updates fails with `CLError.denied`.
- **Main thread.** Use the manager on the main thread; its delegate is called there, never from inside the call that
  caused it. `authorizationStatus`, `accuracyAuthorization` and `locationServicesEnabled()` may be read on any
  thread, but off the main thread they return what was last read on it (a manager reads them when it's made, when
  the app becomes active and when a request is answered), as Android's permission checks go through JNI caches that
  only the main thread may touch. A geocoder request made on another thread starts on the main thread. Completions
  run there too.
- **No Play services.** Locations come from the framework's GPS and network providers, not the fused provider, and
  region monitoring from proximity alerts. The system keeps an alert after the app's process ends (until it's
  removed, a reboot or an uninstall), but crossings reach only a running process and don't relaunch it, and
  `monitoredRegions` starts empty in a new process. Call `stopMonitoring(for:)` with a region of the same identifier
  to remove an alert an earlier process added. Both are behind `LocationServicesOverride` for a Play services
  backend.
- **Authorization nuances.** There's no `.restricted` (Android has no such policy for apps) and no
  `requestTemporaryFullAccuracyAuthorization` prompt of its own: it asks for fine location again. A one-time grant
  reads as granted until Android revokes it, then `.notDetermined`. The last refusal is kept in the app's
  preferences, so `.notDetermined` comes back after the app's data is cleared. After a refusal the status stays
  `.denied` even when Android would still show the dialog once more (it stops after two refusals) or the user picks
  "Ask every time" in Settings; it changes once a permission is granted. If the user turns a permission off in
  Settings after granting it, the status is `.notDetermined` until the app asks again, when Android answers at once
  or shows the dialog.
- **Enums are one byte.** `CLAuthorizationStatus`, `CLError.Code` and the other enums are Swift enums, not the
  `Int32`/`Int` C enums iOS imports, so they hold only their known cases. `unsafeBitCast` from an integer traps
  (the sizes differ), `init(rawValue:)` returns nil for an unknown value, and an `@unknown default` branch can't be
  reached, so a test that forges an unknown status needs another way in, such as a subclass overriding
  `authorizationStatus`.
- **`NSError` doesn't bridge back to `CLError`.** `CLError` bridges to `NSError`, and `catch CLError.denied` and
  `CLError.Code` patterns match an `NSError` in `kCLErrorDomain`, but without the Objective-C runtime `as? CLError`
  and `catch let error as CLError` don't turn an `NSError` into a `CLError` (Foundation's own errors, such as
  `URLError`, behave the same here). Compare `(error as NSError).code`, or wrap it with `CLError(_nsError:)`.
- **Delegate methods dispatch through the protocol.** The delegate's methods are protocol requirements with empty
  defaults, not `@objc optional` methods. If a class conforms without implementing one and a subclass implements
  it, the subclass's method isn't called; implement it in the conforming class (and override it in subclasses).
- **Headings** come from the NDK's sensors: the rotation vector sensor (which fuses the magnetometer, accelerometer
  and gyroscope and estimates its own accuracy), else the accelerometer and magnetometer, smoothed, with the
  accuracy guessed from the magnetometer's status (10°, 20° or 40°, negative when unreliable). `headingAvailable()`
  is whether the device has them; without them `startUpdatingHeading()` reports nothing, as on an iOS device
  without a compass. Updates come about 20 times a second, filtered by `headingFilter`. The heading is the
  direction of the `headingOrientation`'s top edge along the ground, turning toward where the device's back faces
  as the edge tilts up or down, so a device held upright reports where its back faces. `trueHeading` adds the
  declination from Android's `GeomagneticField` (the World Magnetic Model) at the manager's latest location; with
  none it's -1, and when the app has location permission one coarse fix is asked for to work it out (not reported
  to the delegate). `x`, `y` and `z` are the smoothed magnetometer reading. When the magnetometer reports itself
  unreliable or of low accuracy, `locationManagerShouldDisplayHeadingCalibration(_:)` is asked once per episode;
  Android has no calibration screen, so the answer is ignored and `dismissHeadingCalibrationDisplay()` does nothing.
- **No beacons, visits or deferred updates.** `isRangingAvailable()` is false. Ranging beacons (`startRangingBeacons(satisfying:)` and the deprecated
  region form) fails through the delegate with `CLError.rangingUnavailable`, and a `CLMonitor`
  `BeaconIdentityCondition` reports `conditionUnsupported` and `.unmonitored`; `rangedBeaconConstraints` is empty.
  `deferredLocationUpdatesAvailable()` is false and `allowDeferredLocationUpdates` ends at once with
  `CLError.deferredFailed` (or `.deferredNotUpdatingLocation`). `startMonitoringVisits()` is recorded only:
  `didVisit` is never called. `CLBeaconRegion.peripheralData(withMeasuredPower:)` gives the beacon advertisement
  (the UUID, major, minor and measured power bytes under `kCBAdvDataAppleBeaconKey`) for an app's own Bluetooth
  advertiser. Significant-change monitoring is
  ordinary updates on the low-power providers with a 500 m filter. `activityType`,
  `pausesLocationUpdatesAutomatically` and `allowsBackgroundLocationUpdates` are recorded and ignored.
- **Session details.** `CLMonitor.Event.refinement` is nil, and `insufficientlyInUse`, `serviceSessionRequired`,
  `conditionLimitExceeded` and `persistenceUnavailable` are always false. `CLBackgroundActivitySession` doesn't keep
  the app running in the background: Android needs a foreground service for that, which the app declares itself.
  `isAuthorizedForWidgetUpdates` is true whenever the app has location permission. `CLLocationManager.headingBody`
  is recorded and ignored: headings are always measured against the Earth's poles.
- **Unavailable on Android:** location pushes (`CLLocationPushServiceExtension`,
  `startMonitoringLocationPushes(completion:)` and its `async` form, `stopMonitoringLocationPushes()`), which come
  from Apple's push service. They're marked `@available(Android, unavailable)`.
- **Geocoder.** Android's `Geocoder` needs a backend on the device (`Geocoder.isPresent`) and the network; without
  them requests fail with `CLError.network`. Starting a request while one runs cancels the first, whose completion
  gets `CLError.geocodeCanceled`. Placemarks have no `timeZone`, `inlandWater` or `ocean`; `areasOfInterest` is the
  address's premises; `region` is a 100 m circle around the result. `geocodePostalAddress` sends the address as one
  line of text (its formatted lines joined with commas), as Android's geocoder takes no structured address.
- **`postalAddress`** is made from the placemark's parts: its street is the `subThoroughfare` then the `thoroughfare`
  (`"7 Main Street"`) whatever the country's own order, and it's nil when the placemark has no address parts. A
  placemark made with an address (`CLPlacemark(location:name:postalAddress:)`, MapKit's `postalAddress:` forms) gives
  back a copy of that one. A subclass that overrides parts such as `locality` but not `postalAddress` gets an address
  made from its overridden parts, where iOS reads the placemark's own stored address (likely nil for one built from
  `MKPlacemark(coordinate:)`). `geocodePostalAddress` with an empty address fails with
  `CLError.geocodeFoundNoResult` without asking Android's geocoder. `CLPlacemark(location:name:postalAddress:)` is CoreLocation's here, not Intents' as on iOS,
  so code that imports only CoreLocation or MapKit finds it. The deprecated `addressDictionary` is made from the
  same parts with the old Address Book keys (`Street`, `City`, `State`, `ZIP`, `FormattedAddressLines` and so on),
  and `geocodeAddressDictionary` joins such a dictionary's parts into one line for `geocodeAddressString`.
- **Not provided:** `NSSecureCoding` on the value classes (`CLVisit(coder:)` returns nil). `CLPlacemark(location:name:...)` and
  `CLHeading(magneticHeading:...)` are AndroidKit's own initializers, for geocoders and other frameworks built on
  this one.
- **Region events go to every manager**, as on iOS; a region's `notifyOnEntry` and `notifyOnExit` pick which of
  `didEnterRegion` and `didExitRegion` are sent, and `didDetermineState` comes with each crossing. A region that's
  equal to another (same kind and identifier) replaces it.

### MapKit

The `MapKit` module re-exports UIKit and CoreLocation, as on iOS, and has:

- **Geometry**, in pure Swift: `MKMapPoint` (Web Mercator on a world 2^28 map points a side), `MKMapSize`,
  `MKMapRect` (with `null`, `world`, union, intersection, insets and the antimeridian helpers),
  `MKCoordinateSpan`, `MKCoordinateRegion` (with `init(center:latitudinalMeters:longitudinalMeters:)`, measured on
  the WGS 84 ellipsoid, and `init(_: MKMapRect)`), `MKMapPointsPerMeterAtLatitude`, `MKMetersPerMapPointAtLatitude`
  and `MKMetersBetweenMapPoints` (a geodesic on WGS 84, as is `CLLocation.distance(from:)`).
- **Annotations:** `MKAnnotation` (its `title` and `subtitle` are requirements with nil defaults, standing in for
  optional ones), `MKShape`, `MKPointAnnotation`, `MKPlacemark`, `MKUserLocation`, and the views:
  `MKAnnotationView` (image, `centerOffset`, selection, `zPriority`, `displayPriority`, `collisionMode`, callout
  accessories, reuse) and `MKMarkerAnnotationView` (tint, glyph text or image, title under it), drawn by AndroidKit.
- **Overlays:** `MKOverlay`, `MKPolyline`, `MKPolygon`, `MKCircle` and their path renderers, which the map draws over
  the tiles, and `MKTileOverlay` with `MKTileOverlayRenderer` (a tile overlay that doesn't replace the map's content
  draws over the base map, at the renderer's `alpha`).
- **`MKMapView`**, a `UIView`: `region`, `visibleMapRect`, `centerCoordinate` and `camera` with their animated
  setters and `edgePadding`, `regionThatFits` and `mapRectThatFits`, the four `convert` methods, annotations (add,
  remove, select, `view(for:)`, `register` and both `dequeueReusableAnnotationView` forms), overlays and renderers,
  `showsUserLocation`, `userLocation` and `userTrackingMode`, and the delegate (region changes, view for annotation,
  added views, selection, callout accessory taps, user location, renderers, map loading). One finger pans, two
  pinch to zoom, a double tap zooms in and a tap selects; panning turns off user tracking.
- **`MKMapSnapshotter`**, which draws the same tiles into a `UIImage` off the main thread: `Options` (region or map
  rect or camera, size, scale), `start(completionHandler:)`, `start(with:completionHandler:)`, `start() async`,
  `cancel()`, and `Snapshot.point(for:)`. `cancel()`, or cancelling the task awaiting `start()`, makes `start()`
  throw `CancellationError`.
- **`MKMapItem`**: `openInMaps(launchOptions:)` and `openMaps(with:launchOptions:)` send a `geo:` intent with the
  coordinate and name, so the user's maps app shows the place. With a directions mode it first tries Google Maps'
  `google.navigation:` intent, when `canOpenURL` says it's installed.
- `MKMapCamera`, `MKMapType`, `MKUserTrackingMode`, `MKPointOfInterestFilter`, every `MKPointOfInterestCategory`,
  and `MKError`.
- **Configurations and camera limits:** `preferredConfiguration` with `MKStandardMapConfiguration`,
  `MKImageryMapConfiguration` and `MKHybridMapConfiguration` (on the map and on snapshot options; they set
  `mapType`, `showsTraffic` and the point-of-interest filter), `cameraZoomRange` (clamps zooming, by camera distance)
  and `cameraBoundary` (keeps the center in a rect or region).
- **More shapes:** `MKMultiPolyline`, `MKMultiPolygon` and their renderers, `MKGeodesicPolyline` (split along the
  great circle, so it curves on the flat map), `MKGradientPolylineRenderer` (colors at locations along the line),
  `strokeStart` and `strokeEnd` on the polyline, polygon and circle renderers, a renderer's `blendMode`,
  `locations(at:)` and `location(atPointIndex:)`, and overlay ordering (`insertOverlay(_:above:)`, `below:`,
  `exchangeOverlay`).
- **GeoJSON:** `MKGeoJSONDecoder` reads features, feature collections and geometries (points, multi-points, lines,
  polygons with holes, their multi forms, geometry collections) into `MKGeoJSONFeature`s and MapKit's shapes.
- **Search and geocoding** through CoreLocation's `CLGeocoder`, that is Android's `android.location.Geocoder`:
  `MKLocalSearch` (with a `Request` or an `MKLocalPointsOfInterestRequest`), `MKLocalSearchCompleter` (it waits
  0.3 s after the last keystroke, then gives completions with highlight ranges), `MKGeocodingRequest` and
  `MKReverseGeocodingRequest`, `MKAddress` and `MKAddressRepresentations`, and `MKMapItem`'s `address`, `location`
  and `init(location:address:)`.
- **Directions:** `MKDirections` (`calculate`, `calculateETA`, both with a handler or `async`, `cancel`), its
  `Request` (also from a directions URL with `saddr`, `daddr` and `dirflg`), `Response`, `ETAResponse`, `MKRoute` and
  its steps. Android has no public routing service, so routes come from an Android addition: set
  `MKDirections.source` to an `MKDirectionsSource` (a routing server you use, an offline router); `MKRoute` and
  `MKRoute.Step` have public initializers for it. With no source, `calculate` fails with
  `MKError.directionsNotFound`, and `openInMaps` with a directions mode still hands directions to a maps app.
- **Controls:** `MKCompassButton`, `MKScaleView` (a round distance in the locale's units; `showsScale` adds one),
  `MKUserTrackingButton` and `MKUserTrackingBarButtonItem` (a tap steps none, follow, follow with heading),
  `MKMapItemDetailViewController` (a place card with an optional map, the details and an Open in Maps button),
  `MKUserLocationView`, `MKClusterAnnotation`, `MKMapItemAnnotation`, and the deprecated `MKPinAnnotationView`.
- **Formatting and helpers:** `MKDistanceFormatter` ("350 m", "1.2 km", "500 ft", "2.5 mi", with full names, and
  back), `MKStringFromMapPoint`/`Size`/`Rect`, the `Equal` functions, `MKMapRectDivide`, `MKRoadWidthAtZoomScale`,
  `NSValue(mkCoordinate:)` and `mkCoordinateSpan`, and `NSUserActivity.mapItem`.
- **SwiftUI's `Map`** (see below).

The base map is square raster tiles in the usual z/x/y scheme, drawn as layers. Where they come from is an
Android addition, the `MKTileSource` protocol: `MKMapView.defaultTileSource`, `mapView.tileSource` and the
snapshotter's `options.tileSource`. `MKTileOverlay` adopts it with a URL template (`{x}`, `{y}`, `{z}`, `{scale}`),
loads tiles with `URLSession`, keeps the last 512 in memory and sends a User-Agent naming the app. A tile overlay
added with `canReplaceMapContent` replaces the base map, as on iOS. While a tile loads, a cached tile from a lower
zoom is drawn scaled in its place. To use another backend (a commercial tile service, a vector renderer, an
offline store), adopt `MKTileSource`; nothing else in MapKit knows where tiles come from.

The default source is `MKTileOverlay.openStreetMap`, OpenStreetMap's standard tiles. Their data is under the ODbL,
which requires the attribution "© OpenStreetMap contributors" wherever the map is shown: the map view shows the
source's `attribution` in its bottom-right corner, and snapshots draw it in theirs. OpenStreetMap's tile servers are
run by volunteers and their [usage policy](https://operations.osmfoundation.org/policies/tiles/) forbids heavy use:
it's fine for development, but a shipping app has to set `MKMapView.defaultTileSource` to its own tile server or a
commercial one (and give that source's `attribution`) before it makes any map.

While `showsUserLocation` is on, maps take the user's location from a `CLLocationManager` (see
[CoreLocation](#corelocation)) that every map shares, once the app has location permission; as on iOS, showing the
location never asks for it. To use another source, set `MKMapView.userLocationProvider` (an Android addition,
`MKUserLocationProvider`), or call `updateUserLocation(_:)` on the map yourself.

**Limits:**

- **Flat, north up.** The map doesn't rotate or tilt: `heading` and `pitch` are kept but ignored, and
  `isRotateEnabled` and `isPitchEnabled` change nothing. A camera's distance converts to a zoom with a 30° vertical
  field of view, so `camera` and `setCamera` round-trip but distances won't match iOS's exactly.
- **Raster tiles.** Map types, points of interest and buildings are whatever the tiles show: `mapType`,
  `pointOfInterestFilter`, `showsPointsOfInterest`, `showsBuildings` and `showsTraffic` are kept but don't change the
  tiles, and both overlay levels draw over the tiles' labels. Labels don't stay upright or keep their size between
  zoom levels, and tiles past zoom 19 are scaled up (the view zooms to 21).
- **Gestures.** No fling after a pan, no two-finger tap to zoom out, and zoom gestures don't animate.
- **Annotations.** Views are made for annotations near the screen and recycled when they move far off, as on iOS,
  but nothing animates (`animatesWhenAdded` is ignored). Clustering (`clusteringIdentifier`)
  and dragging aren't implemented. Views that collide are hidden by display priority, with no fading. The callout is
  AndroidKit's own bubble. `MKMarkerAnnotationView` doesn't grow its glyph when selected and hides its title only
  for `.hidden`.
- **Optional protocol methods are protocol-extension defaults.** `MKMapViewDelegate`'s methods and `MKAnnotation`'s
  `title` and `subtitle` are optional on iOS, where the Objective-C runtime finds them on any subclass. Here Swift
  binds them where the class adopts the protocol: a delegate method, `title` or `subtitle` declared only in a
  subclass of the adopting class is never called (the map sees nil for the title, and skips the callout). Declare
  them in the class that adopts the protocol (as `open`/overridable, if subclasses change them) and override them in
  subclasses.
- **`layoutMargins`** don't change where `setRegion` and `setVisibleMapRect` put things; pass `edgePadding`.
- **The user location** dot shows no accuracy circle or heading, and `followWithHeading` follows without turning. Updates stop
  (through the provider's `stopUpdatingLocation(for:)`) while the map is out of a window and when it's freed; the
  call from the deinitializer means a provider mustn't keep the map it's given.
- **Snapshots** draw tiles only (as on iOS, annotations are yours to draw), and fail with `MKError.serverFailure` when
  not every tile has answered by `options.timeout` (30 s, an Android addition), even if some loaded, or when every
  tile failed. After `cancel()`, a handler passed to `start(completionHandler:)` or `start(with:completionHandler:)`
  is never called. `traitCollection` doesn't make tiles dark. The
  default `scale` is the main screen's when the options are made on the main thread, else 2.
- **`openInMaps`** opens one place: `openMaps(with:)` uses the first item that isn't the current location, and map
  type, span and camera options are dropped (but `MKLaunchOptionsMapSpanKey` becomes a `geo:` zoom). Directions
  need Google Maps; on Android 11 and later, `canOpenURL` sees it only if the manifest's `<queries>` lists the
  `google.navigation` scheme, so without that the place is shown instead. It returns true whenever it sends an
  intent, as Android doesn't report whether an app took it.
- **Placemarks' addresses.** `MKPlacemark(coordinate:postalAddress:)` and the inherited
  `MKPlacemark(location:name:postalAddress:)` copy the address's parts into the placemark (the street becomes its
  `thoroughfare`) and give the address back from `postalAddress`; see CoreLocation's limits for addresses made from
  parts. `MKPlacemark(coordinate:addressDictionary:)` also reads Contacts' `CNPostalAddress...Key` keys. `import MapKit`
  doesn't bring Contacts along, as on iOS: name `CNPostalAddress` after `import Contacts`.
- **Search** finds what the device's geocoder finds: addresses and the places it knows by name. Result types,
  point-of-interest filters and address filters can't be told apart in its answers, so they're kept but don't
  filter; a points-of-interest request searches for its categories by name. Items have no Apple place
  `identifier`. Without a geocoder (`Geocoder.isPresent` false), searches fail.
- **Unavailable on Android** (marked `@available(Android, unavailable)`): Look Around (`MKLookAroundViewController`,
  its scene request, scene and snapshotter), as Android has no street-level imagery service apps can call, and
  `MKMapItemRequest`, which looks up Apple Maps place identifiers and map features.
- **Not provided:** the deprecated overlay views (`MKOverlayView`, `MKCircleView` and the rest; use renderers),
  `MKOverlay`'s optional `canReplaceMapContent()` method (it's a property here), and `PlaceDescriptor` (GeoToolbox).
  Clusters aren't made by the map (`mapView(_:clusterAnnotationForMemberAnnotations:)` is kept); a selection
  accessory is kept but the callout stays AndroidKit's. `NSValue`s hold two doubles, as swift-corelibs-foundation's
  `NSValue` holds no structs.
- **Permission granted later.** A map that started showing the user's location before the app was authorized
  picks it up only when `showsUserLocation` is turned on again or the map returns to a window.
- **Loading reports.** A tile source answers nil both for a tile it doesn't have and for one it couldn't load, so
  the map can't tell them apart: when every tile it asked for came back nil (no network, a server that refuses, or a
  device that doesn't trust the server's certificate, as behind a TLS-inspecting proxy) it calls
  `mapViewDidFailLoadingMap` with `MKError.serverFailure`; when only some did it calls `mapViewDidFinishLoadingMap`
  and `mapViewDidFinishRenderingMap` with `fullyRendered` false. Each round starts with
  `mapViewWillStartLoadingMap`, even when the source answered every tile at once. Changing the tile source while tiles load drops
  that round, which then gets no finish or failure.

#### SwiftUI's Map

On iOS, MapKit for SwiftUI is a cross-import overlay (`_MapKit_SwiftUI`) that a file sees when it imports both
MapKit and SwiftUI. SwiftPM can't make cross-import overlays, so here it's part of the `MapKit` module, which
depends on SwiftUI (SwiftUI doesn't depend on MapKit, so there's no cycle). A file that imports MapKit and SwiftUI
compiles as on iOS; one that imports only MapKit sees these types too, and an app that uses MapKit links SwiftUI.

- **`Map`**: `Map(position:bounds:interactionModes:scope:content:)`, `Map(initialPosition:…)`, `Map(bounds:…)`, the
  `selection:` forms for a `Hashable` selection (set from the `.tag(_:)` of the annotation or marker tapped), and
  the deprecated `Map(coordinateRegion:…)` and `Map(mapRect:…)`, with or without `annotationItems:` and
  `MapAnnotation`, `MapMarker` and `MapPin`.
- **Content**, built with `MapContentBuilder` (`if`, `switch`, `ForEach`, `#available`, your own `MapContent`):
  `Annotation` (a SwiftUI view at a coordinate, anchored by its `anchor`), `Marker` (an `MKMarkerAnnotationView`
  with a title, monogram or image), `UserAnnotation` (the default dot, or your view, at the user's location),
  `MapCircle`, `MapPolyline` and `MapPolygon`, and the modifiers `tag`, `tint`, `stroke`, `strokeStyle`,
  `foregroundStyle`, `mapOverlayLevel` and `annotationTitles`.
- **Camera**: `MapCameraPosition` (`.automatic`, `.region`, `.rect`, `.camera`, `.item`,
  `.userLocation(followsHeading:fallback:)`, and the accessors), `MapCamera`, `MapCameraBounds` and
  `MapInteractionModes`. Setting the binding moves the map; when the user moves it, the binding is set to a
  position that's `positionedByUser`, whose `rect`, `region` and `camera` are nil, as on iOS.
- **`MapReader`** and `MapProxy`: `convert(_:to:)` and `convert(_:from:)` in `.local` (the map's own coordinates)
  and `.global` (the window's), and `camera(framing:)`.
- **Modifiers**: `mapStyle` (`.standard(elevation:emphasis:pointsOfInterest:showsTraffic:)`, `.imagery`,
  `.hybrid`), `mapControls` (`MapCompass`, `MapScaleView`, `MapUserLocationButton`, `MapPitchToggle`),
  `mapControlVisibility`, `onMapCameraChange(frequency:)` with a `MapCameraUpdateContext`, and
  `mapFeatureSelectionDisabled`.

The map is an `MKMapView` in a `UIViewRepresentable`. Each `Annotation`'s view is hosted in an annotation view, so
it moves with the map as it pans; it gets the environment of the views around the map, keeps its state while its
content id stays (the `ForEach` id, or its place in the content), and is sized to its ideal size.

**Limits:**

- **No animation.** As in the rest of SwiftUI here, a position set in `withAnimation` moves the map at once.
- **Map features.** The tiles are images, so the map has no selectable features (`MapFeature`):
  `mapFeatureSelectionDisabled` and `mapFeatureSelectionContent` change nothing, and the `selection:` forms that
  take a `MapFeature` or a `MapSelectable` aren't provided. `mapStyle` sets the map view's properties, which don't
  change the tiles (see above), and `elevation` is ignored.
- **Controls.** Of the controls, the map view draws `MapCompass` and `MapScaleView` as its `showsCompass` and
  `showsScale` do; `MapUserLocationButton` and `MapPitchToggle` aren't drawn, and controls outside a map
  (`mapScope`) do nothing.
- **Conversions.** `MapProxy` doesn't resolve named coordinate spaces (they give nil), and converts with the last
  `Map` shown inside the reader. Its conversions read the map on the main actor: called from elsewhere they give
  nil, and `camera(framing:)` frames the rect without fitting it to the map's shape.
- **Annotations.** Only `Annotation`s and `UserAnnotation`s with content are SwiftUI views; `Marker`s are
  `MKMarkerAnnotationView`s, which show a label's title only when the label is a `Text`. An `Annotation`'s `label`
  isn't drawn (its title only becomes the `MKAnnotation`'s `title`). A `UserAnnotation`'s
  `UserLocation` has no heading. Selection shows no accessory.
- **Camera positions.** `.item` shows about a kilometer around the item, `.automatic` fits the annotations and
  overlays with fixed padding (again each time content is added, removed or moved, until the user moves the map), and `MapCameraBounds` limits only the distance, not where the center goes.
  `MapPolyline`'s `.geodesic` contour is drawn straight.
- **Not provided:** `mapCameraKeyframeAnimator`, `LookAroundPreview` and `lookAroundViewer`, `mapItemDetailSheet`
  and the other map item detail views, `MapZoomStepper` and `SelectedMarker`.

### UserNotifications

`UNUserNotificationCenter` and its delegate, `UNMutableNotificationContent`, `UNNotificationRequest`, the time
interval, calendar, location and push triggers, `UNNotificationCategory` with `UNNotificationAction` and
`UNTextInputNotificationAction`, `UNNotification`, `UNNotificationResponse`, `UNNotificationSettings`,
`UNNotificationAttachment`, `UNNotificationSound`, `UNError` and `UNNotificationServiceExtension`. The
`UserNotificationsUI` module has `UNNotificationContentExtension` and the `NSExtensionContext` additions, so code shared
with a content extension compiles (it depends on UIKit, as on iOS). Both are in the `UserNotifications` product, and
UIKit's own API uses the module, so apps that import UIKit see it too.

The public initializers of `UNNotificationRequest`, `UNNotificationContent` (and `UNMutableNotificationContent`) and
the time interval, calendar and location triggers are `required`, so a static factory in an extension can build
through `self.init(...)`, as iOS allows for these Objective-C classes. A subclass that adds its own designated
initializer must then implement them too.

The center works through AndroidKit's [UserNotificationBridge.java](Android/java/com/soumyamahunt/androidkit/UserNotificationBridge.java)
and the `UIKitNotificationReceiver` receiver (in the APK and manifest, as for
[local notifications](#documents-printing-and-notifications)):

- **Permission.** `requestAuthorization(options:)` asks for `POST_NOTIFICATIONS` on Android 13 and later (earlier
  versions allow notifications unless the user turned them off). `authorizationStatus` is `.notDetermined` until the
  app has asked, then `.authorized` or `.denied`; the other settings are `.enabled` when authorized.
- **Scheduling.** Time interval and calendar triggers become `AlarmManager` alarms. On Android 12 and later they're
  exact only when the app may set exact alarms (its manifest declares `SCHEDULE_EXACT_ALARM`, which the user can
  turn off, or `USE_EXACT_ALARM`); otherwise they're inexact and may fire minutes late. The receiver sets each repeat's alarm, so notifications fire while the app isn't running. Pending requests are
  kept in `UserDefaults`; `pendingNotificationRequests()` drops those that have fired (a location trigger that fired
  while the app wasn't in front, once the receiver has posted it). A request without a trigger is delivered at once. Attachments are copied into the app's Application Support folder when a request is added.
- **Posting.** Android shows the title (the app's name when it's empty), the subtitle as the sub-text, the body
  (expandable), the first image attachment as the large icon and expanded picture, and the badge as the
  notification's number. `threadIdentifier` groups notifications. Notifications with a sound, other than
  `.passive` ones, go to a channel with the default sound; the others to a silent channel.
- **Categories and actions.** A notification's category's first three actions are its buttons. A text input action's
  button opens a reply field (`RemoteInput`) whose hint is the placeholder, and its response is a
  `UNTextInputNotificationResponse`. `.foreground` actions open the app; the others are handled without opening it.
  With `.customDismissAction`, swiping the notification away sends `UNNotificationDismissActionIdentifier`.
- **The delegate.** Every method is optional, in its completion handler or `async` form. A notification that comes
  due while the app is in front goes to `willPresent`, and shows if the options include `.banner`, `.list`, `.alert` or
  `.sound`. Taps, actions and dismissals go to `didReceive`, one at a time: at once while the app runs, otherwise when
  it next becomes active (including the tap that launched it), or once a delegate is set. A tap or `.foreground`
  action while the app is running reaches the app as a new intent, so the activity must be
  [UIKitActivity](Android/java/com/soumyamahunt/androidkit/UIKitActivity.java) (or another that calls `setIntent` in
  `onNewIntent`): with plain `NativeActivity` that response is lost. A recreated activity doesn't hand the tap that
  launched it over again.
  `openSettingsFor` is called when the system's notification settings open the app's own: give the activity an intent
  filter for the action `android.intent.action.MAIN` with the category
  `android.intent.category.NOTIFICATION_PREFERENCES`.
- **Location triggers** watch the region's circle through `LocationManager.addProximityAlert`, which needs the app
  to hold location permission (`ACCESS_FINE_LOCATION`, and `ACCESS_BACKGROUND_LOCATION` to fire in the background).
  The circle is a `CLCircularRegion`'s (see [CoreLocation](#corelocation)), or one a region adopting
  `UNGeofenceProviding` gives, else is read from a region's stored `center` (with `latitude` and `longitude`) and
  `radius`, with its `notifyOnEntry` and `notifyOnExit`. To use another provider (Play Services'
  Geofencing API, say), set `UNLocationNotificationTrigger.proximityBackend` to a `UNProximityBackend`, which calls
  `UNUserNotificationCenter.current().proximityTriggered(requestIdentifier:)` when a fence fires.
- **Badges.** `setBadgeCount(_:)` keeps the count and sets `UIApplication.applicationIconBadgeNumber`, and
  notifications posted from then on whose content has no badge carry it as their number. Launchers show a dot, not
  the number. A remote message's `badge` sets the count too: at once while the app isn't in front, otherwise only when
  the delegate's `willPresent` includes `.badge`, as on iOS.

**Remote push.** AndroidKit bundles no push service. A `RemotePushProvider` connects one (Firebase Cloud Messaging,
through its Android SDK): set `RemotePush.provider`, and `UIApplication.registerForRemoteNotifications()` asks it for
a token, which the app delegate's `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)` gets (or
`didFailToRegisterForRemoteNotificationsWithError`). The provider hands each message to
`RemotePush.receive(_:completion:)` as a `RemotePushMessage` (its data and notification part), which:

1. turns it into the user info an APNs push would have, with `RemotePush.userInfo(from:)`: a data value `aps` that
   holds a JSON object is used as it is; otherwise `aps` is built from the data keys `title`, `subtitle` and `body`
   (the `alert`), `badge`, `sound`, `category` or `click_action`, `thread-id` or `thread_id`, `mutable-content`,
   `content-available`, `interruption-level`, `relevance-score` and `target-content-id`, falling back to the
   notification part. The other keys are custom keys at the top level: values holding a JSON object or array are
   decoded, the rest stay strings. FCM's own keys (`google.*`, `gcm.*`, `from`, `collapse_key`, `message_type`) are
   dropped;
2. calls the app delegate's `application(_:didReceiveRemoteNotification:fetchCompletionHandler:)` when the app is in
   front or the message has `content-available` (or, when the delegate doesn't implement it, the older
   `application(_:didReceiveRemoteNotification:)`, and then the completion at once);
3. shows a message with an alert or sound through the center, after the `UNNotificationServiceExtension` that
   `RemotePush.serviceExtension` makes, when it has `mutable-content` (with `RemotePush.serviceExtensionTimeLimit`,
   30 seconds, before `serviceExtensionTimeWillExpire()`). Its trigger is a `UNPushNotificationTrigger`.

`RemotePush.content(fromUserInfo:)` gives the content an APNs user info shows. `isRegisteredForRemoteNotifications`
is kept across launches, from the first token until `unregisterForRemoteNotifications()`.

`NSExtensionContext.open(_:completionHandler:)` opens the URL through the app's `UIApplication.open`, since code
shared with a content extension runs in the app here.

`NSString.localizedUserNotificationString(forKey:arguments:)` looks the key up in the main bundle's strings and
formats it with the arguments (numbers, strings and other `CVarArg` values). iOS waits until the notification shows to
look it up; here it's looked up when called, in the language the app runs in, which on Android is the one the
notification shows in. `UNNotificationAction` has both initializers, with and without an icon.

**Limits:**

- **No push service built in.** Without a `RemotePushProvider`, registering fails and nothing arrives. Messages reach
  the app only while it runs: a provider's Android side must post data messages that come while the app isn't
  running itself (FCM shows notification messages on its own while the app is in the background).
- **Not kept across reboots.** Alarms and proximity alerts are cleared when the device restarts (there's no
  `BOOT_COMPLETED` receiver), and a pending request whose time passed while the device was off doesn't fire.
- **Location triggers** after a relaunch have a new `CLCircularRegion` with the same circle as their `region`, but
  not the original region's class or identifier. A region
  whose circle can't be read is pending but never fires. Without location permission, proximity alerts aren't set.
- **Calendar triggers** that repeat are matched by AndroidKit's receiver on the year, month, day, hour, minute,
  second and weekday, in the components' time zone; the era, week and weekday-ordinal components count only for the
  first date. Smaller time units than the smallest given are zero, as on iOS.
- **Background actions and dismissals** that come while the app isn't in front wait until it next becomes active;
  Android doesn't launch the app in the background for them.
- **Not supported:** content extensions (`supportsContentExtensions` is false, and a content extension never runs),
  communication notifications (`updating(from:)` throws, and `UNNotificationAttributedMessageContext` waits for
  Intents' `INSendMessageIntent`), critical alerts, CarPlay, announcements, provisional and
  ephemeral authorization, previews settings and summary formats. Named, ringtone and critical sounds play the
  default sound, action icons and `.destructive`/`.authenticationRequired` don't change the button, audio and
  video attachments aren't shown, and Android shows at most three actions.
- **Attachments are copied, not moved:** the original file stays. Copies stay in the folder until the app removes
  them.
- **Time interval triggers stop the app** for an interval that isn't positive, or under 60 seconds when repeating,
  as iOS does.
- **Delegate methods are `@MainActor`.** The center calls them on the main thread, and the annotation lets a
  main-actor type (an app delegate) conform in Swift 6 without `@preconcurrency`. A type that isn't isolated conforms
  as before, so Swift 5 code is unchanged. The requirements and their default implementations are
  `@preconcurrency`, so Swift 6 code that calls them off the main actor gets a warning rather than an error.

### App extensions and Siri

App Intents, SiriKit, widgets, Spotlight, iMessage apps, notification content extensions and App Clips have no
counterpart on Android that works the same way: Android has App Shortcuts, app widgets (RemoteViews or Glance), App
Search, Android App Links and Instant Apps instead, each with a different model. So these modules don't port the
frameworks. They declare the types and members that code shared with an iOS app uses, so that it compiles
unchanged, and at run time they do nothing, or what's described below. An Android app that wants the feature
builds it on Android's API and can call the same intents, providers and queries from there.

App Clips need no module: the App Clip APIs (`SKOverlay`, `APActivationPayload`) aren't provided, and code that
only checks whether it runs as a clip builds as usual.

#### AppIntents

The app runs its intents itself, in its own process: `intent()` (`callAsFunction(donate:)`) loads the intent's
`@Dependency`s, runs `perform()` with the intent as the current one, donates it and returns its value; tests and
app code can also call `perform()` directly. What an intent asks of the user is asked in a `UIAlertController`
over the app's key window.

What works:

- **Intents and results.** `AppIntent` with `@Parameter` (`IntentParameter`), `perform()` and its result types
  (`.result(...)` with a value, dialog, intent to open or snippet intent, `ProvidesDialog`, `OpensIntent`,
  `ReturnsValue`, `ShowsSnippetView`), `IntentDialog`, `IntentDescription`, `IntentModes`,
  `IntentAuthenticationPolicy`, `ForegroundContinuableIntent`, `ProgressReportingIntent`, `AppIntentError` (with
  its `UserActionRequired`, `PermissionRequired` and `Unrecoverable` errors) and `ConfirmationActionName`. The
  system intent protocols (`OpenIntent`, `DeleteIntent`, `SetValueIntent`, `PlayVideoIntent`,
  `AudioPlaybackIntent`, `LiveActivityIntent`, `UndoableIntent`, `CancellableIntent`, `LongRunningIntent`,
  `WidgetConfigurationIntent`, `ControlConfigurationIntent`, `PredictableIntent`, `DeprecatedAppIntent`, ...) are
  declared with their defaults, so intents that adopt them compile and run.
- **Parameter options.** Every `@Parameter(...)` initializer iOS has (ranges, control styles, units, content
  types, `optionsProvider:`, `query:`, `resolvers:`, input options, person and currency options) keeps its options,
  and the parameter's context (`IntentParameterContext`) reads them back. The resolvers (`IntFromStringResolver`,
  `DoubleFromIntResolver`, `URLFromStringResolver`, `BoolFromStringResolver`, ...) convert values and check
  `inclusiveRange:`; `ResolverSpecificationBuilder` builds their lists.
- **Prompts.** `requestValue` (text field, Yes/No buttons, or the cases of an `AppEnum`), `requestDisambiguation`
  (one button per choice), `requestConfirmation` (on a parameter or an intent) and `requestChoice(between:)` show
  an alert. Cancel throws `AppIntentError.userCancelled`, as declining does on iOS.
- **Dependencies.** `AppDependencyManager` (`add(key:dependency:)` in its plain, throwing and asynchronous forms)
  and `@Dependency` / `AppDependency`, read by key and type. Asynchronous ones are made before `perform()` when the
  intent runs with `callAsFunction`.
- **Donations.** `donate()` and `IntentDonationManager` record what ran in the process, and
  `deleteDonations(matching:)` removes them by identifier, entity or intent type.
- **Entities and queries.** `AppEntity` with `@Property` (`EntityProperty`), `TransientAppEntity`,
  `IndexedEntity`, `AppEnum`, `DisplayRepresentation` (with `Image`), `TypeDisplayRepresentation`, `EntityQuery`,
  `EntityStringQuery`, `EnumerableEntityQuery`, `UniqueAppEntity`, `IntentValueQuery`, `EntityPropertyQuery` with
  its comparators, properties and sorting options, `EntityIdentifier` (read back from its description for types
  used in the process), `EntityCollection` (resolved through the entity's default query), `FileEntity` and
  `SyncableEntityIdentifier`. Sectioned results use `IntentItemCollection`, `IntentItemSection` and `IntentItem`
  with their builders. `CSSearchableIndex.indexAppEntities` and the deletes go to the Spotlight index.
- **Values.** `IntentFile`, `IntentPerson`, `IntentPaymentMethod`, `IntentCurrencyAmount`, `StringSearchCriteria`,
  `Measurement`, `Duration`, `CLPlacemark` and the collection types are intent values.
- **URLs.** `URLRepresentableIntent`, `URLRepresentableEntity` and `URLRepresentableEnum` fill their templates
  (`"https://example.com/items/\(.id)"`), percent-encoding each value. `OpenURLIntent` opens its URL with
  `UIApplication.open`, and running a `URLRepresentableIntent` that has no `perform()` of its own opens its URL.
- **Shortcuts and summaries.** Parameter summaries (`Summary`, `When ... otherwise:`, `Switch` with `Case` and
  `DefaultCase`), `AppShortcutsProvider` with `AppShortcut`, its phrases (`\(.applicationName)`,
  `\(\.$parameter)`), its result builder and its parameter presentations (`ParameterPresentation`, `Summary`,
  `OptionsCollection`), and `IntentPrediction` / `IntentPredictionsBuilder` are kept as declared.
- **Schemas.** `@AppIntent(schema:)`, `@AppEntity(schema:)` and `@AppEnum(schema:)` (and the deprecated
  `@AssistantIntent(schema:)`, `@AssistantEntity(schema:)` and `@AssistantEnum(schema:)`) take every schema of
  `AppSchema` and `AssistantSchemas` (`.photos.createAlbum`, `.mail.message`, ...). The macros, in the
  `AppIntentsMacros` plugin as on iOS, conform the type to `AppIntent`, `AppEntity` or `AppEnum` and to
  `AssistantSchemaIntent`, `AssistantSchemaEntity` or `AssistantSchemaEnum`, whose defaults give it a title
  ("Create Album"), a type display representation and its cases' display representations from the schema's and
  cases' names. `@AppIntent(.tool)` and `@AppEntity(.generable)` add `ToolIntent` and `GenerableEntity`.
- **Computed properties and union values.** `@ComputedProperty` and `@DeferredProperty` give an entity's computed
  property a `$name` `EntityProperty` with the attribute's title (or the name in words), description, visibility
  and Spotlight key; a synchronous getter's value is read into it. `@UnionValue` gives an enum of one-value cases
  its `Cases` enum (an `AppEnum` of the case names), `allIntentValueTypes` and `asIntentValue`. An entity that is a
  `RawRepresentable` enum gets its `id`, `defaultQuery` (searching its cases' titles) and display representation
  from its cases. `IntentValueRepresentation` converts an item to and from an `IntentPerson` or `IntentFile`.

`LocalizedStringResource`, `String.LocalizationValue`, `CustomLocalizedStringResourceConvertible` and
`String(localized:)`, which Android's Foundation lacks, are in `UIKitFoundationShims`, which `AppIntents` re-exports
(as AppIntents re-exports Foundation on iOS). An interpolation becomes a format specifier in the key (`%@` for
strings, `%lld` for integers, `%lf` for floating-point numbers), as with Apple's.

Parameters and properties are classes, as on iOS: an intent's non-mutating methods can set them, and `$parameter`
identifies one, e.g. to queue a test's answers against it. Results keep what they were made with
(`IntentResultContainer`'s `value`, `dialog`, `nextIntent`), so a test can call `perform()` and read them.

**Limits:**

- **Nothing outside the app runs intents.** Android has no Siri or Shortcuts: no intent is discovered or offered
  as a shortcut, and donations are never suggested. An Android launcher shortcut or app widget that should run an
  intent calls it from the app.
- **Prompts need a window.** With no key window to show the alert in, the requests throw
  `AppIntentError.noSystemPrompt`. `requestConfirmation(...) { snippet }` shows the dialog, not the view.
  `continueInForeground` and `requestToContinueInForeground` return at once: the app is already in the foreground.
- **System context.** `systemContext.currentMode` is always `.foreground` and `canContinueInForeground` is
  false. `progress` gives a new, unobserved `Progress` each time it's read, so values set on it aren't kept.
- **Unset values.** Reading a parameter or property that was never set gives its default, or nil if it's
  optional; a non-optional one stops the program, as on iOS. Setting an optional one to nil unsets it, so its
  default applies again and `valueState` is `.unset`. A `@Dependency` that was never added and has no default
  stops the program when read, as on iOS.
- **Widget and control configuration intents** can't be performed: their `perform()` throws
  `AppIntentError.notPerformable`, as the system never performs them on iOS either.
- **Transient entity identifiers.** A `TransientAppEntity`'s `id` comes from its first `@Property`, which its
  copies share, so it's the same on every read and different for each `init()`. An entity with no `@Property`
  has one `id` for its whole type: give it an `id` of its own if instances need telling apart.
- **Schemas are names only.** No assistant reads a schema on Android, so nothing checks that a type has the
  parameters and properties its schema asks for, as Xcode does for iOS; the type is an ordinary intent, entity or
  enum. Each schema value's identifier is AndroidKit's own `domain.member` (`photos.createAlbum`), not iOS's.
  `isAssistantOnly` is false. Of the system intent kinds the schema macros may add, `OpenIntent`, `DeleteIntent`,
  `ShowInAppSearchResultsIntent`, `AudioPlaybackIntent`, `AudioRecordingIntent` and `URLRepresentableIntent` are
  added when the schema's name implies them (`open...`, `delete...`, `search...`, `.audio.play...`) and the type
  has the member each needs (`target`, `entities`, `criteria`, `urlRepresentation`); `LiveActivityIntent` and
  `UniqueAppEntity` never are, and `FileEntity` only when the entity's `ID` is `FileEntityIdentifier`. Add them by
  hand where iOS's macro would. The macros add no attributes to the type's members.
- **Computed properties.** A `@DeferredProperty`'s `$name` has no value (it would need the asynchronous getter),
  and neither has an `EntityProperty` made with `getter:`, `getSetter:` or `asyncGetter:`. A property with no
  written type gets no `$name`. `authenticationPolicy:` and `customIndexingKey:` are accepted and dropped.
- **Union values** must be enums whose cases each carry exactly one value, as on iOS.
- **Entity snippets.** `SnippetRepresentableEntity`, `EntitySnippetContent` and its builder are kept as
  declared so the code builds; nothing shows a snippet on Android.
- **Kept, not acted on.** `AppShortcutsProvider.negativePhrases` and `NegativeAppShortcutPhrase` keep their text
  (no assistant reads them); `AppEntityContext` and `AudioContext` are plain values; an action button's intent
  (`.result(actionButtonIntent:...)`) and Live Activity identifier are kept on the result, which nothing shows. A
  `CSSearchableItem`'s or attribute set's `relatedAppEntityIdentifier` (which `associateAppEntity` sets) is kept in
  the attribute set, as a custom attribute named `_relatedAppEntityIdentifier`, and reads back for entity types
  used in the process. `IndexedEntityQuery.reindexAllEntities` indexes the query's suggested entities (all of
  them, for an `EnumerableEntityQuery`) in the default index; nothing on Android asks for it. An `EntityProperty`
  encodes as its value alone (or nil), so a decoded one has an empty title.
- **Not written yet:** the other `Transferable` representations and `IntentResponseStream` are generated stubs.
  `IntentPerson` transfers only as itself (an `IntentValueRepresentation`). `canImport(AppIntents, _version:
  ...)` is false: the module has no version.
- **Not available on Android** (`@available(Android, unavailable)` or generated as unavailable, see
  [AppIntents.tsv](Tools/UIKitStubGen/Unavailable/AppIntents.tsv)): on-screen entities
  (`AppEntityUIElement`), Focus filters (`SetFocusFilterIntent`), the Smart Stack
  (`RelevantIntentManager`, `RelevantEntities`), system shortcuts (`RunSystemShortcutIntent`), PushToTalk, lock
  screen camera capture, workout controls, `AppIntentsExtension` and `updateAppShortcutParameters()`. Each needs
  part of iOS that Android doesn't have.
- **Snippet views.** `.result(view:)`, `.result(dialog:view:)`, `.result(value:dialog:view:)` and
  `requestConfirmation(...) { snippet }` take SwiftUI views and `@ViewBuilder` closures, as on iOS
  ([SwiftUISupport.swift](Sources/AppIntents/SwiftUISupport.swift)), so AppIntents depends on AndroidKit's SwiftUI;
  nothing shows the view on Android. Disfavored forms that take a view of any type are kept for code shared with
  targets that don't import SwiftUI. `ShowsSnippetView` takes any result whose snippet is a view or none (`Never`,
  a view on iOS), so `.result()` and `.result(dialog:)` can be returned as one.
- **`Never` is an `AppIntent`.** It stands for "no intent to open" in result types, so `Never.init()` exists and
  stops the program.
- **Localization.** Keys are looked up in the bundle's tables for the app's current language with
  `Bundle.localizedString(forKey:value:table:)`; a resource's `locale` only formats its numbers.

#### Intents

All of SiriKit's intent domains, as an intents extension and the app share them: messages (`INSendMessageIntent`,
`INSearchForMessagesIntent`, `INEditMessageIntent`, `INUnsendMessagesIntent`, `INMessage`, stickers, reactions,
link metadata), calls (`INStartCallIntent`, `INSearchCallHistoryIntent`, `INCallRecord`, call groups and filters),
payments (`INSendPaymentIntent`, `INRequestPaymentIntent`, accounts, bills, transfers, `INCurrencyAmount`,
`INBalanceAmount`), ride booking (`INRequestRideIntent`, `INListRideOptionsIntent`, `INGetRideStatusIntent`,
`INRideOption`, `INRideStatus`, `INRideDriver`, `INRideCompletionStatus`, `INPriceRange`), workouts, media
(`INPlayMediaIntent`, `INAddMediaIntent`, `INSearchForMediaIntent`, `INUpdateMediaAffinityIntent`, `INMediaItem`,
`INMediaSearch`, `INMediaDestination`), photos, lists and notes (`INTask`, `INTaskList`, `INNote`, triggers), the
car domains (CarPlay's climate, seat, radio and profiles, the car commands and `INCar`), visual codes, Focus
sharing, and the reservations apps donate (flights, trains, buses, boats, rental cars, lodging, ticketed events and
restaurants). Each intent comes with its response, response code and `...IntentHandling` protocol, with the
`...DomainHandling` protocols that group them, and every resolution result with its unsupported and confirmation
reasons. Also `INIntentError` (bridged to `NSError` in `INIntentErrorDomain`), the `...IntentIdentifier` names,
`INSpeakable`, `INObject`, `INObjectCollection` and `INObjectSection`, `INFile`, `INParameter` with
`INInteraction.parameterValue(for:)`, `INIntent`'s key-path `setImage(_:forParameterNamed:)`,
`image(forParameterNamed:)` and `keyImage()`, `INShortcut`, `INRelevantShortcut` with its relevance providers and
card template, `INPreferences`, `INRecurrenceRule`, `INPersonRelationship`, `NSUserActivity`'s
`suggestedInvocationPhrase` and `shortcutAvailability`, and `NSString.deferredLocalizedIntentsString(with:...)`.

The restaurant-booking domain an intents extension implements for Maps' table booking: the intents
`INBookRestaurantReservationIntent`, `INGetAvailableRestaurantReservationBookingsIntent`,
`INGetAvailableRestaurantReservationBookingDefaultsIntent`, `INGetUserCurrentRestaurantReservationBookingsIntent` and
`INGetRestaurantGuestIntent`, each with its response, response code and `...IntentHandling` protocol; the values
`INRestaurant`, `INRestaurantGuest` (an `INPerson`), `INRestaurantGuestDisplayPreferences`, `INRestaurantOffer`,
`INRestaurantReservationBooking`, `INRestaurantReservationUserBooking` (with its status) and `INTermsAndConditions`;
`INExtension` and `INIntentHandlerProviding`. An app or a test can make the extension and call its handlers
directly.

`INFocusStatusCenter` (`default`, `authorizationStatus`, `requestAuthorization` with a completion handler or
`async`, `focusStatus`) reports Android's Do Not Disturb: `isFocused` is true while
`NotificationManager.getCurrentInterruptionFilter()` holds notifications back (priority only, alarms only or
none), false while it lets them all through, read through JNI each time it's asked
([DeviceFeatures.swift](Sources/AndroidJNIServices/DeviceFeatures.swift)). Tests can set
`DeviceFeatureServices.focusStatusOverride` (UIKitPlatform) to a fake `FocusStatusService`.

The types are plain Swift: intents and values keep what they're made with (an intent made with `init()` has its
fields empty or at their first case, as on iOS), and value types such as `INCurrencyAmount`, `INMediaItem` or
`INTask` compare and hash by their fields. Enum cases, option sets and string constants have iOS's raw values
(`INPersonHandleLabel.home` is `com.apple.intents.PersonHandleLabel.Home`).

**Limits:**

- **No Siri.** Nothing sends intents, so no `INExtension` is loaded and no handler is called but by the app.
  `NSUserActivity.interaction` and `NSExtensionContext.intent` are always nil. `INPreferences.siriAuthorizationStatus()`
  is `.restricted`, as on a device where Siri is turned off by policy, `requestSiriAuthorization` calls back with it
  on the main queue without asking, and `siriLanguageCode()` is the user's preferred language.
- **Unavailable on Android.** What only Siri or the system reads is marked `@available(Android, unavailable)`, so
  using it is a compile error that says why (code shared with iOS wraps it in `#if !os(Android)`):
  `INInteraction`'s `donate` and deletes, `INVocabulary`, `INVoiceShortcutCenter`, `INRelevantShortcutStore`,
  `INUpcomingMediaManager` and `INUserContext.becomeCurrent()`. Their types and values stay available.
- **Focus is Do Not Disturb.** Android has one Do Not Disturb state rather than Focus modes, and every app may read
  it, so `requestAuthorization` grants at once without asking. The answer is kept in the standard user defaults, so
  `authorizationStatus` is `.notDetermined` until the app has asked once, then `.authorized`, and `isFocused` is nil
  until then, as on iOS. It's nil too when Android doesn't say, and without the services
  (`NDKPlatform.servicesFactory = nil`, or off Android). Nothing tells the app when it changes (iOS's
  `INShareFocusStatusIntent` comes from Siri): read it again when it matters.
- **Recurrence rules and coding.** `INDateComponentsRange(ekRecurrenceRule:)` keeps an EventKit rule's interval,
  frequency and weekly days (not its end or other day lists), and `ekRecurrenceRule()` is nil for a range that
  repeats every minute or hour, which EventKit can't. `INRideOption` is `NSSecureCoding` for its name, pickup date,
  metered fare flag, texts and identifier; its price range, party sizes, fare lines, badge image and booking
  activity aren't coded. Its `NSNumber` form of `usesMeteredFare` isn't there (Swift can't declare two properties
  of one name; the `Bool?` form is).
- **Handling protocols are Swift protocols.** The completion form of each `handle` is required. Every `confirm` and
  `resolve...` has a default (`confirm` calls back with a `.ready` response, or `.success` where the code has no
  `ready`, `resolve...` with `notRequired()`, or no results where it returns an array). The `async` forms are
  requirements too, whose defaults call the completion forms, so a handler can implement either form of an optional
  method; called through the completion form, a method implemented only in its `async` form gets the default.
  `@objc(handle...:completion:)` names on handler methods don't compile (see [ObjectiveC](#objectivec)):
  drop them.
- **Async forms.** An `async` form returns the first response its completion form calls back with and ignores later
  ones; a completion form that never calls back leaves the `async` caller waiting.
- **Resolution results.** Results are made with their class methods as on iOS; `init()`, unavailable on iOS, is
  public here because those methods return `Self`. Nothing reads a result but the app.
- **Initializers iOS makes unavailable** (`init()` of responses, reservations, `INPerson` and other values) are
  internal here, so they can't be called either.
- **Parameters.** `INParameter(keyPath:)` keeps the Swift key path and `parameterValue(for:)` reads with it; its
  `parameterKeyPath` is the key path's description, as Swift can't name an `open` property's key path.
  `INParameter(for:keyPath:)` names a stored property, read through `Mirror`. `keyImage()` is the image set last.
- **Deprecated properties are separate.** A deprecated property and its replacement (`INSendMessageIntent`'s
  `groupName` and `speakableGroupName`, say) are stored apart: each reads what its own initializer was given.
- **Places.** `INRestaurantReservation`'s `restaurantLocation` is a CoreLocation `CLPlacemark` and `INRestaurant`'s
  `location` a `CLLocation`, so Intents depends on CoreLocation and Contacts.
  `CLPlacemark(location:name:postalAddress:)`, which Intents adds on iOS, comes from CoreLocation here (see its
  limits); it copies the address's parts into the placemark (empty parts read as nil) and keeps the address as its
  `postalAddress`. `INSendMessageIntent` and `INStartCallIntent` are UserNotifications'
  `UNNotificationContentProviding`, which `updating(from:)` doesn't support on Android.
- **Images and files.** `INImage` loads nothing: it keeps the name, data or URL it was made with. `INFile` made with
  a URL reads its `data` from the file each time; `removedOnCompletion` deletes nothing.
- **Defaults.** As on iOS, `INRestaurantReservationBooking`'s `isBookingAvailable` starts true and its
  `requires...` flags false; `INRestaurantGuestDisplayPreferences` starts with every field shown and editable and
  neither name part optional. A response's `providerImage` starts as an image with an empty name. `INRestaurantGuest`'s `personHandle` is nil; its `displayName` is the name's parts or else the email
  address or phone number. `INIntent.identifier` is made up when the intent is made; `intentDescription` is nil,
  as there are no intent definition files.
- **No copying or coding.** The values aren't `NSCopying` or `NSSecureCoding`: properties keep the object they're
  given rather than a copy, so changing an offer or guest after assigning it changes the booking or intent too.
- **Guest equality.** An `INRestaurantGuest` equals another guest when its person fields, phone number and email
  address match, and equals a plain `INPerson` when the person fields match.
- **`INSpeakable`.** `INSpeakableString` and `INPerson` (with its subclasses) conform; `INObject` doesn't, as its
  `alternativeSpeakableMatches` is `[INSpeakableString]?` where the protocol asks for `[any INSpeakable]?`.
- **Custom intents** from intent definition files aren't generated.

#### WidgetKit

`WidgetCenter` (`reloadTimelines(ofKind:)`, `reloadAllTimelines()`, `getCurrentConfigurations`,
`currentConfigurations()`, `currentPushInfo`), `WidgetFamily`, `TimelineEntry`, `TimelineEntryRelevance`,
`Timeline`, `TimelineReloadPolicy`, `TimelineProvider` (with `relevance()`) and `TimelineProviderContext`, which has
an initializer here so an app can call its provider itself. Widgets configured with a SiriKit intent:
`IntentTimelineProvider`, `IntentConfiguration` and `IntentRecommendation`; with an App Intent
(`WidgetConfigurationIntent`): `AppIntentTimelineProvider` (its `async` snapshot and timeline get the intent),
`AppIntentConfiguration`, `AppIntentRecommendation` and `WidgetRelevanceAttribute(configuration:group:)`. Relevance (`WidgetRelevance`,
`WidgetRelevanceAttribute` with a group, `WidgetRelevanceGroup`), controls (`ControlCenter`, `ControlInfo`,
`ControlValueProvider`, `ControlPushHandler`, `ControlPushInfo`), widget push (`WidgetPushHandler`,
`WidgetPushInfo`), `WidgetInfo` as `Identifiable` and `Hashable`, and the values widgets are described with
(`WidgetRenderingMode`, `WidgetAccentedRenderingMode`, `WidgetLocation`, `WidgetMountingStyle`, `LevelOfDetail`,
`ActivityFamily`, `ActivityPreviewViewKind`). Widget `#Preview`s with a timeline, a timeline provider, or an intent
and its provider compile and expand to nothing (see [Previews](#previews)). All of it is Swift: Android has no
WidgetKit, so nothing here goes through Java.

**Limits:**

- **No WidgetKit widgets.** Android's home-screen widgets are app widgets, declared in the manifest and drawn with
  `RemoteViews`, so nothing asks a provider for entries: reloads do nothing, and no widgets or controls are installed
  (`currentConfigurations()` and `currentControls()` are empty, `currentPushInfo` is nil, and push handlers are never
  called). To show the same data in an Android app widget, call the provider from the widget's code. Relevance is
  kept but never read, as Android has no smart stacks. The reloads aren't marked unavailable: they behave as on an
  iPhone where the user added none of the app's widgets, and apps call them whenever their data changes.
- **SwiftUI.** `Widget`, `WidgetConfiguration`, `StaticConfiguration`, `IntentConfiguration`, the configuration
  modifiers (`supportedFamilies`, `configurationDisplayName`, `description`, `contentMarginsDisabled`,
  `containerBackgroundRemovable`, `promptsForUserConfiguration`, `pushHandler`, `supportedMountingStyles`,
  `supplementalActivityFamilies`, `onBackgroundURLSessionEvents`), `widgetURL`, `containerBackground(for:)` and the
  widget environment values are declared in WidgetKit, on AndroidKit's SwiftUI
  ([Widgets.swift](Sources/WidgetKit/Widgets.swift)), where iOS's `Widget` and `WidgetConfiguration` are SwiftUI's
  own. A widget's `main()` makes the widget and returns; the modifiers (`widgetAccentable`, `widgetLabel`,
  `widgetCurvesContent`, `activityBackgroundTint`, `controlWidgetStatus`, …) return the view or configuration
  unchanged. `AccessoryWidgetBackground` draws a translucent gray. In the app's views the environment reports what a
  view outside a widget has: `widgetRenderingMode` is `.fullColor`, `levelOfDetail` `.default`, `showsWidgetLabel`
  false, `widgetContentMargins` 16 points on each edge (Android's default app widget padding), and
  `environmentVariants` has none.
- **App Intent widgets** are called by the app, like the others: `widgetConfigurationIntent(of:)` and
  `ControlInfo.configurationIntent(of:)` are nil, as no widgets or controls are installed, and recommendations are
  kept but never shown.
- **Unavailable on Android:** the Dynamic Island (`DynamicIsland` and its regions and modes, and
  `dynamicIsland(verticalPlacement:)`), which Android doesn't have, and control widgets (`ControlWidget`'s `main()`,
  `ControlWidgetButton`, `ControlWidgetToggle` and their default labels, `StaticControlConfiguration`,
  `AppIntentControlConfiguration`, `AppIntentControlValueProvider`), as Android's Quick Settings tiles are services
  the app declares, not views a widget describes ([WidgetKit.tsv](Tools/UIKitStubGen/Unavailable/WidgetKit.tsv)).
- **Not provided:** Live Activities
  (`ActivityConfiguration`, `ActivityViewContext`), which need ActivityKit; relevance by `RelevantContext`; and
  `WidgetPreviewContext`.

#### CoreSpotlight

Android has no system-wide search that apps feed, so the index is the app's own, and its items are found by the
app's own searches. `CSSearchableIndex` (`default()`, named indexes with a protection class, indexing, updating
with `isUpdate`, deleting by identifier or domain, batches with client state, with completion handlers or `async`)
keeps the items in a binary property list in the app's Application Support folder, shared by all index names, and
drops them when they expire. `CSSearchableItemAttributeSet` has every attribute iOS's has, plus custom ones
(`CSCustomAttributeKey`, `setValue(_:forCustomKey:)`), `CSPerson` for authors and recipients, and
`NSUserActivity.contentAttributeSet`.

- `CSSearchQuery` takes Spotlight's query strings: comparisons (`==`, `!=`, `<`, `>`, `<=`, `>=`) of an attribute
  (a property name such as `title`, a `kMDItem` name, a custom key, or `*` for any text) with a string, a number or
  a `$time.` value (`now`, `today`, `yesterday`, `this_week`, `this_month`, `this_year`, `iso(...)`), `InRange`,
  `&&`, `||`, `!` and parentheses. Strings take `*` and `?` wildcards and the `c`, `d` and `w` modifiers. Results
  come through `foundItemsHandler` and `completionHandler` on a background queue, or the `results` async
  sequence, with the attributes named in the context's `fetchAttributes`; `filterQueries` narrow them and
  `protectionClasses` pick the indexes' protection classes.
- `CSUserQuery` searches for what the user typed: each word must start a word of the item's text, in any case and
  accents. Titles and display names weigh most, then keywords and descriptions, and items the user picked
  (`userEngaged(_:visibleItems:interaction:)` with `.select`) rank higher. Suggestions (`CSSuggestion`, up to
  `maxSuggestionCount`, none by default) are titles, display names and keywords that complete the last word, through
  `foundSuggestionsHandler`, `suggestions` or `responses` (the suggestions, then the items).
- `CSSearchableItemAttributeSet`'s attributes are also `SearchableItemAttribute` values, whose raw value is the
  property's name.

**Limits:**

- **Nothing outside the app sees the index.** No system search shows the items, so no Spotlight activity
  (`CSSearchableItemActionType`, `CSQueryContinuationActionType`) opens the app. App Search
  (`androidx.appsearch`) is the nearest Android API for an app that wants Android's own search.
- **Unavailable on Android:** `CSImportExtension` and `CSIndexExtensionRequestHandler`, extensions the system
  Spotlight runs, which Android has no counterpart of.
- **Not provided:** `CSLocalizedString`, as Android's Foundation can't be subclassed for `NSString` outside it.
- **No reindexing or system updates.** The index keeps what it's given, so the delegate is never asked to reindex
  or for items, `searchableItemsDidUpdate(_:)` is never called, and `isPriority`, `textContentSummary` and
  `updateListenerOptions` have no effect. The protection class is recorded (Android encrypts app storage).
- **Matching is literal.** There's no stemming, synonyms or semantic search (`disableSemanticSearch` is recorded
  only), the `t` modifier is ignored, and suggestions carry no highlight attribute.
- **Indexes share items and the file.** Every `CSSearchableIndex` sees the same items; each name has its own client
  state. The file is rewritten after each change, which suits app-sized indexes, not very large ones.

#### Messages

`MSMessagesAppViewController` (with its conversation and presentation methods to override, and
`MSMessagesAppTranscriptPresentation`), `MSConversation`, `MSMessage`, `MSSession`, `MSMessageTemplateLayout`,
`MSMessageLiveLayout`, the presentation style and context, and `MSMessageErrorCode` with iOS's codes.

Stickers work as views: `MSSticker(contentsOfFileURL:localizedDescription:)` checks the file as Messages does (a
file URL to an existing, readable PNG, APNG, GIF or JPEG of at most 500 KB) and throws an `NSError` in
`MSStickersErrorDomain` with the matching `MSMessageErrorCode` otherwise. `MSStickerView` shows a sticker's image
(and plays its frames, for an image UIKit decodes with frames), `MSStickerBrowserView` lays its data source's
stickers out in a scrolling grid of as many columns of `MSStickerSize`'s cells as fit, and
`MSStickerBrowserViewController` is a browser's controller and data source, to subclass. The critical messaging
values (`MSRecipient`, `MSCriticalMessage`, `MSCriticalMessagingAuthorizationStatus`, `MSCriticalMessagingError`,
which is a `LocalizedError` and `CustomNSError`) are plain values.

**Limits:**

- **No Messages app.** Nothing hosts an iMessage app: the controller's conversation methods are never called,
  `activeConversation` is nil and `presentationStyle` is `.expanded`. `requestPresentationStyle` changes nothing,
  and `dismiss()` dismisses the controller if it was presented. It can be shown as an ordinary view controller.
  The transcript presentation's tint and corner radius are never read.
- **No conversations.** There's no Messages conversation to put anything in, so `MSConversation`'s insert and send
  methods (messages, stickers, text and attachments, with completion handlers and async) are unavailable on Android
  (a compile error there). Share with `UIActivityViewController` instead. In Linux builds, which ignore the
  attribute, they call back on the main queue with `MSMessageErrorCode.apiUnavailableInPresentationContext` in
  `MSMessagesErrorDomain`, and their async forms throw it. The conversation's participants and selected message are
  there (none).
- **Stickers stay in the app.** Tapping or dragging a sticker doesn't put it anywhere. An animated GIF or APNG shows
  its first frame (UIKit decodes one frame of a file).
- **Not provided yet:** `MSCriticalSMSMessenger` and `MSUPIRequest` (both would send SMS through `SmsManager`).

#### UserNotificationsUI

`UNNotificationContentExtension`, with defaults for its optional members (a response handler that dismisses and
forwards the action, and no media button), `UNNotificationContentExtensionResponseOption`,
`UNNotificationContentExtensionMediaPlayPauseButtonType`, and `NSExtensionContext`'s notification methods, with
`notificationActions` (kept, never shown) and `open(_:completionHandler:)`, which opens the URL as the app's
`UIApplication.open` does. `UNNotification` and `UNNotificationResponse` are the
[UserNotifications](#usernotifications) module's.

**Limits:**

- **No content extensions.** Android lays out notifications itself, so no view controller is shown for one and
  nothing calls the protocol's methods.
- **Unavailable on Android:** `NSExtensionContext`'s `performNotificationDefaultAction()`,
  `dismissNotificationContentExtension()`, `mediaPlayingStarted()` and `mediaPlayingPaused()` act for a content
  extension, which Android never shows, so using them there is a compile error that says so. On Linux they do nothing.

### Security

The keychain item calls, `SecItemAdd`, `SecItemCopyMatching`, `SecItemUpdate` and `SecItemDelete`, for generic and
internet passwords, keys, certificates and identities, with the `kSec` keys and values they take, iOS's `errSec`
and `errSSL` result codes, plus `SecCopyErrorMessageString` and `SecRandomCopyBytes`. Queries are written as on iOS,
as `[String: Any]`, `[String: AnyObject]` or `[CFString: AnyObject]` dictionaries cast `as CFDictionary`, with
results read into a `CFTypeRef?`. The module also declares the CoreFoundation names these calls use (`CFString`,
`CFDictionary`, `CFArray`, `CFTypeRef`, `CFData`, `CFDate`, `CFError`, `CFBoolean`, `kCFBooleanTrue` and
`kCFBooleanFalse`), `OSStatus`, `noErr` and `DarwinBoolean`, Dispatch's C names `dispatch_queue_t` and
`dispatch_data_t` (aliases of `DispatchQueue` and `DispatchData`, where iOS's are Dispatch's object types), and re-exports `CFAllocator` and
`kCFAllocatorDefault` from CoreGraphics. `NSOSStatusErrorDomain` comes from Foundation.

The rest of the API is written in Swift on swift-crypto, with no Apple code:

- **Keys.** `SecKey` with `SecKeyCreateRandomKey`, `SecKeyCreateWithData`, `SecKeyCopyExternalRepresentation`,
  `SecKeyCopyPublicKey`, `SecKeyCopyAttributes`, `SecKeyCreateSignature` and `SecKeyVerifySignature`,
  `SecKeyCreateEncryptedData` and `SecKeyCreateDecryptedData`, `SecKeyCopyKeyExchangeResult`,
  `SecKeyIsAlgorithmSupported` and the older `SecKeyGeneratePair`, `SecKeyRawSign`, `SecKeyRawVerify`,
  `SecKeyEncrypt` and `SecKeyDecrypt`. RSA (1024 to 4096 bits, PKCS #1 and X9.63 external forms) and EC keys on
  P-256, P-384 and P-521 (X9.63 forms) sign with PKCS #1 v1.5, PSS and ECDSA (X9.62 and RFC 4754 signatures),
  encrypt with PKCS #1, OAEP (SHA-1 and SHA-256) and the ECIES `SecKeyAlgorithm`s (standard and
  cofactor, X9.63 KDF, AES-GCM), and exchange keys with ECDH. `kSecAttrTokenIDSecureEnclave` makes a P-256 key in
  the Android Keystore: its private key never leaves the Keystore, and it signs (ECDSA) and agrees (ECDH) there.
- **Certificates.** `SecCertificate` reads DER or PEM X.509 certificates: `SecCertificateCreateWithData`,
  `SecCertificateCopyData`, `SecCertificateCopySubjectSummary`, `SecCertificateCopyCommonName`,
  `SecCertificateCopyEmailAddresses`, `SecCertificateCopyNormalizedIssuerSequence` and
  `SecCertificateCopyNormalizedSubjectSequence`, `SecCertificateCopySerialNumberData`, `SecCertificateCopyKey`
  and the older `SecCertificateCopyPublicKey` and `SecCertificateCopySerialNumber`.
- **Trust.** `SecPolicyCreateBasicX509`, `SecPolicyCreateSSL`, `SecPolicyCreateRevocation` and
  `SecPolicyCreateWithProperties`, and `SecTrust` with `SecTrustCreateWithCertificates`, `SecTrustEvaluateWithError`,
  `SecTrustEvaluateAsyncWithError`, the older `SecTrustEvaluate` and `SecTrustEvaluateAsync`, anchors
  (`SecTrustSetAnchorCertificates`, `SecTrustSetAnchorCertificatesOnly`, `SecTrustCopyAnchorCertificates`), the
  verify date, policies, `SecTrustCopyCertificateChain`, `SecTrustCopyKey`, `SecTrustCopyResult`,
  `SecTrustCopyProperties` and exceptions (`SecTrustCopyExceptions`, `SecTrustSetExceptions`). The chain is built and
  checked in Swift: signatures (RSA and ECDSA with SHA-256, SHA-384 and SHA-512), validity dates, basic
  constraints and path length, key usage, critical extensions and, for TLS, the extended key usage, the host name
  against the subject alternative names, RSA key sizes and certificate lifetimes. The system's roots are read
  from the platform's CA store (`/apex/com.android.conscrypt/cacerts` or `/system/etc/security/cacerts` on
  Android).
- **Identities.** `SecIdentity` (`SecIdentityCopyCertificate`, `SecIdentityCopyPrivateKey`), stored certificates
  and private keys found as `kSecClassIdentity` items, and `SecPKCS12Import` (on Android, through
  `java.security.KeyStore`).
- **The rest.** `SecAccessControlCreateWithFlags`, `SecCreateSharedWebCredentialPassword`, the `sec_certificate_t`,
  `sec_identity_t` and `sec_trust_t` wrappers with `sec_retain` and `sec_release`, the TLS cipher suite and
  protocol version values (`SSLCipherSuite`, `tls_protocol_version_t`, `tls_ciphersuite_t`) and the
  `kSecAttr`, `kSecPolicy`, `kSecTrust`, `kSecImport` and `kSecPropertyKey` constants.

On Android, the items are kept in one file, `androidkit/keychain.bin` in the app's files directory, encrypted with
AES-GCM under a 256-bit key that's made in the Android Keystore (`AndroidKeyStore`, alias `androidkit.keychain`)
and never leaves it. `AndroidKeystoreCipher` calls `KeyStore`, `KeyGenerator`, `KeyGenParameterSpec` and `Cipher`
through JNI, so it needs no Java in the APK, and works on any thread. The file is read once, at the first SecItem
call, and rewritten (atomically) after each change, so a call that changes an item takes one Keystore operation and
one file write. Off Android, for tests, the items are kept in memory.

`AndroidKeychain.storage` is AndroidKit's own. Set it before the first SecItem call to keep items elsewhere: it
takes any `KeychainStorage`, such as `InMemoryKeychainStorage` or `EncryptedFileKeychainStorage` with any
`KeychainCipher` (`AndroidKeystoreCipher(alias:)`, or `SoftwareKeychainCipher`, AES-GCM with a key in memory, for
tests). A backend on another library, such as Jetpack Security, fits behind the same protocols.
`AndroidKeystoreCipher.javaVM` is the Java VM the cipher uses, taken from the first activity and kept for the life
of the process; set it in a process without a NativeActivity.

`import UIKit` re-exports Security, as on iOS, so a file that imports UIKit can call the SecItem functions without
`import Security`.

**Limits:**

- **`import Foundation` doesn't bring in Security.** On iOS, Foundation exposes the SecItem calls and `kSec`
  constants; Android's Foundation can't. A file that imports only Foundation (or modules that don't re-export UIKit
  or Security) needs `import Security`, or one `@_exported import Security` in a module of the app that those files
  already import.

- **Keys and certificates in the keychain.** Software keys are stored in the encrypted file like passwords;
  Keystore keys (`kSecAttrTokenIDSecureEnclave`) stay in the Keystore, and the file keeps their alias. Deleting a
  Keystore key's item deletes the Keystore entry. Identities aren't stored themselves: adding one stores its
  certificate and private key, and a `kSecClassIdentity` search pairs stored certificates with the private keys
  that match their public keys.
- **Algorithms that aren't supported** (`SecKeyIsAlgorithmSupported` returns false, and the calls fail with
  `errSecParam`): raw RSA (`rsaSignatureRaw`, `rsaEncryptionRaw`, `rsaSignatureDigestPKCS1v15Raw`), SHA-224 digests, OAEP
  with SHA-224, SHA-384 or SHA-512 and the OAEP-AES-GCM algorithms. Keystore keys
  are P-256 only, and their key exchange needs Android 12 (API 31). `SecKeyAlgorithm` raw values are AndroidKit's
  own strings, not iOS's.
- **Trust isn't Apple's trust.** Revocation, certificate transparency and OCSP aren't checked
  (`kSecRevocationRequirePositiveResponse` makes evaluation fail with `errSecIncompleteCertRevocationCheck`); SHA-1
  signatures, name constraints and unknown critical extensions fail; host names match the subject alternative
  names only (no common-name fallback; `*` only as the whole leftmost label). The system's roots are the
  platform's built-in CA store; user-installed CAs and Android's network security config aren't used. Linux reads
  `/etc/ssl/certs/ca-certificates.crt` (or `/etc/pki/tls/certs/ca-bundle.crt`, `/etc/ssl/cert.pem`). Normalized
  issuer and subject sequences are an approximation (trimmed, case-folded strings). Policies other than basic
  X.509, SSL and revocation (`SecPolicyCreateWithProperties` with another OID) return nil.
- **Access control is fail-closed.** `SecAccessControlCreateWithFlags` takes any flags, but adding an item or
  making a key whose access control needs the user (`userPresence`, `biometryAny`, `biometryCurrentSet`,
  `devicePasscode`, `applicationPassword`) returns `errSecUnimplemented` rather than storing it unprotected;
  `privateKeyUsage` is accepted.
- **`SecPKCS12Import` needs Android.** Elsewhere (tests on Linux) it returns `errSecUnimplemented`.
- **Not available on Android** (marked `@available(Android, unavailable)`, so code that uses them doesn't build):
  `kSecAttrAccessGroupToken` (no CryptoTokenKit tokens), `kSecPolicyAppleCodeSigning`,
  `kSecPolicyMacAppStoreReceipt`, `kSecPolicyAppleIDValidation`, `kSecPolicyApplePassbookSigning`,
  `kSecPolicyApplePayIssuerEncryption`, `kSecPolicyTeamIdentifier` (Apple's own certificate authorities and
  services) and `SecAccessControlCreateFlags.companion` (no paired companion device).
  `SecTrustCreateAndVerifyQWACTLSBinding` isn't implemented yet (it traps).
- **Shared web credentials are the app's passwords in Credential Manager.** `SecAddSharedWebCredential` and
  `SecRequestSharedWebCredential` save and pick password credentials with Android's `CredentialManager` (Android
  14 and later), through
  [CredentialsBridge.java](Android/java/com/soumyamahunt/androidkit/CredentialsBridge.java), which shows the
  system's sheet over the activity: saving asks the user to save the password, and requesting asks them to pick
  one. Android keeps passwords per app, not per website: the `fqdn` isn't stored, the returned dictionary's
  `kSecAttrServer` is the `fqdn` asked for (or an empty string), and there's always at most one credential, the one
  the user picked. With an `account`, a picked password for another account completes with `errSecItemNotFound`.
  A nil password, which deletes the credential on iOS, completes with `errSecUnimplemented`, as apps can't delete
  from Android's password manager. Before Android 14, without a password manager the user has set up, without the
  services (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`) or off Android, both complete with
  `errSecNotAvailable`; a dismissed sheet completes with `errSecUserCanceled`, and having no saved password with
  `errSecItemNotFound`. Completions run on a background queue. Tests can set
  `DeviceFeatureServices.credentialsOverride` (UIKitPlatform) to a fake `CredentialService`.
- **TLS options are kept, not applied.** The `sec_protocol_options_*` calls set and read back the settings of a
  `_SecProtocolOptions` (versions, cipher suites and groups, ALPN protocols, server name, identity, the verify,
  challenge and key update blocks), and the `sec_protocol_metadata_*` calls read a `_SecProtocolMetadata`, both
  AndroidKit's own classes behind `sec_protocol_options_t` and `sec_protocol_metadata_t`; on other objects they do
  nothing and return empty values. Network's connections don't hand these objects out or read them yet.
  `sec_protocol_options_are_equal` compares the settings, and is false once either has a block set. The default
  versions are TLS 1.2 to 1.3 and DTLS 1.2.
- **Access groups are one group.** `kSecAttrAccessGroup` is stored and returned, but it's not matched and not part
  of an item's identity, so two items that differ only by group are duplicates. An Android app can't share its
  items with other apps.
- **Accessibility levels are stored, not enforced.** Any `kSecAttrAccessible` value is accepted, kept and matched,
  but every item can be read while the app runs, as with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`: the
  key has no user-authentication or unlocked-device requirement.
- **Backups and reinstalls.** Uninstalling the app deletes its items (iOS keeps them). If Android's backup restores
  the file on another device, or the Keystore loses the key, the old items can't be decrypted: the keychain starts
  again empty (logged under the tag `Security`). Exclude `androidkit/keychain.bin` from backups in the app's backup
  rules to avoid restoring it. Only a key the Keystore says it doesn't have, a failed GCM tag check or a key the
  Keystore invalidated counts as lost; any other Keystore or cipher failure returns `errSecNotAvailable` and leaves
  the file alone, so a Keystore that keeps failing (for example, a key it can't recover) leaves the keychain
  unavailable rather than empty.
- **No sync.** `kSecAttrSynchronizable` is accepted and ignored, and `kSecAttrSynchronizableAny` finds every item.
- **Ignored options.** `kSecUseDataProtectionKeychain`, `kSecUseAuthenticationUI`, `kSecUseOperationPrompt`, other
  `kSecUse` keys and the `kSecMatch` options other than `kSecMatchLimit` (matching is case-sensitive).
  `kSecReturnRef` returns nothing for passwords.
- **Before the activity exists**, the calls return `errSecNotAvailable` (no Java VM or files directory yet), as
  they do when the file can't be read; a call that can't write returns `errSecIO` and changes nothing.
- **Matching.** Strings and data match by their bytes, so an account added as `Data` is found by the same account as
  a `String`; numbers match by value. A search without `kSecReturn` keys returns `errSecSuccess` and a nil result.
- **Results.** A numeric `kSecMatchLimit` of 1 is treated as `kSecMatchLimitOne` and returns one value, not an
  array; larger numbers return arrays. An item added without `kSecValueData` returns empty data for
  `kSecReturnData`.
- **Value constants are `NSString`.** Item classes, accessibility levels and match limits are `NSString` (iOS:
  `CFString`), as Swift on Android won't put a `String` into an `AnyObject` dictionary implicitly. Keys are
  `CFString` (`String`). Code that stores one of these values in a `CFString` variable needs `as String`.
- **Name clashes.** The CoreFoundation names here alias the same types as CoreGraphics' (UIKit's), so files that
  import both compile; a module that declares `kCFBooleanTrue`, `noErr` or `OSStatus` itself would clash. Packages
  that check `#if canImport(Security)` to use Apple's trust and certificate API (Alamofire's server trust
  evaluation, for example) now find `SecTrust`, `SecPolicy` and `SecCertificate` here, but code that uses calls
  this module lacks (the `sec_protocol_*` calls, for example) fails to build. None of AndroidKit's dependencies
  check it.
- **Error messages** from `SecCopyErrorMessageString` are AndroidKit's own wording.

### LocalAuthentication

`LAContext`, `LAPolicy`, `LABiometryType`, `LAError` and its codes, `LACredentialType`, `LAErrorDomain`,
`LATouchIDAuthenticationMaximumAllowableReuseDuration` and the `kLA` constants, with iOS's values.
`canEvaluatePolicy(_:error:)` asks Android, through Security's JNI calls: `.deviceOwnerAuthentication` needs a
screen lock (`KeyguardManager.isDeviceSecure`), and `.deviceOwnerAuthenticationWithBiometrics` a screen lock and
enrolled strong biometrics (`BiometricManager.canAuthenticate(BIOMETRIC_STRONG)`, or `canAuthenticate()` on Android
10). When it can't, the error is an `LAError` in `LAErrorDomain`: `passcodeNotSet`, `biometryNotEnrolled`,
`biometryNotAvailable`, or `invalidContext` after `invalidate()`. `biometryType` is set by that
call, from the device's sensors (`PackageManager`'s fingerprint, face and iris features). The localized titles and
reason, `touchIDAuthenticationAllowableReuseDuration` (capped at the maximum), `interactionNotAllowed` and
`setCredential(_:type:)` are kept on the context. CryptoKit's Secure Enclave keys take a context.

**Limits:**

- **No prompt yet.** `evaluatePolicy(_:localizedReason:reply:)` and its `async` form, `evaluateAccessControl`,
  `domainState` and the rights API (`LARight`, `LAPersistedRight`, `LARightStore`, `LASecret`, `LAPrivateKey`,
  `LAPublicKey`, `LAEnvironment` and the requirement types) are generated stubs, which stop the app: Android's
  BiometricPrompt could do them, and nobody has written that. Check `canEvaluatePolicy` first. `LARight()`,
  `LASecret.rawData` and `LAPublicKey.bytes` (an `async throws` property) aren't declared at all yet.
- **Biometrics are strong biometrics.** Android's weaker classes (most face unlock) don't count, as iOS's
  biometrics are all strong; `biometryType` names a face sensor all the same. On Android 10, `canAuthenticate()`
  doesn't say which class.
- **No lockout.** `BiometricManager` doesn't say when biometrics are locked out, so `canEvaluatePolicy` never gives
  `biometryLockout`; its other answers (no hardware, hardware unavailable, a security update needed) are
  `biometryNotAvailable`. Before the first activity starts, and on Linux, it says `passcodeNotSet`.
- **Not available on Android** (a compile error that says why): the companion policies
  (`deviceOwnerAuthenticationWithCompanion`, `deviceOwnerAuthenticationWithBiometricsOrCompanion`),
  `LACompanionType` and `LADomainStateCompanion`, as no watch or other device unlocks an Android device, and
  `evaluatedPolicyDomainState`, as Android doesn't say when enrolled biometrics change.
- **The error pointer** of `canEvaluatePolicy(_:error:)` is an `UnsafeMutablePointer<NSError?>?`, as Android's
  Foundation has no `NSErrorPointer`: `&error` passes an `NSError?` variable as on iOS.
- **`LAContext` is an `ObservableObject`** that never publishes: none of its properties change on their own.

### WebKit

`WKWebView` with `WKWebViewConfiguration`, `WKPreferences`, `WKWebpagePreferences`, `WKUserContentController`,
`WKUserScript`, `WKScriptMessage`, `WKScriptMessageHandler` and `WKScriptMessageHandlerWithReply`, `WKNavigation`,
`WKNavigationAction` and the policies, `WKFrameInfo`, `WKNavigationDelegate`, `WKUIDelegate`, `WKError`,
`WKBackForwardList`, `WKHTTPCookieStore`, `WKWebsiteDataStore`'s records, `WKURLSchemeHandler`, `WKDownload`, and
the settings and results of finding, snapshots and PDFs, and SwiftUI's `WebPage` and `WebView`. `import WebKit`
brings in UIKit (and FoundationNetworking, for `URLRequest`), as on iOS; it depends on SwiftUI for `WebView` and
its modifiers without re-exporting it.

The web view is the Android `WebView` UIWebView uses (see
[Documents, printing and notifications](#documents-printing-and-notifications)), in a panel window kept over the
view's frame and hidden while the view can't be seen. A hidden or zero-sized web view still loads pages, runs
scripts and delivers its pages' messages.

- **Loading.** `load(_:)`, `loadHTMLString(_:baseURL:)`, `load(_:mimeType:characterEncodingName:baseURL:)` and
  `loadFileURL(_:allowingReadAccessTo:)` ask the navigation delegate's `decidePolicyFor` first, and load once it
  allows. Then the delegate hears `didStartProvisionalNavigation`, `didCommit` and `didFinish` with the navigation
  `load` returned, or `didFailProvisionalNavigation` (before the commit) or `didFail` (after) with `NSURLError` codes.
  A server certificate the device doesn't trust cancels the load and fails it with
  `NSURLErrorServerCertificateUntrusted` (or `HasBadDate`, `NotYetValid`), as on iOS; there's no challenge to answer.
  Navigations the page starts (links, redirects, script) are asked about too. A redirect keeps the load's
  navigation and headers, is reported with `didReceiveServerRedirectForProvisionalNavigation`, and fails the load
  (WebKit's frame load interrupted, code 102) if the delegate cancels it. A new load, `goBack()`, `goForward()` or
  `reload()` drops the decisions still pending and ends the load in progress with `NSURLErrorCancelled`, as on iOS.
  `title`, `url`, `isLoading`, `canGoBack`, `goBack()`, `goForward()`, `reload()` and `stopLoading()` work.
- **Older SDKs' delegate methods.** Each delegate method with a completion is a requirement in both the current
  shape (`@escaping @MainActor @Sendable`) and the older one (a plain `@escaping` closure), so delegates written
  for either are called. Swift matches methods to requirements by type, where iOS matches selectors: a method with
  another closure type (say `@escaping @MainActor` without `@Sendable`) matches neither, and the default runs.
- **Messages.** Pages post to the configuration's handlers with
  `window.webkit.messageHandlers.<name>.postMessage(value)`, as on iOS, through an object AndroidKit gives the page
  (`addJavascriptInterface`). The handler gets the value converted through JSON. Handlers added or removed while a
  page is open apply to it at once.
- **User scripts** run once in each page, `atDocumentStart` ones before `atDocumentEnd` ones, in the order they were
  added. `atDocumentEnd` ones run before the delegate hears `didFinish`.
- **Scripts.** `evaluateJavaScript(_:completionHandler:)`, the forms with a frame and content world and the `async`
  forms give the result converted from JSON. `callAsyncJavaScript` runs the body as an async function with the
  arguments as its parameters, awaits what it returns and sends the value back through AndroidKit's message object;
  a thrown error fails with `WKError.javaScriptExceptionOccurred` and its message.
- **Replying handlers.** `addScriptMessageHandler(_:contentWorld:name:)`: the page's `postMessage` returns a promise
  that the handler's reply resolves, or its error text rejects. A handler may implement the `replyHandler` method or
  the `async` one.
- **Async delegate methods.** The `async` shapes of the navigation and UI delegates' decisions and dialogs are
  requirements too; the other shapes' defaults call them through `Task.immediate`, so one that returns without
  waiting answers at once, and one that waits answers later (for a page's navigation, as a late answer).
- **History.** `backForwardList` reads the Android web view's history (`copyBackForwardList`) each time, with the
  same item for a page in the same place; `go(to:)` steps through it (`goBackOrForward`).
- **Finding and media.** `find(_:configuration:)` uses the page's `window.find`. `pauseAllMediaPlayback`,
  `setAllMediaPlaybackSuspended`, `requestMediaPlaybackState` and `closeAllMediaPresentations` act on the page's
  `audio` and `video` elements, full screen and picture in picture through scripts.
- **Snapshots and PDFs.** `takeSnapshot` draws the Android web view into a bitmap, cropped to the configuration's
  rect and scaled to its width; `createPDF` and `pdf(configuration:)` draw it into a one-page PDF (`PdfDocument`).
- **The app's own loads.** `loadSimulatedRequest` shows the data or HTML as the request URL's page;
  `loadFileRequest` loads a file. `overrideReferrer` is sent as the `Referer` of the app's loads.
- **URL scheme handlers.** `setURLSchemeHandler(_:forURLScheme:)`: the Android web view hands the requests for the
  scheme's URLs to the handler (`shouldInterceptRequest`) and waits for its answer, which becomes the page or
  resource.
- **Cookies and site data.** `WKHTTPCookieStore` reads, sets and deletes cookies in Android's `CookieManager`, and
  its cookie policy is `setAcceptCookie`. `fetchDataRecords` lists a record for each site with cookies;
  `removeData` deletes a site's cookies and storage (`WebStorage.deleteOrigin`) or all of a type's data, and a cache
  type empties the cache.
- **Downloads.** `startDownload(using:)`, `resumeDownload(fromResumeData:)` and a `.download` navigation policy
  (which calls `navigationAction:didBecome:`) fetch the file with `URLSession`; the delegate picks the destination
  and hears `downloadDidFinish` or `didFailWithError`. File URLs are copied.
- **Dialogs.** `alert`, `confirm` and `prompt` go to the UI delegate; without one, alerts are dismissed and confirms
  and prompts cancelled, as on iOS. `window.close()` calls `webViewDidClose(_:)`.
- **The renderer ending** calls `webViewWebContentProcessDidTerminate(_:)`. The dead Android web view is dropped, and
  `reload()` or the next load makes a new one.
- **Back.** The system's Back, pressed while the web view has the key focus, goes back in the app, as with UIWebView.
- **`WebPage`** is an `Observable` page over a `WKWebView` of its own: its `url`, `title`, `isLoading`,
  `estimatedProgress`, `backForwardList` and the other properties are observed, `load` returns the load's
  `NavigationEvent`s as an async sequence that throws its `NavigationError`, and `navigations` sees every load. The
  `NavigationDeciding` and `DialogPresenting` values answer the page's navigation decisions and dialogs (with no
  presenter, confirms are cancelled and prompts dismissed), `Configuration` makes the web view's configuration,
  with its URL scheme handlers answering from their async sequences. `callJavaScript` runs as `callAsyncJavaScript`,
  and `exported(as:)` gives a PDF or a PNG snapshot.
- **`WebView`** shows a `WebPage` (or a page it makes for a URL, loading it again when the URL changes) through
  `UIViewRepresentable`, filling the space it's offered. `webViewBackForwardNavigationGestures`,
  `webViewLinkPreviews`, `webViewElementFullscreenBehavior`, `webViewContentBackground` and
  `webViewTextSelection` reach the web view, which shows only text selection (by a style in the page).
- **Web extensions' content scripts.** `WKWebExtension(resourceBaseURL:)` reads an extension's folder: its
  manifest.json (manifest version 2 or 3, with `__MSG_...__` names from `_locales` in the user's language or the
  default locale), its requested and optional permissions and host patterns, its icons, and the problems in its
  entries (`errors`). `WKWebExtension.MatchPattern` parses and matches match patterns, URLs and other patterns as
  iOS does. A `WKWebExtensionContext` keeps what the app grants or denies (with expiry dates and the permission
  notifications), and a `WKWebExtensionController` loads contexts. Web views whose configuration (or `WebPage`'s)
  has the controller as `webExtensionController` run each loaded extension's `content_scripts` (and their style
  sheets) in the pages its patterns and globs match, where the context has been granted the host.
- **HTML into attributed strings.** `NSAttributedString.fromHTML` (data, string, file URL or request, `async`) and
  `loadFromHTML` (with a completion on the main queue) read HTML with UIKit's HTML reader (see
  [Text](#text)), and `readAccessURL` is accepted.

**Limits:**

- **The two delegates are strictly main-actor isolated.** `WKNavigationDelegate` and `WKUIDelegate` aren't
  `@preconcurrency` like the rest of WebKit and UIKit: in a Swift module that would erase the `@MainActor @Sendable`
  that tells their two shapes of each method apart. A class that isn't a UIKit subclass and conforms to one in its own
  declaration becomes strictly main-actor isolated, so Swift 5 code that uses it from nonisolated code gets an error
  where iOS gives none. (A view controller that conforms keeps its superclass's lenient isolation.)
- **Above UIKit's drawing.** As with UIWebView, the web view is always on top of UIKit's views: views and alerts over
  it are hidden behind it. `scrollView` is a stand-in that the page doesn't scroll, and `isOpaque`, the background
  colors, `pageZoom`, `allowsBackForwardNavigationGestures` and `allowsLinkPreview` have no effect.
- **Document-start scripts run late in pages from the network.** Android's framework `WebView` can't run a script
  before the page's own. In HTML the app loads itself (`loadHTMLString` and `load(_:mimeType:...)` with `text/html`),
  the `atDocumentStart` scripts and the `messageHandlers` object are written into the page as `<script>` elements
  ahead of its own (after any byte order mark, leading comments and doctype), so its inline scripts can post
  messages. XHTML (`application/xhtml+xml`) is loaded as it is, as XML allows nothing outside the root element. For
  other loads they're added when the load starts, again when the page's content is first committed and again when it
  finishes, once per document, so a page's early scripts may run before them. `atDocumentEnd` scripts run when the page has finished loading (`onPageFinished`, after its images
  and frames), not at `DOMContentLoaded`. Scripts are evaluated in the main frame only, whatever `forMainFrameOnly` says, and every content
  world is the page's own.
- **Message bodies go through JSON.** Dates arrive as strings, and values JSON can't hold (functions, DOM nodes)
  become `null` or are left out. `frameInfo` describes the main frame. The message object is visible to every frame
  and origin the web view loads; check `message.frameInfo` or the body before trusting a message, as on iOS.
- **Script results.** Android reports `null`, `undefined` and an exception alike, so all give a nil result with no
  error. The `async` form returns `Any?`.
- **Policy.** Android needs a page's navigation decision at once. When `decisionHandler` is called later, the
  navigation is cancelled and, if allowed, loaded again then, as a GET without the page's form data or headers
  (a redirect of the app's own load keeps the load's headers). `navigationType` is `.linkActivated` for a link the
  user clicked and `.formSubmitted` for a form the user submitted (AndroidKit's script in the page reports clicks
  and submissions); a navigation a script starts, even from a tap handler, and a redirect are `.other`. Until that
  script has reached the page (early in a load), and in a page where it can't run, every navigation from a user
  gesture is `.linkActivated`. A form submitted with a POST isn't asked about: Android doesn't report it. AndroidKit
  treats any page start while a load is still provisional (before its content is drawn, which a hidden web view
  may never report) as a redirect of that load. `targetFrame` is always the main frame. `.download` downloads the
  request instead (as a GET, with `URLSession`). `goBack()`, `goForward()`, `go(to:)` and `reload()` aren't asked about.
  `decidePolicyFor navigationResponse` and `createWebViewWith` are never called: Android doesn't report responses, and `target="_blank"` links and
  `window.open` load in the same web view.
- **Settings Android decides.** `WKPreferences.javaScriptEnabled` and `allowsContentJavaScript` (the
  configuration's default, or what the navigation delegate answers for a navigation) turn off all of the web view's
  JavaScript, as Android can't keep the app's own: user scripts, message handlers and `evaluateJavaScript` stop working
  too, and navigations the page starts are no longer told apart as link or form ones. `minimumFontSize` is in CSS
  pixels, and 0 keeps Android's minimum of 8; `isFraudulentWebsiteWarningEnabled` turns Safe Browsing on or off. The
  media playback settings except `mediaTypesRequiringUserActionForPlayback`, `applicationNameForUserAgent`, the
  content mode and the data store are kept but have no effect (use `customUserAgent`), as are `dataDetectorTypes`
  (Android detects no data in pages), the inline prediction, adaptive glyph and selection settings, the other newer
  `WKPreferences` and `WKWebpagePreferences` settings, `WKContentWorld.Configuration`, the viewport insets and
  `obscuredContentInsets`. The default data store is the app's one persistent store.
  `isInspectable` turns on remote debugging for all of the app's web views. `estimatedProgress` is 0.1 while loading
  and 1 after. `loadFileURL` lets the page read any file the app can, not just `readAccessURL`.
- **The configuration isn't copied.** `configuration` is the object the web view was made with (iOS keeps a copy),
  so changing it later can affect the web view.
- **Asked of no delegate.** Android's web view doesn't hand WebKit authentication challenges, form submissions,
  context menus, edit menus, file inputs or permission requests, so those delegate methods are never called. Pages
  get no camera, microphone or location (Android's web view denies them when not asked), so `cameraCaptureState`
  and `microphoneCaptureState` are always `.none` and `fullscreenState` `.notInFullscreen`.
- **Content worlds and frames.** Every script runs in the main frame's page world, whatever frame or world is given.
- **`callAsyncJavaScript` and replies** need AndroidKit's message object, so they work in pages loaded after the web
  view was made (every page but one already open in a reused Android web view). Arguments and results go through
  JSON; a result JSON can't hold fails with `WKError.javaScriptResultTypeIsUnsupported`.
- **`find`** selects the next match only; it doesn't count matches or show a find bar.
- **Snapshots and PDFs** show the visible part of the page, not the whole document; `afterScreenUpdates` and
  `allowTransparentBackground` are ignored. A web view that was never laid out has nothing to draw.
- **URL scheme handlers.** The answer is handed over whole at `didFinish()`, not streamed, and the page waits at most
  a minute. Status codes from 300 to 399 become 200 (Android takes no redirects there). Android doesn't say when the
  page stops waiting, so `webView(_:stop:)` is called only for the tasks still open when the renderer ends.
- **Cookies.** Android reports a URL's cookies as names and values: a cookie read back has the URL's host as its
  domain and "/" as its path, unless it was set through the store. `allCookies()` lists the cookies of the sites the
  app's web views loaded and those set through the store. Observers hear of the store's own changes only.
  `removeData(ofTypes:modifiedSince:)` removes everything of the types whatever the date, and site data records
  only list cookies.
- **Downloads** don't carry the web view's cookies, follow redirects and answer challenges as `URLSession` does
  (the delegate isn't asked), and have no placeholders.
- **Web extensions run only content scripts.** Android's web view has no WebExtension runtime, so the rest of an
  extension is unavailable on Android: background content (`loadBackgroundContent`), actions and popups, commands,
  message ports, extension storage (`DataRecord` and the controller's data calls), the controller's delegate, and
  tabs and windows (`WKWebExtensionTab`, `WKWebExtensionWindow` and the calls that take them), as is
  `init(appExtensionBundle:)`, as Android has no app extension bundles. Content scripts run in the page's own world
  (Android has no isolated worlds) and in the main frame only (`all_frames` is ignored), with no `browser.*` or
  `chrome.*` APIs. Each entry's files run together in one block that tests the page's URL and the grants, so their
  top-level `let`, `const` and `class` names don't reach other entries. `document_end` and `document_idle` run as
  user scripts at document end. Changes to grants apply to the pages loaded next, and a grant that expires stops
  applying when a page loads. Pages can't load the extension's own `webkit-extension://` URLs.
- **Unavailable on Android** (a compile error there): peek and pop previews, Writing Tools (`conversationContext`, `writingToolsBehavior`,
  `isWritingToolsActive`), Screen Time (`isBlockedByScreenTime`, `showsSystemScreenTimeBlockingView`), Lockdown Mode
  (`isLockdownModeEnabled`), separate data stores (`nonPersistent()` and `init(forIdentifier:)`), as `android.webkit`
  keeps one persistent store per process (`WebView.setDataDirectorySuffix` picks it once, before the first web view,
  and profiles need the AndroidX WebKit library), and `proxyConfigurations`, as `android.webkit` has no proxy setting
  (`ProxyController` is in the AndroidX WebKit library).
- **Stores by identifier.** As no store has an identifier, `identifier` is nil, `fetchAllDataStoreIdentifiers` and
  `allDataStoreIdentifiers` list none, and `remove(forIdentifier:)` has nothing to remove and succeeds.
- **`WebPage` and `WebView`.** `themeColor` is always nil and `modifierFlags` empty. `isLockdownModeEnabled` is
  unavailable, as on the web view. The back-forward, magnification, link preview and content background settings
  have no effect, as on the web view. The context menu, scroll position and geometry modifiers, `serverTrust` and
  `transferRepresentation` aren't provided yet.
- **Not provided yet:** content rule lists, `interactionState`,
  `createWebArchiveData`, `fetchData`/`restoreData`, `serverTrust`, find interactions, and JavaScript handles and
  buffers. HTML read into attributed strings has the styles UIKit's HTML reader knows, not a web view's layout.
  Without AndroidKit's `WebViewBridge` in the APK, every load
  fails with `NSURLErrorUnsupportedURL` and scripts with `WKError.webViewInvalidated`.

### SafariServices

`SFSafariViewController` with its `Configuration`, `DismissButtonStyle`, `preferredBarTintColor`,
`preferredControlTintColor`, `prewarmConnections(to:)` and `SFSafariViewControllerDelegate`, and the error values:
`SFError`, `SSReadingListError` and the deprecated `SFAuthenticationError` (an `NSError` in their domain casts to
them, and `catch SFError.loadingInterrupted` matches), `SFContentBlockerErrorCode` and the extension keys
`SFExtensionMessageKey` and `SFExtensionProfileKey`. `import SafariServices` brings in UIKit, as on iOS.

Presented, the controller opens its URL in the browser's in-app tab: an `ACTION_VIEW` intent with the
[Custom Tabs](https://developer.chrome.com/docs/android/custom-tabs) extras, which Chrome, Firefox, Edge and Samsung
Internet show over the app with the toolbar color `preferredBarTintColor` gives (no AndroidX library is needed; a
browser without Custom Tabs opens the page as usual). While the tab is open, the controller stays presented, see
through, over its presenter, so `presentedViewController` is the `SFSafariViewController`. When the user comes back
from the tab, it dismisses itself and the delegate gets `safariViewControllerDidFinish(_:)`.

When no browser takes the URL, or the platform can't start activities, the controller shows the page itself: a bar
with the dismiss button (`Done`, `Close` or `Cancel`, in `preferredControlTintColor`) and the page's host, over a
`WKWebView`. Back goes back in the page's history first; links with other schemes (`tel:`, `mailto:`, other apps')
go to the system. The delegate then also gets `didCompleteInitialLoad` and `initialLoadDidRedirectTo`.

**Limits:**

- **The browser's tab is another app's activity.** The app can't close it: dismissing the controller while the tab is
  open leaves the tab up. The delegate isn't told when the first load completes or redirects, and the toolbar's
  icons take the color Custom Tabs pick for the toolbar, not `preferredControlTintColor`. The close button is always
  ×, whatever `dismissButtonStyle` says.
- **Coming back is any return to the app.** The controller closes the next time the app becomes active after leaving
  it, whether the user closed the tab or switched back to the app another way.
- **Presentation.** Where a browser service exists, the controller is made with `.overFullScreen` and a cross
  dissolve, otherwise `.fullScreen`. An app that sets `modalPresentationStyle` keeps its own.
- **Back.** Dismissing the in-app page with the system's Back (once its history is used up) doesn't call
  `safariViewControllerDidFinish(_:)`; only its dismiss button does.
- **Never asked:** `activityItemsFor`, `excludedActivityTypesFor` and `safariViewControllerWillOpenInBrowser`
  (Custom Tabs have the browser's own share menu). `entersReaderIfAvailable` has no effect. URLs that aren't http
  or https stop the app, as on iOS.
- **Prewarming looks up addresses only.** `prewarmConnections(to:)` resolves each URL's host on a background queue
  (`getaddrinfo`), which fills the system's DNS cache that the browser and the in-app page use. The browser's own
  connections aren't opened early: that takes a Custom Tabs service connection. `invalidate()` stops lookups that
  haven't started.
- **Unavailable on Android** (a use doesn't compile): `SFContentBlockerManager` and `SFContentBlockerState`,
  `SFSafariExtensionManager` and `SFSafariExtensionState`, `SFSafariSettings` (Android has no Safari, its
  extensions or its settings), `SSReadingList` (no Reading List), `SFSafariViewController.ActivityButton` and
  `Configuration.activityButton` (Custom Tabs can't run Safari extensions), `Configuration.eventAttribution` (no
  Private Click Measurement) and `SFSafariViewController.DataStore` (the browser keeps the Custom Tab's website data,
  which apps can't clear).
- **Not provided yet:** `SFAuthenticationSession` and the Add to Home Screen activity item
  (`SFAddToHomeScreenActivityItem`, `SFAddToHomeScreenInfo`). `ASWebAuthenticationSession` (AuthenticationServices)
  isn't here.

### System apps' frameworks

PassKit, MessageUI, StoreKit, Contacts, ContactsUI, EventKit and EventKitUI hand off to Android's other apps and
providers: the mail and SMS apps, the contacts app's picker, the calendar app's editor and the calendar provider. They
reach them through UIKitPlatform's `SystemAppServices` ([SystemApps.swift](Sources/UIKitPlatform/SystemApps.swift)),
which NDKPlatform provides through AndroidJNIServices' [SystemApps.swift](Sources/AndroidJNIServices/SystemApps.swift)
and [SystemAppsBridge.java](Android/java/com/soumyamahunt/androidkit/SystemAppsBridge.java). The bridge starts other
apps' activities for their result from a headless fragment of its own, so the activity needs no changes, and reports
back through `DocumentsBridge`'s native callback, so it needs the document helpers too. Without the Java classes
(`hasCode="false"`) or without the services, the frameworks act as on an iOS device without the feature: nothing can
send mail or texts, and the stores aren't authorized. Tests set `SystemAppServicesOverride.services` to a fake.

Payments, in-app purchases and in-app reviews on Android come from Google libraries (Google Pay, Play Billing, Play
In-App Review) that AndroidKit doesn't depend on, so PassKit and StoreKit go through providers the app sets instead:
`PaymentProviders.current`, `StoreProviders.current` and `ReviewProviders.current`. An app that wants one adds the
library to its `DEPENDENCIES` file, packages with `make apk PACKAGING=gradle DEPENDENCIES=...` (see [Packaging with Gradle](#packaging-with-gradle)), and writes a provider
that calls it through JNI or [swift-java](#swift-java).

The controllers (`MFMailComposeViewController`, `MFMessageComposeViewController`, `CNContactPickerViewController`,
`EKEventEditViewController`, `PKPaymentAuthorizationViewController`) are presented as on iOS. While the other app is up,
each stands over the presenter, transparent with a light dim, and starts the other app as it appears. When the user comes back it
tells its delegate. As on iOS, the composers', the event editor's and the payment controller's delegates dismiss them, and the
contact picker dismisses itself. A controller whose delegate is missing, or lacks the optional method, dismisses itself.

The controllers are `@MainActor`, as on iOS. Their delegate protocols (`MFMailComposeViewControllerDelegate`,
`MFMessageComposeViewControllerDelegate`, `CNContactPickerDelegate`, `EKEventEditViewDelegate`,
`PKPaymentAuthorizationViewControllerDelegate`) aren't isolated, also as on iOS, so a class that conforms to one isn't
made `@MainActor` by that and can be created off the main actor. The controllers call their delegates only on the main
thread; a `@MainActor` delegate conforms with `@preconcurrency`, as it would on iOS.

The app's manifest needs what it uses:

- `<queries>` for `canSendMail()` and `canSendText()`: an `<intent>` with the action `android.intent.action.SENDTO` and
  `<data android:scheme="mailto" />`, and another with `smsto`.
- `READ_CONTACTS` for a picked contact's details, and `READ_CALENDAR` and `WRITE_CALENDAR` for `EKEventStore`.
- The `UIKitFileProvider` provider (see [Documents, printing and notifications](#documents-printing-and-notifications))
  for mail attachments.

### PassKit

Payments: `PKPaymentRequest` (merchant, country, currency, networks, capabilities, merchant category code, summary
items, shipping methods and contacts, coupon codes, deferred, recurring and automatic reload payments, multi-merchant
token contexts), the summary item kinds (`PKShippingMethod` with its `PKDateComponentsRange`,
`PKDeferredPaymentSummaryItem`, `PKRecurringPaymentSummaryItem`, `PKAutomaticReloadPaymentSummaryItem`, the
disbursement items), `PKContact`, `PKDisbursementRequest`, `PKPaymentNetwork`, `PKMerchantCapability`, `PKPayment` with
its `PKPaymentToken`, `PKPaymentMethod` and contacts, `PKPaymentAuthorizationResult` with `PKPaymentOrderDetails`, the
update classes the delegates answer with (`PKPaymentRequestShippingMethodUpdate`, `...ShippingContactUpdate`,
`...PaymentMethodUpdate`, `...CouponCodeUpdate`, `...MerchantSessionUpdate`), the error types (`PKPaymentError`,
`PKPassKitError`, `PKDisbursementError`, their domains and keys, and `PKPaymentRequest`'s and `PKDisbursementRequest`'s
error factories; an `NSError` in their domain casts back with `as?` and matches `catch PKPaymentError.X`), both payment
sheets (`PKPaymentAuthorizationViewController` and the view-less `PKPaymentAuthorizationController`) with their delegates,
and `PKPaymentButton`.

Payments go through `PaymentProviders.current`, a `PaymentProvider`
([PaymentProvider.swift](Sources/PassKit/PaymentProvider.swift)). It answers `canMakePayments` and
`supportsDisbursements`, shows its own payment sheet for a request, and tells the `PaymentSession` it's given what the
user does there: `authorize`, `selectShippingMethod`, `selectShippingContact`, `selectPaymentMethod`, `changeCouponCode`
and, once the sheet has closed, `finish`. The session passes each event to the controller's delegate and the answer
back; the controller first takes the answer's summary items and shipping methods into the request, so the provider can
read the sheet's state from `session.request`. A delegate implements each event in any of its forms: the handler form,
the async form or the older completion form. The controller calls the handler form; its default calls the older form,
whose default has the async form answer, so whichever one the delegate has answers. With none, a payment fails and a
change keeps the request as it is. `PKPaymentAuthorizationController.present` reports false when the provider can't
pay; `dismiss` asks the provider to close its sheet (`dismissPaymentSheet(for:)`), and the controller stays alive while
its sheet is up, as on iOS. A disbursement goes to the provider as the same details in a `PKPaymentRequest`, with
`session.disbursementRequest` set. A Google Pay provider would build a `PaymentDataRequest` from the request and put
the token it gets back in `PKPaymentToken.paymentData`. The default, `UnavailablePaymentProvider`, can't pay:
`canMakePayments()` is false and `PKPaymentAuthorizationViewController(paymentRequest:)` returns nil, as on an iPhone
without Apple Pay.

Wallet passes: `PKPass(data:)` reads a `.pkpass` file itself, in Swift: the zip archive (stored or deflated, through
zlib), the pass JSON, the `.lproj` strings for the user's languages, the icon, and the manifest, whose SHA-1 hashes it
checks against every file. Its properties (`passTypeIdentifier`, `serialNumber`, `organizationName`,
`localizedDescription`, `localizedName`, `relevantDates`, `webServiceURL`, `authenticationToken`, `userInfo`, `icon`)
and `localizedValue(forFieldKey:)` come from them. `PKPassLibrary.addPasses` (with passes, their data or a `.pkpasses`
archive) and `PKAddPassesViewController` hand the files to the wallet app, the one that opens
`application/vnd.apple.pkpass` (Google Wallet does), through `ACTION_VIEW` and `UIKitFileProvider`. The controller
stands over the presenter like the other controllers that open another app, and tells its delegate
`addPassesViewControllerDidFinish` when the user is back. `PKAddPassButton` is the button to start that.

**Limits:**

- **No wallet in the box.** There's no built-in Google Pay or payment processor backend. The app adds the SDK it wants (Google
  Pay is `com.google.android.gms:play-services-wallet:<version>`) to `DEPENDENCIES` with `PACKAGING=gradle` (see
  [Packaging with Gradle](#packaging-with-gradle)) and sets a `PaymentProvider` that calls it. Until a provider is
  set, no payment can be made, and `supportsDisbursements` is false until a provider says otherwise.
- **Android additions.** `PKPayment(token:)`, `PKPayment(token:billingContact:shippingContact:shippingMethod:)`,
  `PKPaymentToken(paymentData:transactionIdentifier:paymentMethod:)` and `PKPaymentMethod(displayName:network:type:)`
  exist so providers can hand payments back. `PKPaymentMethod.secureElementPass` is always nil.
- **The buttons have no artwork.** `PKPaymentButton` is a rounded button with the provider's
  `paymentButtonTitle(for:)` (by default "Pay", "Book", "Buy" and so on for its type), in black, white or outlined white;
  `.automatic` is black in light mode and white in dark mode. `disableCardArt` changes nothing. `PKAddPassButton` says
  "Add to Wallet" in black, outlined or not. A provider that needs its brand's button should put its own view in its
  place.
- **The initializer checks less.** It returns nil when the provider can't pay or the request has no summary items,
  currency or country. iOS also rejects some malformed requests that this doesn't.
- **Network names.** The newer `PKPaymentNetwork` constants' raw values are this module's own; providers map them by
  constant, not by string.
- **Passes aren't verified against Apple.** `PKPass(data:)` needs a `signature` file and a manifest that matches, but can't
  check the PKCS #7 signature against Apple's certificates. `passURL` is nil, `isRemotePass` false, `passType`
  `.barcode`, and `deviceName` the device's name.
- **Adding is handing over.** The wallet app shows each pass for the user to add; `addPasses` answers `.shouldReviewPasses`
  when an app opened them and `.didCancelAddPasses` when none could, as it can't know what the user did there.
  `isPassLibraryAvailable()` and `canAddPasses()` are true wherever the platform can open files in other apps. Several
  passes open one after the other, the first on top. Background adding is always `.restricted`, and automatic pass
  presentation suppression answers `.notSupported`.
- **The merchant session.** Android's providers never ask for one, so the merchant session delegate methods are never
  called.
- **Payment setup is the system's page.** `PKPassLibrary.openPaymentSetup()` opens Android's contactless payment
  settings (`android.settings.NFC_PAYMENT_SETTINGS`), where the user picks the wallet app, and does nothing on a
  device without that page; `openPaymentSetup(merchantIdentifier:)` opens the same page.
- **Verify with Wallet needs a provider.** `PKIdentityAuthorizationController`, `PKIdentityRequest`, the
  descriptors (`PKIdentityDriversLicenseDescriptor`, `PKIdentityPhotoIDDescriptor`, `PKIdentityNationalIDCardDescriptor`,
  `PKIdentityAnyOfDescriptor`), the elements (ISO 18013-5 names), intents to store, `PKIdentityDocument`,
  `PKIdentityError` and `PKIdentityButton` are all there; the documents come from `IdentityDocumentProviders.current`,
  AndroidKit's own `IdentityDocumentProvider` protocol, which an app backs with, for example, Android's Credential
  Manager digital credentials. By default (`UnavailableIdentityDocumentProvider`) no document can be requested and
  `requestDocument` throws `PKIdentityError.notSupported`. A request with no elements throws `noElementsRequested`,
  and a second one while the first runs `requestAlreadyInProgress`. `PKIdentityButton` draws its label as text, not
  Apple's artwork.
- **Unavailable on Android** (a use is a compile error saying why): reading, replacing and removing the wallet's passes
  (`PKPassLibrary.passes()`, `passes(of:)`, `containsPass`, `pass(withPassTypeIdentifier:serialNumber:)`, `replacePass`,
  `removePass`), as Android's wallets don't let other apps at them; the secure element's cards (`passes(withReaderIdentifier:)`,
  `remoteSecureElementPasses`, `present`, `activate`, `serviceProviderData`, `encryptedServiceProviderData`, `sign`,
  `canAddSecureElementPass`, `isSecureElementPassActivationAvailable` and their older forms, and the transit and
  stored-value pass properties); in-app provisioning into Apple Wallet (`PKAddPaymentPassViewController`,
  `PKAddSecureElementPassViewController`, the shareable pass and identity document configurations, and
  `PKAddPassesViewController(issuerData:signature:)`), as Android issuers use their wallet's own push provisioning SDK;
  car keys (`PKVehicleConnectionSession`, `PKAddCarKeyPassConfiguration`), the Japanese Individual Number Card
  (`JPKIPassContents`), the issuer provisioning and barcode payment extension points, Apple Pay Later's view and
  checks (`PKPayLaterView`, `PKPayLater`), and the `ABRecord` addresses of the AddressBook era.

### MessageUI

`MFMailComposeViewController` (`canSendMail()`, recipients, subject, plain or HTML body, attachments) and
`MFMessageComposeViewController` (`canSendText()`, recipients, body), with their delegates and results. `MFMailDraft`
and `MFMailComposeControllerDeferredAction` are there as values, and the text availability notification
(`MFMessageComposeViewControllerTextMessageAvailabilityDidChange`, with
`MFMessageComposeViewControllerTextMessageAvailabilityKey`) and its typed form
(`MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage`, `.textMessageAvailabilityDidChange`)
convert both ways. The mail
composer opens the mail app's compose screen with `ACTION_SENDTO` on `mailto:`. With attachments it uses `ACTION_SEND`
(`ACTION_SEND_MULTIPLE` for several), sent only to the mail apps (those that handle `mailto:`), each by package, with a
chooser when there are several. A `mailto:` selector can't do that: since Android 14 the activity it finds must also
take the `ACTION_SEND` intent, and a mail app's often doesn't. The attachments are written to the
temporary directory and handed out through `UIKitFileProvider`. The message composer uses `ACTION_SENDTO` on
`smsto:` with the numbers separated by `;` and the body as `sms_body`.

**Limits:**

- **The result is always `.sent`.** Mail and SMS apps don't tell the app what the user did, so when the user comes back
  the delegate hears `.sent`, even after a cancel or a saved draft. It hears `.failed` (with
  `MFMailComposeError.Code.sendFailed` for mail) when no app could open the compose screen.
- **Unavailable on Android** (a compile error there): `setPreferredSendingEmailAddress(_:)` (mail intents can't name
  the account; the mail app chooses it), `disableUserAttachments()` (SMS apps don't hide their attachment button),
  `insertCollaborationItemProvider` on both composers (there are no shared collaborations), the message composer's
  `message` (there are no iMessage apps), and the compose assistant (`MFComposeAssistantViewController`, its
  delegate, and `WritingAssistant`: there's no system writing assistant).
- **Text availability never changes.** Nothing posts `MFMessageComposeViewControllerTextMessageAvailabilityDidChange`;
  ask `canSendText()` again when the app comes back to the front.
- **HTML bodies** go as `EXTRA_HTML_TEXT` and as text. Most mail apps show the markup as plain text.
- **Attachment files stay in the cache folder,** as the mail app may read them after the user is back; Android clears
  it when it needs the space.
- **No subjects or attachments in texts.** `canSendSubject()` and `canSendAttachments()` are false, the
  `addAttachment` methods return false, `attachments` is nil, and `subject` is kept and not sent, as on an iPhone
  that can't send them.

### StoreKit

StoreKit 2's products, purchases, transactions and subscriptions, StoreKit 1's products request and payment queue, and
review requests. Google Play Billing is a Maven library that AndroidKit doesn't depend on, so the store behind the API
is a `StoreProvider` the app sets ([StoreProvider.swift](Sources/StoreKit/StoreProvider.swift)), as PassKit's payments
are:

- **`StoreProviders.current`** answers `Product.products(for:)`, `purchase(options:)` (and `purchase(confirmIn:)`),
  `Transaction.all`, `unfinished`, `latest(for:)`, `finish()`, `AppStore.sync()`, `canMakePayments`,
  `Storefront.current`, `AppTransaction.shared` and the subscription statuses. A provider writes four requirements
  (whether payments can be made, the products, a purchase, the transaction history); the rest default to what can be
  worked out from the history. StoreKit itself works out `Transaction.currentEntitlements` (the latest unexpired,
  unrevoked, not upgraded transaction of each non-consumable and subscription), `Product.SubscriptionInfo.status(for:)`
  and `isEligibleForIntroOffer(for:)`. A provider reports renewals, refunds and approved purchases with
  `StoreProviders.post(_:)` to `Transaction.updates`, and changes to `Product.SubscriptionInfo.Status.updates`,
  `Storefront.updates` and `Message.messages`.
- **`UnavailableStoreProvider`**, the default, has no products and can't take payments: `canMakePayments` is false,
  `products(for:)` returns none, and `purchase` and `AppStore.sync()` throw `StoreKitError.unsupported`.
- **`LocalStoreProvider`** ([LocalStoreProvider.swift](Sources/StoreKit/LocalStoreProvider.swift)) is a store in the
  app, as Xcode's StoreKit testing is: it sells products made in code or read from a StoreKit configuration file (the
  `.storekit` JSON, with its consumables, non-consumables, non-renewing subscriptions and subscription groups with their
  introductory, promotional and win-back offers), asks the user to confirm in an alert, charges nothing, and signs its
  transactions, renewal info and app transaction with a P-256 key of its own (`verificationKey`). It can keep its
  transactions in a file, and has controls for what a store does by itself: `asksToBuy` with
  `approvePendingPurchases()`, `refund(transactionID:)`, `renewSubscriptions(asOf:)`, `expireSubscription(productID:)`,
  `setAutoRenew(_:productID:)`, `nextPurchaseError`. It's for tests, demos and development, never a release build.

Values are as on iOS: `Product`, `Transaction`, `Product.SubscriptionInfo` with its offers, pricing terms and renewal
info, `Product.SubscriptionPeriod` (`dateRange(referenceDate:)`, the presets, ISO 8601 periods), `Storefront` (ISO
3166-1 alpha-3 country codes, the country's currency), `AppStore.Environment`, the errors. `VerificationResult` carries
the signature as a JSON Web Signature (`JSONWebSignature`, ES256): `jwsRepresentation`, `headerData`, `payloadData`,
`signature` and `signedData` read it, and the payload is the value's `jsonRepresentation`, with the App Store Server
API's field names. Store providers make the values with initializers iOS doesn't have and attach a signature with
`signed(_:)`. StoreKit 1's `SKProductsRequest`, `SKProduct` (with its discounts and periods), `SKPayment` and
`SKMutablePayment`, `SKPaymentQueue` (adding payments, finishing, restoring, observers, the storefront) and `SKError` go
through the same provider: a payment is a `purchase` call, a restore is `AppStore.sync()` and the provider's
transactions, and the observers hear `Transaction.updates` while there are any.

`AppStore.showManageSubscriptions(in:)` opens Google Play's subscriptions page for the app, and the deprecated
`presentOfferCodeRedeemSheet(in:)` and `SKPaymentQueue.presentCodeRedemptionSheet()` its redeem page, unless the
provider has its own. `AppStore.deviceVerificationID` is a UUID kept in `UserDefaults`.

Reviews: `AppStore.requestReview(in:)` and `SKStoreReviewController.requestReview(in:)` (and the deprecated
`requestReview()`) go through `ReviewProviders.current`, a `ReviewProvider`
([Review.swift](Sources/StoreKit/Review.swift)). iOS decides whether to show its prompt; on Android the Play In-App
Review API decides, and a provider that calls it can be set. Two come with StoreKit:

- `NoReviewProvider`, the default, shows nothing and logs the request, as iOS does when it decides not to prompt.
- `StoreListingReviewProvider(packageName:)` opens the app's Play Store page (`market://details?id=`, or the web page
  without a store app), at most once every 120 days by default. It remembers when in `UserDefaults`.

**Limits:**

- **No Google Play Billing backend.** Selling on Android needs the app to add
  `com.android.billingclient:billing:<version>` to `DEPENDENCIES` with `PACKAGING=gradle` (see
  [Packaging with Gradle](#packaging-with-gradle)) and write a `StoreProvider` that calls it: Play's products for
  `products(for:)`, its billing flow for `purchase`, its purchases for the history, acknowledging or consuming in
  `finish(_:)`. Play signs purchases with RSA, not the App Store's ES256 chain; a provider checks Play's signature
  (or its server does) and hands back `.verified` or `.unverified`.
- **No in-app review prompt by default.** The app adds `com.google.android.play:review:<version>` and sets a
  `ReviewProvider` that calls it.
- **Signatures aren't Apple's.** `LocalStoreProvider` signs with its own key, which `verificationKey` checks; servers
  that check App Store signatures reject them. Without a provider that signs, the default subscription statuses carry
  renewal info as verified as its transaction, with an empty signature, and `AppTransaction.shared` is made from the
  bundle (the first time StoreKit was asked stands for the purchase date) and is `.unverified`.
- **Refunds.** Google Play takes refund requests on its website: `Transaction.beginRefundRequest` throws
  `RefundRequestError.failed` unless the provider does better (`LocalStoreProvider` refunds at once).
  `presentOfferCodeRedeemSheet(from:options:)` throws `StoreKitError.unsupported` unless the provider has a sheet.
- **Storefront IDs.** `Storefront.id` is the alpha-3 country code unless the provider gives the store's own.
- **Names in English.** The `localizedDescription` of the kinds, states and reasons, and
  `Product.SubscriptionPeriod.Unit.FormatStyle`, are English. `Product.subscriptionPeriodFormatStyle` isn't here:
  Android's Foundation has no working `Date.ComponentsFormatStyle`.
- **StoreKit 1's delegates.** `SKProductsRequest.delegate` is typed `SKRequestDelegate`, as Swift can't narrow an
  inherited property; it's called as an `SKProductsRequestDelegate` when it is one. `SKPaymentTransactionObserver`'s
  `paymentQueue(_:shouldAddStorePayment:for:)` and `SKPaymentQueueDelegate`'s methods are never called.
- **Isolation.** `AppStore.requestReview(in:)` is strictly `@MainActor`, as on iOS; `SKStoreReviewController` and
  the `ReviewProvider` types are `@preconcurrency @MainActor`. `StoreProvider` is `Sendable`, with its UI methods on
  the main actor.

**Unavailable on Android** (a compile error naming the reason): what only the App Store has. Advanced Commerce
(`AdvancedCommerceProduct`, the `advancedCommerceInfo` of transactions and renewal info), merchandising sheets
(`AppStore.presentMerchandising`), Apple-managed multi-seat consent and invitations, external purchase entitlements
(`ExternalPurchase`, `ExternalPurchaseLink`, `ExternalPurchaseCustomLink`, `ExternalLinkAccount`),
`PaymentMethodBinding`, promoted purchases (`PurchaseIntent`, `Product.PromotionInfo`,
`SKProductStorePromotionController`), hosted content (`SKDownload` and the queue's download methods,
`StoreDownloaderExtension`), ad attribution (`SKAdNetwork`, `SKAdImpression`, `SKANError`), Apple Arcade
(`SKArcadeService`), Apple Music (`SKCloudServiceController`, `SKCloudServiceSetupViewController` and their keys),
`SKOverlay`, `SKStoreProductViewController` and its `SKStoreProductParameter` keys (they take App Store IDs), receipts
(`SKReceiptRefreshRequest`, the `SKReceiptProperty` keys, `SKTerminateForInvalidReceipt()`), and
`SKPaymentQueue.showPriceConsentIfNeeded()`, as Google Play asks for price increase consent in its own screens. The
generated ones are listed in [StoreKit.tsv](Tools/UIKitStubGen/Unavailable/StoreKit.tsv).

### Contacts and ContactsUI

Contacts reads and writes the device's contacts through `ContactsContract`. `CNContactStore` has
`unifiedContacts(matching:keysToFetch:)`, `unifiedContact(withIdentifier:keysToFetch:)`, `enumerateContacts(with:)`
with sorting and `mutableObjects`, `groups(matching:)`, `containers(matching:)`, `defaultContainerIdentifier()` and
`execute(_:)` with a `CNSaveRequest`. A save request adds, updates and deletes contacts and groups and adds and removes
group members, all in one `ContentProviderOperation` batch. The predicates (`predicateForContacts(matchingName:)`,
`withIdentifiers:`, `matching:` for a phone number, `matchingEmailAddress:`, `inGroupWithIdentifier:` and
`inContainerWithIdentifier:`) are answered by the provider.
- **Contacts:** `CNContact` and `CNMutableContact` have every property iOS has: names and phonetic names, organization,
  job and department, birthday and dates, image data and thumbnails, phone numbers, email, postal and web addresses,
  relations, instant messaging and social profiles, the note and `contactType`. A property that wasn't fetched reads as
  empty where iOS raises; `isKeyAvailable(_:)` tells which were fetched. The standard labels are there too, all 216 relation labels included.
- **Formatting:** `CNContactFormatter` writes full and phonetic names, putting the family name first, with no space,
  for Chinese, Japanese and Korean names. It also writes attributed strings. `CNPostalAddressFormatter` writes
  attributed strings as well.
- **vCards:** `CNContactVCardSerialization` writes vCard 3.0 and reads 2.1, 3.0 and 4.0.
- **Errors and access:** `CNError` has all its codes and user-info keys. `CNContactsUserDefaults` gives the sort
  order and country code. `CNContactStore.requestAccess(for:)` asks for `READ_CONTACTS` and `WRITE_CONTACTS`, and
  access is granted with `READ_CONTACTS`.
- **The account:** `CNContainer` is an account. The default container is the device's local one unless a CardDAV
  account exists. `CNGroup` is a contact group.

ContactsUI's `CNContactPickerViewController` opens the contacts app's picker (`ACTION_PICK` on
`ContactsContract.Contacts`) and hands the delegate a `CNContact`. Its identifier is the provider's lookup key. Its
labels are mapped to Contacts' (`mobile` to `CNLabelPhoneNumberMobile`, and so on).

`CNContactViewController` draws a contact's card in the app: the name (or `alternateName`), `message`, nickname and
organization, then the phone numbers, email, web and postal addresses (`displayedPropertyKeys` picks which). With
`allowsActions` a tap calls (`tel:`), mails (`mailto:`), opens the web address or shows the postal address in a maps
app (`geo:`); `highlightProperty(withKey:identifier:)` selects a value. Saving goes through the contacts app's
editor, filled in with the contact's fields: `init(forNewContact:)` opens it (`ACTION_INSERT`) as the card appears,
an `init(forUnknownContact:)` card has Create New Contact and Add to Existing Contact (`ACTION_INSERT_OR_EDIT`), and
with `allowsEditing` a contact from the provider (one the picker or the editor gave) has an Edit button
(`ACTION_EDIT` on its lookup key). The delegate's `contactViewController(_:didCompleteWith:)` gets the saved contact,
or nil when a new contact was cancelled. `descriptorForRequiredKeys()` lists the keys the card reads, and
`UIApplicationShortcutIcon(contact:)` is the contact icon.

**Limits:**

- **The card's editor reports what it can.** With `READ_CONTACTS` the saved contact is read back with all its fields;
  without it the delegate gets the contact as it was given. Contacts apps that end without reporting a save, or a
  contact app that ignores `finishActivityOnSaveCompleted` and is left with Back, report a cancel. A contact the app
  made (its identifier is a UUID) has no Edit button, as it isn't in the provider. `contactStore`,
  `shouldShowLinkedContacts` and pictures aren't used. `parentGroup`, `parentContainer` and
  `contactViewController(_:shouldPerformDefaultActionFor:)` aren't written yet.
- **Saving needs `WRITE_CONTACTS`.** Without the permission, or without the platform's services, a fetch or save
  throws `CNError.authorizationDenied` (`.communicationError` without services). An identifier the provider doesn't
  know throws `.recordDoesNotExist`, and another provider failure throws `.dataAccessError`.
- **Fields Android doesn't keep.** Social profiles, a non-Gregorian birthday and `contactType` aren't stored. A
  relation, IM service or date label without an Android type is saved as a custom label.
- **Change history.** `CNChangeHistoryFetchRequest` and its events are there, but the store reports no history.
  `currentHistoryToken` only changes when the contacts do. `CNContactStoreDidChange` is posted after the app's own
  saves, not when another app edits a contact.
- **Key descriptors.** `CNKeyDescriptor` is a plain protocol that `String` and `NSString` conform to, so the key
  constants work without `as CNKeyDescriptor`.
- **One contact at a time.** A delegate with only `contactPicker(_:didSelect:)` for several contacts gets the one picked.
  Without `READ_CONTACTS` the picked contact has only its display name, split at its last space into the given and
  family names.
- **Properties come from the picked contact.** Android's picker picks a contact, not one of its values. A delegate
  with only `contactPicker(_:didSelect:)` for a `CNContactProperty` (or for several) gets the first value of the
  first key in `displayedPropertyKeys` (phone numbers, email, postal and web addresses when it's nil) that
  `predicateForSelectionOfProperty` accepts; a contact with no such value cancels the picker.
  `predicateForEnablingContact` and `predicateForSelectionOfContact` are kept and not used.
- **Authorization.** Without the platform's services it's `.restricted`. Android doesn't say whether a permission it
  no longer asks for was denied for good. That reads as `.notDetermined`, and asking again is denied at once.
  Completions run on the main thread.
- **Web address labels.** Android's homepage type becomes `CNLabelURLAddressHomePage` and home and work become
  `CNLabelHome` and `CNLabelWork`. A custom label is kept. Blog, profile, FTP and other become `CNLabelOther`.
- **One address layout.** `CNPostalAddressFormatter` puts the street first, then the city, state and postal code
  on one line, then the country, whatever the country.
- **Unavailable on Android:** `ContactAccessButton`, and the `contactAccessButtonCaption(_:)`,
  `contactAccessButtonStyle(_:)` and `contactAccessPicker(isPresented:completionHandler:)` view modifiers. They add
  contacts to iOS's limited contacts access, and Android grants `READ_CONTACTS` for all contacts or none.
- **Delegates are `NSObjectProtocol`s,** as on iOS: conform with an `NSObject` subclass, such as a view controller.

### EventKit and EventKitUI

EventKit has `EKEventStore` with its authorization (`requestFullAccessToEvents`, `requestWriteOnlyAccessToEvents`, both
with completions and `async`), its sources and calendars, queries, and `save` and `remove` for events and calendars;
`EKEvent` (title, start and end, all day, time zone, location and `structuredLocation`, notes, URL, availability,
status, organizer, attendees, alarms, a recurrence rule, occurrences); `EKCalendar` and `EKSource`; `EKAlarm`,
`EKRecurrenceRule` with its days, end and positions, `EKParticipant`; the virtual conference value classes; and
`EKError` with every code. Saving an event adds it to the calendar provider (`CalendarContract.Events`) in its
calendar, or in the first writable primary calendar, and gives it the provider's ID as `eventIdentifier`. Saving it
again updates it. EventKitUI's `EKEventEditViewController` opens the calendar app's editor for a new event
(`ACTION_INSERT` with the event's title, times, time zone, location, and notes and URL as the description). A new
event without a calendar gets the delegate's `eventEditViewControllerDefaultCalendar(forNewEvents:)`, passed to the
editor as `CALENDAR_ID`.

`EKCalendarChooser` lists the store's calendars in the app (all, or `writableCalendarsOnly`), with each one's color and
a check on those picked, one at a time (`.single`) or several (`.multiple`). Push it or present it in a navigation
controller: `showsDoneButton` and `showsCancelButton` put Done and Cancel in its navigation item, and its delegate hears
those and each change of `selectedCalendars`. `EKEventViewController` shows an event's title, location, dates (in the
event's time zone), calendar, URL and notes; as a navigation controller's first screen it has Done, and with
`allowsEditing` a saved event has Delete Event, which asks, removes it from the calendar provider and reports
`.deleted`. `EKUI_IS_IOS` is 1, `EKUI_IS_SIMULATOR` is 0, and `EventKitUIBundle()` is the app's bundle.

Reading and the extra fields go through UIKitPlatform's `CalendarEventQuerying`
([CalendarEvents.swift](Sources/UIKitPlatform/CalendarEvents.swift)), which NDKPlatform's system-apps service provides
with [CalendarEventsBridge.java](Android/java/com/soumyamahunt/androidkit/CalendarEventsBridge.java):

- **Queries.** `predicateForEvents(withStart:end:calendars:)` reads `CalendarContract.Instances`, so a repeating
  event gives one `EKEvent` per occurrence in the range, each with its `occurrenceDate`. `events(matching:)` sorts
  them by start; `enumerateEvents` stops when the block sets its flag. The predicate also works with
  `NSPredicate.evaluate(with:)` on an event. `event(withIdentifier:)`, `calendarItem(withIdentifier:)` and
  `calendarItems(withExternalIdentifier:)` (the provider's `UID_2445`, else the event's ID) look events up.
- **Recurrence** is the event's `RRULE`: frequency, interval, days of the week (with their week numbers), days of the
  month and year, weeks, months, set positions, and an end date or count, written and read back. Saving a repeating
  event stores a `DURATION` in place of its end, as the provider wants.
- **Alarms** are the event's `CalendarContract.Reminders` (alert method), in whole minutes before the start; an
  absolute date becomes the minutes before the start it gives.
- **Occurrences.** Saving one occurrence with `.thisEvent` adds an exception (`CONTENT_EXCEPTION_URI`), which reads
  back with `isDetached`; removing one leaves it out of the series. Either way the occurrence's original date goes
  into the series' `EXDATE`, as the provider links exceptions to their series only through sync IDs, which local
  events lack. `.futureEvents` on an occurrence changes or removes the series.
- **Availability and status** map to `AVAILABILITY` (busy, free, tentative) and `STATUS`; attendees, the organizer and
  their roles, types and statuses come from `CalendarContract.Attendees`.
- **Calendars.** `EKSource`s are the provider's accounts, plus a local one. `saveCalendar` and `removeCalendar` work
  on calendars in the local source, which are the app's own: they're added as a sync adapter under the local account
  type with the app's package name as the account name. Other accounts' calendars are `isImmutable`, and changing
  them throws `EKError.Code.calendarIsImmutable`. A calendar's type is `.local`, `.calDAV`, `.exchange`,
  `.subscription` or `.birthday`, guessed from its account type.
- **Changes.** The store posts `EKEventStoreChanged` (and the `EKEventStore.EventStoreChanged` main-actor message)
  after its own saves and removes.

**Limits:**

- **The editor's result is a guess.** Calendar apps don't report whether they saved. With `READ_CALENDAR`, the
  controller looks for an event added while the editor was up, with the same title and start, or the newest one if the
  user changed them. It reports `.saved` if there is one and the event gets its identifier, otherwise `.canceled`.
  Without the permission it reports `.saved`. An event the editor saved is already in the calendar, so
  `EKEventStore.save` does nothing for it. The editor only adds events: it can't edit or delete one. Calendar apps
  that don't read `CALENDAR_ID` start in their own default calendar.
- **The chooser and the viewer are drawn by AndroidKit,** not the calendar app. The chooser reads the calendars when
  its view loads, so ask for access first: without `READ_CALENDAR` its list is empty, as it is for reminders. The
  viewer has no Edit button and no day preview (`allowsCalendarPreview` is kept), and as there are no invitations it
  never reports `.responded`.
- **Write-only access asks for both permissions.** Adding an event needs reading which calendars there are, so
  `requestWriteOnlyAccessToEvents` asks for `READ_CALENDAR` and `WRITE_CALENDAR`, as full access does. They're one
  permission group, so it's one dialog. `.writeOnly` is reported when only `WRITE_CALENDAR` is granted.
- **Authorization.** Without the platform's services, and always for reminders, it's `.restricted`. A permission
  Android no longer asks for reads `.notDetermined`, as in Contacts, and completions run on the main thread. A decline
  is `false` with no error, as on iOS; without the services the completion also gets `EKError.Code.eventStoreNotAuthorized`.
- **All-day events are stored on UTC days.** The calendar provider keeps all-day events at UTC midnights, so `save`
  stores one from the UTC midnight of its first day to the one after its last, the days read in the event's time
  zone (the device's when it has none). The start and end times within those days are dropped; reading one back
  gives local midnights.
- **One recurrence rule, minute alarms.** Only the first recurrence rule is saved (iOS also keeps one). Alarms are
  rounded to whole minutes and an alarm after the start is stored at the start; proximity alarms throw
  `EKError.Code.alarmProximityNotSupported`.
- **Changes made elsewhere aren't noticed.** `EKEventStoreChanged` comes only for changes made through a store in this
  process, not for the calendar app's or a sync's. `refresh()` reloads an event from the provider, and
  `refreshSourcesIfNecessary()` does nothing. `commit()` and `reset()` do nothing, as every change is made at once.
- **Read-only details.** Attendees and the organizer are read, not written. `creationDate` and `lastModifiedDate` are
  nil, and `birthdayContactIdentifier` is nil. A structured location keeps its title only (Android has a location
  text field), and its `geoLocation` and `radius` aren't stored. Android's events have no URL field, so the URL goes on
  its own line at the end of the description, and comes back from it.
- **Still stubs:** `EKStructuredLocation(mapItem:)` (which needs MapKit), `EKParticipant.contactPredicate` and the
  Address Book forms.
- **Unavailable on Android:** reminders (`EKReminder` and the store's reminder fetches, predicates, saves and access
  request), as Android has no reminders store, and `EKVirtualConferenceProvider`, an iOS app extension point. They're
  marked `@available(Android, unavailable)`.
- **Delegates are `NSObjectProtocol`s,** as on iOS: conform with an `NSObject` subclass, such as a view controller.

### Core Image

`CIImage`, `CIContext`, `CIFilter`, `CIColor` and `CIVector`, rendered on the CPU. A `CIImage` is a recipe (a
bitmap, a solid color, crops, affine transforms, blurs, color adjustments, compositing, blend kernels, processor
kernels), and `CIContext` runs it for the pixels asked for, in floating point, into a `CGImage` (`createCGImage`),
memory (`render(_:toBitmap:...)`, or a `CIRenderDestination` with `startTask(toRender:...)`), a Core Graphics
context (`CIContext(cgContext:)` and `draw(_:in:from:)`; `CIContext(eaglContext:)` is there for GL code, renders
on the CPU too, and its `CGImage`s go into GL textures with `GLKTextureLoader`) or a file (`jpegRepresentation`, `pngRepresentation`,
`tiffRepresentation` and the `write...` methods). The origin is the bottom left, and extents can be infinite
(`CIImage(color:)`, `clampedToExtent()`), as on iOS. `transformed(by:highQualityDownsample:)` averages the source
area when shrinking; `applyingGaussianBlur` uses an exact kernel for small radii and three box passes for large
ones. UIKit's `UIImage(ciImage:)`, `CIImage(image:)`, `CIColor(color:)` and `UIColor(ciColor:)` work.

- **Filters by name:** `CIGaussianBlur`, `CIColorControls`, `CIExposureAdjust`, `CIColorInvert`,
  `CIPhotoEffectMono`, `CIColorMatrix`, `CISourceOverCompositing`, `CIAffineTransform`, `CILanczosScaleTransform`,
  `CICrop`, `CIConstantColorGenerator` and `CIQRCodeGenerator` (byte mode, levels L, M, Q and H, one pixel a module
  with a one-module border); the color effects `CISepiaTone`, `CIColorMonochrome`, `CIFalseColor`, `CIHueAdjust`,
  `CIGammaAdjust`, `CIVibrance`, `CIColorClamp`, `CIColorPolynomial`, `CIColorPosterize`, `CIColorThreshold`,
  `CIColorThresholdOtsu`, `CIMaskToAlpha`, `CIMaximumComponent`, `CIMinimumComponent`, `CILinearToSRGBToneCurve`,
  `CISRGBToneCurveToLinear`, `CIWhitePointAdjust`, `CIToneCurve`, `CIColorCube`, `CIColorCubeWithColorSpace` and the
  seven `CIPhotoEffect...` looks; the generators `CILinearGradient`, `CISmoothLinearGradient`, `CIRadialGradient`,
  `CICheckerboardGenerator`, `CIStripesGenerator` and `CIRandomGenerator`; `CIBoxBlur`, `CIDiscBlur`,
  `CIMorphologyMaximum`, `CIMorphologyMinimum`, `CIMedianFilter`, `CIPixellate`, `CIUnsharpMask`, `CISharpenLuminance`,
  `CIConvolution3X3`, `5X5` and `7X7`, `CIVignette` and `CIVignetteEffect`; and the compositing filters
  (`CIAdditionCompositing`, `CIMultiplyCompositing`, `CIMinimumCompositing`, `CIMaximumCompositing`,
  `CISourceAtopCompositing`, `CISourceInCompositing`, `CISourceOutCompositing`, the 25 `CI...BlendMode` filters over
  the blend kernels, `CIBlendWithMask`, `CIBlendWithAlphaMask`, `CIBlendWithRedMask`, `CIBlendWithBlueMask`,
  `CIDissolveTransition` and `CIColorAbsoluteDifference`). `CIFilter.registerName(_:constructor:classAttributes:)` adds your own, a `CIFilter`
  subclass made with `init()` works, and `localizedName(forFilterName:)`, `localizedName(forCategory:)` and
  `localizedDescription(forFilterName:)` describe them.
- **Kernels:** the 40 built-in `CIBlendKernel`s (Porter-Duff, component and the W3C blend modes, including hue,
  saturation, color and luminosity), through `apply(foreground:background:)` or `CIColorKernel`'s
  `apply(extent:arguments:)`. `CIImageProcessorKernel` subclasses run on the CPU: each input is rendered over its
  `roi(forInput:...)` into memory of `formatForInput(at:)`, `process(with:arguments:output:)` fills the output's
  memory, and several outputs (`apply(withExtents:...)`) work. The first row of their memory is the region's top.
- **Image operations:** `premultiplyingAlpha()`, `unpremultiplyingAlpha()`, `convertingWorkingSpaceToLab()` and
  back (CIE L*a*b*, D65), `isOpaque`, `oriented(_:)` and `orientationTransform(for:)` with Image I/O's
  `CGImagePropertyOrientation` (declared in CoreGraphics here) or the EXIF number, `contentHeadroom` and
  `settingContentHeadroom(_:)`, `CIContext.calculateHDRStats(for:)`, and `autoAdjustmentFilters()`, which measures
  the image and returns a `CIColorControls` that stretches its contrast when it needs it.
  `applyingGainMap(_:headroom:)` multiplies each color by 2^(gain × log2 headroom), the gain map stretched over the
  image (`applyingGainMap(_:)` takes the gain map's `contentHeadroom`, else 4).
- **RAW files:** `CIRAWFilter(imageData:identifierHint:)` and `CIRAWFilter(imageURL:)` decode the file with the
  platform's decoder (Android's reads DNG on most devices) and apply `exposure`, `boostAmount`, `contrastAmount`,
  `sharpnessAmount`, `scaleFactor` and `linearSpaceFilter` to the result, turned by `orientation` first.
- **OpenGL ES textures:** `CIImage(texture:size:flipped:colorSpace:)` reads a 2D RGBA texture of the current EGL
  context when it's made (through a framebuffer and `glReadPixels`), and `CIRenderDestination(glTexture:target:width:height:)`
  renders into memory and uploads it to the texture after each render (`glTexSubImage2D`, rows turned to GL's
  bottom-up order), in the context current then.
- **Values:** `CIFilterShape`, `CISampler` (its wrap, filter and matrix options), `CIImageAccumulator`,
  `CIRenderDestination`, `CIRenderTask` and `CIRenderInfo`, `CIVector(string:)`, the barcode descriptors
  (`CIQRCodeDescriptor`, `CIAztecCodeDescriptor`, `CIPDF417CodeDescriptor`, `CIDataMatrixCodeDescriptor`, with secure
  coding), the feature types, and the option and constant names (`kCIInput...Key`, `kCIAttribute...`,
  `CIRAWFilterOption`, `CIDetector...`).
- **Detectors:** `CIDetector(ofType:context:options:)` for `CIDetectorTypeQRCode` and `CIDetectorTypeFace`, with
  `features(in:)` and `features(in:options:)`. QR codes are read in Swift
  ([QRLocator.swift](Sources/CoreImage/QRLocator.swift), [QRDecoder.swift](Sources/CoreImage/QRDecoder.swift)):
  the image is thresholded block by block (or as a whole when that finds nothing), the three finder patterns are
  found by their 1:1:3:1:1 runs, the alignment pattern refines the perspective, and the modules are read, with
  Reed-Solomon error correction, version information for versions 7 and up, and numeric, alphanumeric, byte, kanji
  and ECI segments. Several codes in one image are each found. A `CIQRCodeFeature` has the code's four corners and
  bounds in the image's coordinates, `messageString` (UTF-8, else ISO 8859-1, unless an ECI says otherwise) and a
  `CIQRCodeDescriptor` with the corrected data codewords, version, mask and level. Faces come from Android's
  `android.media.FaceDetector` through JNI ([DeviceFeatures.swift](Sources/AndroidJNIServices/DeviceFeatures.swift)),
  which gives the point between the eyes and their distance; a `CIFaceFeature`'s bounds, eye and mouth positions
  are placed from those (the left eye is the one nearer the image's left edge). `CIDetectorMaxFeatureCount` and
  `CIDetectorMinFeatureSize` apply to faces, and `CIDetectorImageOrientation` turns the image upright before it's
  searched, with the features put back in the image as given. Tests can set
  `DeviceFeatureServices.faceDetectionOverride` (UIKitPlatform) to a fake `FaceDetectionService`.

**Limits:**

- **Software only.** No GPU, no Metal: a large blur over a full-screen image takes noticeable time, so render off
  the main thread. `CIContext` options are accepted and ignored; there's no cache between renders. Rendering is
  synchronous: a `CIRenderTask` has finished when `startTask` returns.
- **Memory.** Each step holds its pixels as 16-byte floats, so a blur or color chain over a screen-sized image takes
  tens of megabytes while it renders. Shrinking a large image with `transformed(by:)` renders the source a band at a
  time (about 64 MB at most), but steps under the transform (a blur of the full-size photo) are still rendered
  whole for each band. This hasn't been measured on a device.
- **sRGB only.** Images and colors are taken as sRGB, whatever color space they name; `matchedToWorkingSpace(from:)`
  and `matchedFromWorkingSpace(to:)` return the image unchanged, and `colorSpace` is device RGB. HDR options are
  accepted and do nothing: renders are clamped to 0...1 except into float destinations with `isClamped` off.
- **Some filters.** Only the filters above exist (`CIFilter(name:)` returns nil for the rest), and a registered
  filter you get from `CIFilter(name:)` passes its inputs to the constructor's filter rather than being it. The
  looks follow the usual formulas rather than Apple's tuning, so colors can differ slightly from iOS: the
  `CIPhotoEffect...` filters are approximations, `CIToneCurve` joins its points with straight lines rather than a
  spline, `CICheckerboardGenerator` and `CIStripesGenerator` ignore `inputSharpness` (edges are hard), the vignettes'
  falloff curves are this module's own, and `CIRandomGenerator`'s noise isn't iOS's.
- **RAW is what the decoder gives.** `CIRAWFilter` works on the image the platform decoder has already developed, so
  noise reduction, highlight recovery, lens correction, local tone mapping, moire reduction, despeckle and detail
  report not supported and those amounts, the neutral temperature, tint and point, the shadow and draft settings are
  kept without an effect. `properties` is empty and `previewImage` and the mattes are nil (the decoder returns no
  metadata or auxiliary images); `supportedCameraModels` is empty, as support depends on the device's decoder;
  `downloadResources` completes at once. With no decoder (Linux hosts) both initializers return nil.
- **GL textures are copied.** Core Image renders on the CPU, so a texture image is a copy of the texture's pixels
  when the image was made (later drawing into the texture doesn't change it), and both need a current EGL context
  (without one, and on Linux hosts, the image is clear, of the size asked for, and rendering into the destination
  throws). OpenGL ES is looked up in the system's libraries when a texture is first used, so Core Image doesn't link
  it. A destination with a `blendKernel` reads the texture's pixels back before blending. The texture must
  be RGBA (other formats read as what `glReadPixels` gives for `GL_RGBA`); `target` must be `GL_TEXTURE_2D`.
  `CIRAWFilter.orientation` turns the decoded image, which the platform decoder may already have turned upright.
- **Not written yet, so they trap:** the depth-blur filters, `regionOfInterest(for:in:)`,
  `serializedXMP(from:inputImageExtent:)`, `CIImage(imageProvider:...)`, and everything that takes a `CVPixelBuffer`,
  `CGImageSource` or AVFoundation depth data and mattes.
  `CIFilter`'s typed builders (`CIFilter.gaussianBlur()`) aren't there; use names and keys. Image processor kernels
  get one region for all of an input's ROI tiles.
- **Detectors find QR codes and faces only.** `CIDetector(ofType:)` returns nil for rectangles and text, as iOS
  does for a type it doesn't know. Faces are found upright and frontal (Android's detector): no `faceAngle`, smiles,
  closed eyes or tracking IDs, and the mouth and face bounds are estimated from the eyes. Images are searched at
  most 1024 pixels on a side for faces and 4096 for QR codes (larger ones are shrunk), and without the services
  (`hasCode` doesn't matter: the detector is a framework class; `NDKPlatform.servicesFactory = nil`, or off Android)
  there are no faces. QR codes must be printed dark on light, not mirrored, and the accuracy option is ignored:
  every search is thorough. Micro QR codes aren't read.
- **Not available on Android** (a compile error that says why): custom kernels (`CIKernel(source:)`, the Metal
  initializers, `kernels(withMetalString:)`), as Android has no compiler for Core Image's GPU kernels (use
  `CIImageProcessorKernel`), and everything that takes Metal objects (`CIContext(mtlDevice:)`,
  `CIImage(mtlTexture:options:)`, `CIRenderDestination(mtlTexture:commandBuffer:)` and the like), and `IOSurface`,
  Apple's shared GPU memory (Android's `AHardwareBuffer` is a different API).
- **Encoding.** JPEG and PNG come from the platform (Android's `Bitmap.compress`); on Linux hosts and in tests
  there's no encoder and they return nil. TIFF is written here, uncompressed with premultiplied alpha. HEIF returns
  nil, and the HEIF, 10-bit HEIF and OpenEXR methods that throw do.

### Core Media

Core Media is pure Swift over Foundation, so it behaves the same on Android and on hosts.

- **Times.** `CMTime` (values over a timescale, with the invalid, indefinite and infinite flags), its arithmetic,
  comparison, rounding and conversion functions (`CMTimeAdd`, `CMTimeCompare`, `CMTimeConvertScale` and the rest),
  `CMTimeRange`, `CMTimeMapping`, clamping and folding into ranges, mapping between ranges, the dictionary forms
  (`CMTimeCopyAsDictionary` and the `MakeFromDictionary` functions) and the descriptions. Times compare exactly
  across timescales, and equal times hash equally.
- **Format descriptions.** `CMFormatDescription` with its media type, subtype and extensions (the typed
  `Extensions` collection and the `kCMFormatDescriptionExtension_…` keys), video dimensions, presentation
  dimensions (pixel aspect ratio and clean aperture), equality that can ignore extension keys, time code and text
  descriptions, and H.264 and HEVC descriptions made from parameter sets, whose picture size is read from the
  sequence parameter set.
- **Block buffers.** `CMBlockBuffer` as a list of pieces over memory blocks: blocks allocated on first use, memory
  handed over with a deallocator or a `CMBlockBufferCustomBlockSource`, references to other buffers (which share
  their memory), contiguous copies, and the copy, replace, fill and access functions.
- **Sample buffers.** `CMSampleBuffer` with its data buffer, format description, timing and size entries (one entry
  stands for every sample), data readiness (the make-data-ready handler, tracking another buffer and the
  `dataBecameReady` and `dataFailed` notifications), invalidation, copies with new timing or for a range of
  samples, single-sample buffers, output times from the trim and speed attachments, and per-sample attachments.
  Attachments (`CMSetAttachment`, `CMPropagateAttachments`, the `attachments` view) work on block buffers, sample
  buffers, clocks and timebases.
- **Clocks and timebases.** `CMClock.hostTimeClock` (the device's uptime clock), `CMTimebase` over a clock or
  another timebase, with time, rate and anchors, `effectiveRateChanged` and `timeJumped` notifications, and timers
  (`Timer` and `DispatchSourceTimer`) whose next fire date follows the timebase; `CMSyncConvertTime` and the other
  `CMSync` functions.
- **Queues.** `CMBufferQueue` (unsorted or sorted by output time, with triggers, end of data and validation),
  `CMSimpleQueue` and `CMMemoryPool`.
- **Constants.** The error codes, media types, codec and pixel types, and string keys have their iOS values.
- **Core Audio types.** `AudioStreamBasicDescription`, `AudioStreamPacketDescription`, `AudioBuffer`,
  `AudioBufferList` with `UnsafeMutableAudioBufferListPointer`, `AudioChannelLayout` and its descriptions, bitmaps
  and tags (`AudioChannelLayoutTag_GetNumberOfChannels`), `AudioTimeStamp`, `SMPTETime`, and the `kAudioFormat…`,
  format flag, channel label, layout tag and error constants, with iOS's values (iOS has them in CoreAudioTypes).
- **Audio.** Audio format descriptions (`CMAudioFormatDescriptionCreate`, the stream description, channel layout,
  magic cookie and format list, and equality that compares them), audio sample buffers with packet descriptions
  (timing from the frames per packet), copying linear PCM into an `AudioBufferList`, the buffer list of a sample
  buffer's data (`withAudioBufferList`) and making a data buffer from one.
- **Sample properties.** `CMSampleBuffer.SampleAttachments` (typed sync, dependency, display and HEVC attachments over
  the attachment dictionary), `HEVCTemporalInfo`, `SampleProperties`, `SamplePropertiesCollection` and the
  `SizePerSample` and `TimingPerSample` forms.
- **Tags and tagged buffers.** `CMTag` and `CMTypedTag` with their categories (media type, track, channel, video
  layer, pixel format, packing, projection and stereo view), tag searches over sequences, `CMTaggedBuffer`,
  `CMTaggedDynamicBuffer` and tagged buffer group format descriptions (`matchesTaggedBufferGroup` ignores the
  order of tags and buffers).
- **Ready sample buffers and data block buffers.** `CMReadySampleBuffer` for data, sample references, markers,
  tagged buffers and dynamic content, with its typed timing, sample properties, splitting and attachments;
  `CMReadOnlyDataBlockBuffer` (a collection of bytes whose slices keep their indices), the noncopyable
  `CMMutableDataBlockBuffer` with its regions, block sources and memory pool, and `CMCustomNotificationInfo`.
- **Metadata.** Identifiers from key spaces and keys and back, the data type registry with the base and
  QuickTime types, and boxed metadata format descriptions from keys, specifications or by merging.
- **Sample descriptions.** Image, sound (versions 0, 1 and 2, and ISO sample entries), 3GPP text, time code,
  closed caption and boxed metadata descriptions to and from the big-endian bytes movie and MP4 files store, and
  the `CMSwap…` functions that swap their fixed fields.
- **More format values.** `ContentColorVolume`, the camera calibration lens collection, `appleLog2`,
  `CMAudioFormatDescriptionCreateSummary` and `CMTextFormatDescriptionGetFontName`.

**Limits:**

- **No decoding.** Format descriptions and sample buffers carry media; nothing in Core Media decodes or plays it.
- **No image buffers.** The `CVImageBuffer` and `CVPixelBuffer` API waits for Core Video types and isn't there:
  sample buffers' image buffers, `CMTaggedBuffer.Buffer.pixelBuffer` and `CMReadySampleBuffer`'s pixel buffer
  content, the `CVAttachment`-based attachment typealiases and the raw attachment values of `CMTime`,
  `CMTimeRange` and the other attachment types, and `CMSampleBufferAttachmentKeyDefinitions`. An audio
  description's format list has one entry, its own format: there are no layered (HE-AAC) formats.
- **No `simd_float3x3`.** `CMCameraIntrinsicMatrix.matrix` and the camera calibration's `intrinsicMatrix` (and the
  calibration initializer that takes one) aren't there; a calibration is made from its dictionary, which keeps the
  matrix's 48 bytes.
- **Multi-layer video.** `CMFormatDescription.tagCollections` is a generated stub: iOS reads the tag collections of
  multi-layer HEVC from its configuration, which isn't parsed here. `audioChannelLayout` (a
  `ManagedAudioChannelLayout`) isn't there.
- **Not yet ported:** timebase timers on `CFRunLoopTimer`, which needs Core Foundation run loop types; `Timer` and
  dispatch source timers (also through `CMTimebaseAddTimerDispatchSource`, which takes a `DispatchSource`) work.
- **Clocks.** The host time clock is the device's uptime clock. `CMAudioClockCreate` makes a clock that runs with
  it, as Android doesn't hand out the audio output's own clock, and reports that it might drift from other clocks
  as an audio clock may. Epochs are kept and compared, but nothing produces one.
- **References.** `init(referencing:)` on block buffers, queues, clocks and timebases makes another object for the
  same buffer, queue, clock or timebase: it shares the state, compares equal, and a timebase's notifications are
  posted for each of them; `===` tells them apart. On format descriptions and sample buffers it makes an equal
  copy.
- **Metadata identifiers.** Keys that are strings are percent-escaped from UTF-8, where iOS uses Mac Roman for
  characters outside ASCII.
- **Sample descriptions.** Descriptions are written with the fields their layouts publish and the extensions
  CoreMedia keeps; the colour, pixel aspect and field atoms iOS adds for some extensions aren't written (atoms in
  `SampleDescriptionExtensionAtoms` are). QuickTime text (`'text'`) descriptions aren't written, as on iOS without
  their extensions. Magic cookies go in a `'wave'` atom (QuickTime) or an `'esds'` box (AAC in ISO files). Metadata
  key entries keep their key, data type and language; other parts of a key entry aren't written.
- **Buffer queue handlers.** `CMBufferQueueCreateWithHandlers` takes a pointer to a `CMBufferQueue.Handlers` value,
  as blocks can't be in a C structure here.
- **Data block buffers.** A slice of a read-only buffer's regions is clipped to the slice, and
  `withContiguousStorageIfAvailable` hands out the storage whenever the bytes are contiguous.
- **Equality by content.** Format descriptions are equal when their values are, as on iOS.

### AVFoundation

Video and audio playback through Android's `MediaPlayer`: `AVPlayer`, `AVPlayerItem`, `AVURLAsset` (with
`AVURLAssetHTTPHeaderFieldsKey`) and `AVPlayerLayer`. The player reports `status`, `timeControlStatus`, `rate` and
the item's `status`, `duration`, `presentationSize` and buffering flags through block-based key-value observation
(`observe(\.timeControlStatus, options:)`, returning an `NSKeyValueObservation`), posts
`didPlayToEndTimeNotification` and `failedToPlayToEndTimeNotification`, seeks with tolerances and completion
handlers, follows `actionAtItemEnd`, and runs periodic time observers. Seeks are made one at a time: one asked
for while another is under way waits for it, replacing any already waiting, and only the latest one's completion
gets `true`. A player showing video pauses when the app goes to the background unless its
`audiovisualBackgroundPlaybackPolicy` is `.continuesIfPossible`; sound-only items keep playing. An `AVPlayerLayer` (a view's `layerClass`,
or a sublayer) shows the video in a `TextureView` that AndroidKit keeps over the layer's place on screen, scaled per
`videoGravity`, and hidden while the layer isn't in a window, is hidden or is covered by a presented view
controller. `AVCaptureDevice.authorizationStatus(for:)` and `requestAccess(for:)` ask for the camera and
microphone; `AVAudioSession` keeps its category, mode and options, lists Android's audio devices as its routes
(`currentRoute`, `availableInputs`, `AVAudioSessionPortDescription` with iOS's port types) and posts
`routeChangeNotification` when a device comes or goes, and `overrideOutputAudioPort(.speaker)` moves call audio to
the speaker; `AVMakeRect` fits an aspect ratio.

Assets, tracks and metadata load through iOS's async API: `load(.duration, .tracks)` (one or several properties),
`status(of:)`, `loadTracks(withMediaType:)`, `loadMetadata(for:)` and the completion-handler and deprecated
synchronous forms. AVFoundation reads MP4, M4A, M4V and QuickTime files itself (movie and track headers, sample
tables for sizes, frame rates, data rates and languages, and QuickTime `mdta`, iTunes `ilst` and user-data
metadata); other files and network URLs are read on Android by `MediaExtractor` and `MediaMetadataRetriever`
through AndroidKit's `AssetBridge` Java helper. `AVMetadataItem` (with `AVMutableMetadataItem`, identifiers,
keys, key spaces and common keys that map as on iOS, filtering by identifier, language and `forSharing()`, and
lazily loaded values), `AVTimedMetadataGroup`, and the `AVFileType`, `AVMediaCharacteristic`, `AVMetadataKey`,
`AVMetadataIdentifier`, `AVVideoCodecType` and settings-key constants have iOS's values. `AVError` has iOS's codes
and user-info accessors, and matches in `catch AVError.fileAlreadyExists`. `AVQueuePlayer` plays its items in
turn, `AVPlayerLooper` loops an item (or a time range of it) with copies of it, and `addBoundaryTimeObserver`
calls its block as playback crosses its times. `AVAssetImageGenerator` makes frames with
`MediaMetadataRetriever` (scaled to `maximumSize`, at the closest frame when both tolerances are zero and at a
sync frame otherwise), through `image(at:)`, `images(for:)` and the callback forms. `AVAssetExportSession` copies
an asset's samples into a new MP4 or M4A file with `MediaExtractor` and `MediaMuxer`, trimmed to `timeRange`, with
`export(to:as:)`, `states(updateInterval:)` and the older `exportAsynchronously`. `NSValue(time:)`,
`NSValue(timeRange:)` and `NSCoder`'s `encode(_:forKey:)` and `decodeTime(forKey:)` box times.

Editing is plain Swift over the same asset model. `AVMutableComposition` and `AVMutableCompositionTrack` insert
time ranges of other tracks (or whole assets, into tracks of the same media type), empty ranges, and remove and
scale ranges, keeping iOS's segments (`AVCompositionTrackSegment`, with `validateSegments(_:)` and settable
`segments`); a composition track inserted into another copies its segments, so compositions nest. `AVMovie` reads a
movie from a file or from data, `AVMutableMovie` and `AVMutableMovieTrack` edit one the same way and keep their
settings (rate, volume, transform, time scale, metadata, layers, apertures, track associations and `isModified`),
and `AVFragmentedMovie`, `AVFragmentedAsset` and their minders re-read a growing file every `mindingInterval`. Every
track has `segments`, `segment(forTrackTime:)`, `samplePresentationTime(forTrackTime:)` and `formatDescriptions` (a
`CMFormatDescription` of its codec and size). `AVAssetExportSession` writes a composition or edited movie that is a
trim (each enabled track plays the same stretch of one file) by copying that stretch.

Media selection, streams and downloads are Swift too. `AVMediaSelectionGroup` and `AVMediaSelectionOption` come
from an HLS stream's `EXT-X-MEDIA` renditions (audio, subtitles and closed captions) or a file's audio and text
tracks (grouped by alternate group, as iOS does), with `loadMediaSelectionGroup(for:)`, `preferredMediaSelection`,
`allMediaSelections`, the group's filtering and locale functions, and `AVMutableMediaSelection`. An item's
`select(_:in:)`, `selectMediaOptionAutomatically(in:)` and `currentMediaSelection` choose among them, the player's
`setMediaSelectionCriteria(_:forMediaCharacteristic:)` steers automatic choices, and the chosen audio track of a
file is switched in `MediaPlayer` (`selectTrack`). `AVURLAsset`'s `variants` (`AVAssetVariant` with its video and
audio attributes) come from the multivariant playlist's `EXT-X-STREAM-INF` lines, and `AVAssetVariantQualifier`'s
predicates pick among them. `AVAssetPlaybackAssistant` reads stereo and projected video from `REQ-VIDEO-LAYOUT`.
`AVAssetDownloadURLSession` downloads an on-demand stream over `URLSession`: `makeAssetDownloadTask` (with a
configuration, or the older forms) picks a variant by its qualifiers, fetches its segments and the chosen
renditions' segments, decrypts AES-128 segments, and writes a `.movpkg` folder in Application Support that
`AVURLAsset(url:)` opens and plays offline (`assetCache.isPlayableOffline`); the delegate gets iOS's callbacks
(`willDownloadTo`, `willDownloadVariants`, `didResolve`, `didLoad` with progress, `didFinishDownloadingTo` and
`didCompleteWithError`), and tasks suspend, resume and cancel. `AVAssetDownloadStorageManager` keeps each
download's priority and expiration date and deletes expired downloads. An item's `accessLog()` and `errorLog()`
(and their fetch forms) record its loads, startup time, stalls, seeks, watched time and failures, with
`extendedLogData()` in the W3C extended log format, and `newAccessLogEntryNotification`,
`newErrorLogEntryNotification` and `playbackStalledNotification` are posted. `AVDateRangeMetadataGroup` and its
mutable form keep their items and dates.

`AVVideoComposition` (and its mutable form, `Configuration`, `videoComposition(withPropertiesOf:)` and its
validation with `AVVideoCompositionValidationHandling`), `AVVideoCompositionInstruction` and
`AVVideoCompositionLayerInstruction` keep iOS's values and ramps (a value set at a time holds until the next ramp;
`getOpacityRamp(for:...)` and the other getters answer as iOS's do before, inside and after the ramps).
`AVAssetImageGenerator` draws its frames through a composition's instructions: background color, layer order,
transforms, opacity and crop rectangles, at `renderSize` and `renderScale`.

Permissions are not determined until the app has asked, and denied once Android has refused them (Android doesn't
say whether it asked, so AndroidKit remembers it in `UserDefaults`). The app's manifest needs the permissions it
asks for: `CAMERA`, `RECORD_AUDIO`, and for the photo library `READ_MEDIA_IMAGES` and `READ_MEDIA_VIDEO` (Android
13 and later), `READ_MEDIA_VISUAL_USER_SELECTED` (14 and later, for limited access) and `READ_EXTERNAL_STORAGE`
with `android:maxSdkVersion="32"`; playing from the network needs `INTERNET`. Without the Java helpers, or on hosts,
the player fails its items and the permissions are restricted.

Capture runs on Android's Camera2 through AndroidKit's `CaptureBridge` Java helper. `AVCaptureDevice` lists the
cameras `CameraManager` has (and the microphone), with `DiscoverySession`, `default(for:)` and
`default(_:for:position:)`; the device type comes from the lens's equivalent focal length and its physical cameras.
Each device reports its formats (one per recording size up to 4K), zoom range, focus, exposure bias, ISO and exposure
time ranges, flash, torch levels and stabilization, and takes `torchMode` and `setTorchModeOn(level:)` (also while no
session runs), `videoZoomFactor` and `ramp(toVideoZoomFactor:withRate:)`, focus and exposure modes with points of
interest, and `setExposureTargetBias`. An `AVCaptureSession` with an `AVCaptureDeviceInput` streams the camera at
about its `sessionPreset`'s size and posts `didStartRunningNotification`, `runtimeErrorNotification`, and
`wasInterruptedNotification` when another app takes the camera or the app goes to the background (it resumes on the
way back). `AVCaptureVideoPreviewLayer` shows the stream like `AVPlayerLayer` shows video, per `videoGravity`, and
converts between layer points and points of interest. `AVCapturePhotoOutput` takes JPEG photos (with flash off, on or
auto) and calls the capture delegate in iOS's order; `AVCaptureMovieFileOutput` records MPEG-4 movies (H.264, with
AAC sound when the session has a microphone input) and can pause, resume and stop at `maxRecordedDuration` or
`maxRecordedFileSize`. `AVCaptureDevice.RotationCoordinator` gives the preview and capture rotation from the
interface orientation. Without the Java helper, or on hosts, there are no cameras.

Cameras with Camera2's manual sensor capability take `setExposureModeCustom(duration:iso:)` and
`setFocusModeLocked(lensPosition:)` (the lens position is a share of the closest focus distance, 0 closest and 1
infinity), and those with its manual post-processing capability take `setWhiteBalanceModeLocked(with:)` gains;
locked white balance is Camera2's auto white balance lock. The completion handlers get the timestamp of the first
capture result after the change. `exposureDuration`, `iso`, `lensPosition`, `lensAperture`,
`deviceWhiteBalanceGains` and `isAdjustingFocus`, `isAdjustingExposure` and `isAdjustingWhiteBalance` follow the
camera's capture results (about ten times a second). `activeVideoMinFrameDuration` and
`activeVideoMaxFrameDuration` set the auto-exposure's frame rate range (and a movie's frame rate), from the format's
`videoSupportedFrameRateRanges`. A format's `supportedMaxPhotoDimensions` are the camera's JPEG sizes of its shape,
and the photo output's `maxPhotoDimensions` picks the photo size (the largest by default). `AVCaptureAudioDataOutput`
hands the microphone's audio (16-bit mono linear PCM, through AAudio) to its delegate as `CMSampleBuffer`s on its
queue, and meters it into its connection's `AVCaptureAudioChannel`. `AVExternalStorageDevice` lists removable
volumes (SD cards and USB drives, from `StorageManager`) with their sizes, and `nextAvailableURLs(withPathExtensions:)`
names new files in the `DCIM` folder of the app's own folder on the volume, which needs no permission.

Captions (`AVCaption` and its styles, `AVCaptionRegion`, `AVCaptionGrouper`, `AVCaptionRenderer` drawing through
UIKit text, the conversion validator and conformer), `AVCaptureTimecode` with its frame-count and clock sources, and
`AVAudioMix` with volume ramps are plain Swift.

Audio (iOS's AVFAudio, which AVFoundation re-exports) is Swift over Android's AAudio and media NDK:

- **Formats and buffers.** `AVAudioFormat` (common formats, stream descriptions, settings dictionaries, channel
  layouts, format descriptions), `AVAudioChannelLayout`, `AVAudioPCMBuffer` (float, 16-bit and 32-bit, interleaved
  or not), `AVAudioCompressedBuffer` and `AVAudioTime` (host time is the monotonic clock in nanoseconds).
- **Files.** `AVAudioFile` reads and writes linear PCM WAVE, AIFF, AIFC and CAF files itself, converting to and from
  the processing format, with `framePosition` seeking. Other files (MP3, AAC, FLAC, Ogg and whatever else the device
  decodes) are decoded on Android with `MediaExtractor` and `MediaCodec` when they are opened; writing AAC (`.m4a`,
  `.mp4` or `.aac`) encodes with `MediaCodec` and `MediaMuxer`.
- **Engine.** `AVAudioEngine` with its input, output and main mixer nodes, `AVAudioPlayerNode` (buffers, files and
  segments, looping and interrupting options, completion callback types, `play(at:)`, `playerTime(forNodeTime:)`),
  `AVAudioMixerNode` (volume and pan per input, sample rate and channel conversion), `AVAudioSourceNode`,
  `AVAudioSinkNode`, taps (`installTap(onBus:bufferSize:format:block:)`), connection points, and manual rendering
  (offline and realtime, `renderOffline(_:to:)`, `manualRenderingBlock`, input from a block). The output and input
  run on AAudio streams (float PCM, low-latency, shared); the input node's voice processing uses AAudio's voice
  communication preset.
- **Effects.** `AVAudioUnitEQ` (its bands' filter types, frequency, bandwidth, gain and bypass, and global gain),
  `AVAudioUnitReverb` and `AVAudioUnitDistortion` (with their factory presets and wet and dry mix),
  `AVAudioUnitDelay`, `AVAudioUnitVarispeed` and `AVAudioUnitTimePitch` are digital signal processing written in
  Swift (biquad filters, a comb and all-pass reverb, a delay line, resampling and overlap-add), rendered in the
  engine's graph.
- **Converter.** `AVAudioConverter` converts linear PCM between sample formats, channel counts (with `channelMap`
  and `downmix`), interleaving and, through `convert(to:error:withInputFrom:)`, sample rates (a windowed sinc
  resampler whose length follows `sampleRateConverterQuality`).
- **Sample buffers.** `AVSampleBufferAudioRenderer` plays linear PCM `CMSampleBuffer`s on an AAudio stream at the
  times of its timebase, with `volume`, `isMuted`, flushing and `requestMediaDataWhenReady(on:using:)`, and
  `AVSampleBufferRenderSynchronizer` drives its renderers' shared timebase (rate, time, periodic and boundary time
  observers, `delaysRateChangeUntilHasSufficientMediaData`).
- **Players and recorders.** `AVAudioPlayer` (files or data, looping, volume, fades, pan, rate with `enableRate`,
  metering, `play(atTime:)`, `channelAssignments`, delegate) and `AVAudioRecorder` (PCM files or AAC, timed recording, pause, metering).
- **Speech.** `AVSpeechSynthesizer` speaks `AVSpeechUtterance`s with Android's `TextToSpeech` through AndroidKit's
  `SpeechBridge` Java helper: its own queue, pre and post delays, rate, pitch, volume and voice, the delegate's
  start, finish, pause, continue, cancel and word-range callbacks, pausing and stopping at once or at the next word,
  and `write(_:toBufferCallback:)` into PCM buffers. `AVSpeechSynthesisVoice` lists the engine's installed voices
  (identifiers are Android's voice names; `speechVoices()` is empty until the engine has started, and
  `availableVoicesDidChangeNotification` is posted when it has). The app's manifest needs a `<queries>` entry for
  the `android.intent.action.TTS_SERVICE` intent on Android 11 and later.

**Limits:**

- **Video sits over UIKit.** The video is an Android view above AndroidKit's surface, so UIKit content can't be
  drawn over it, it isn't clipped by its superviews or rounded corners, it doesn't animate with layer animations
  (it follows the layer's frame about every 50 ms), and it doesn't appear in snapshots.
- **Compositions and movies are timelines.** They answer for their tracks, segments, durations and formats, but
  only a trim (one stretch of one local file) exports, and players play URL assets only. `AVMutableMovie` keeps
  its segments as references to the source files: `copySampleData` is ignored, `append(_:)` adds no samples, and
  movie headers aren't written. No `AVAssetReader` or `AVAssetWriter`, sample cursors or content keys.
  `seek(to: Date)` does nothing and `currentDate()` is nil.
- **Video compositions draw stills only.** Only `AVAssetImageGenerator` applies one, from the first video track's
  frame; an export with a composition and a preset that copies samples (all of Android's) fails with
  `AVError.invalidVideoComposition`, and a player item's `videoComposition` isn't applied by `MediaPlayer`. Custom
  compositors (`customVideoCompositorClass`) and Core Image filter handlers aren't run: the image generator fails
  with `AVError.operationNotSupportedForAsset` for them, and the animation tool isn't drawn.
- **Media selection on the player.** Choosing an audio option switches `MediaPlayer`'s track for local and
  progressive files (it matches the option to the n-th audio track `MediaPlayer` reports); a stream's renditions
  are listed and chosen but `MediaPlayer` keeps playing the rendition it picked. A chosen subtitle track is
  selected in `MediaPlayer`, but its text isn't drawn over the video. Variants report no audio sample rates (HLS
  playlists don't carry them), so the sample-rate predicates match nothing.
- **Stream downloads.** Only on-demand playlists download (a live playlist fails the task); segments are joined
  into one file per variant and rendition, only AES-128 encryption (with keys at plain URLs) is decrypted, and
  SAMPLE-AES and FairPlay content fail. A download doesn't survive the app's process: there's no background
  `URLSession` on Android, so an unfinished task is lost when the app exits. Downloaded renditions are kept beside
  the media but an offline asset plays the main media file. The storage manager deletes expired downloads when it's
  first used, not while the app is closed.
- **Logs.** Access log values Android doesn't report (bytes transferred, dropped frames, observed bit rates,
  server addresses) are -1 or nil, as iOS writes unknown values. iOS's `accessLog` and `errorLog` async properties
  can't be declared in Swift beside the methods of the same names, so there are only the methods and
  `fetchAccessLog(completionHandler:)` and `fetchErrorLog(completionHandler:)`.
- **Typed track lists.** iOS's `AVComposition.tracks` is `[AVCompositionTrack]` (and `AVMutableComposition`'s
  `[AVMutableCompositionTrack]`, `AVMovie`'s `[AVMovieTrack]` and so on), which Swift can't declare as an override
  of `AVAsset.tracks`. AndroidKit gives these types their own `tracks`, `tracks(withMediaType:)`,
  `loadTracks(withMediaType:)` and (for composition tracks) `segments` in extensions, so code that names the
  composition or movie type gets iOS's types; through an `AVAsset` or `AVAssetTrack` reference they're the base
  types, holding the same objects.
- **Asset reading.** Without the Java helper (or on hosts), only MP4 and QuickTime files on disk are read; other
  files fail with `AVError.fileFormatNotRecognized`. `MediaExtractor` doesn't give movie-level transforms, sample
  dependencies or exact sample counts, so network assets report what it does (rotation becomes the video track's
  `preferredTransform`).
- **Export copies samples.** Only `AVAssetExportPresetPassthrough`, `AVAssetExportPresetHighestQuality` (which
  copies too) and `AVAssetExportPresetAppleM4A` (audio only) exist: there's no re-encoding, so other presets make
  no session. Output is MP4, M4V, M4A or 3GPP; `metadata`, `audioMix`, `fileLengthLimit` and resumable exports
  aren't applied, and the estimates come from the asset's data rate.
- **Image generation** decodes one frame at a time on a background queue; `apertureMode` and `dynamicRangePolicy`
  are stored only, and so is `appliesPreferredTrackTransform`: whether a rotated video's frame comes out upright is
  up to the device's `MediaMetadataRetriever`.
- **Not on Android at all:** coordinated playback (`AVPlaybackCoordinator`, `AVPlayer.playbackCoordinator` and the
  rest of SharePlay's playback API), `AVExternalSyncDevice` camera accessories, AirPlay's
  `externalPlaybackVideoGravity`, caption previews and FairPlay Streaming key responses
  (`AVContentKeyResponse(fairPlayStreamingKeyResponseData:)`; Android's DRM is Widevine) are marked unavailable.
- **Capture.** One camera per session (`isMultiCamSupported` is false); no photos while a movie records; the
  preview sits over UIKit as video does. There are no video data, depth, metadata (barcode and face) or RAW photo
  outputs (AndroidKit has no `CVPixelBuffer`), and photos are JPEG only: no HEIF, embedded thumbnails, previews,
  depth or constant color. A photo settings object's `maxPhotoDimensions` is kept; photos use the output's.
  Changing the output's `maxPhotoDimensions` while running restarts the camera. Manual exposure, lens position and
  white balance gains are there only on cameras with Camera2's manual capabilities; `lensPosition` is derived from
  the focus distance, not the lens's travel, and gray world gains are the camera's current ones. An
  `AVCaptureAudioChannel` has levels only while an `AVCaptureAudioDataOutput` takes the microphone, whose rate is
  the device's (usually 48 kHz). A session's deferred start runs at once (`runDeferredStartWhenNeeded()` tells the
  delegate it will and did run). `AVExternalStorageDevice` writes only to the app's folder on the volume (which
  Android deletes with the app); it never reports a volume as too slow, and access is always authorized. Apple's own camera effects
  and hardware (Center Stage, Portrait and Studio Light effects, reactions, Camera Control, cinematic and spatial
  video, Live Photos, ProRAW, person and segmentation mattes) report that they aren't supported, and the calls that
  would turn them on are unavailable on Android. An `AVAudioMix` is kept but Android's player plays the asset's own
  mix.
- **Audio session.** Nothing reaches Android's audio focus: categories, modes and activation are stored, and no
  interruption is posted. One combination changes Android's audio: activating `.playAndRecord` in the `.voiceChat`
  or `.videoChat` mode puts `AudioManager` in communication mode (`MODE_IN_COMMUNICATION`, which plays on the
  receiver), with the speaker for `.videoChat` or `.defaultToSpeaker`; deactivating it, or another category or mode,
  goes back to normal mode. `setPreferredInput(_:)` picks the device AAudio input streams record from (the
  engine's input node, `AVAudioRecorder` and `AVCaptureAudioDataOutput`), `setPreferredSampleRate(_:)` is the rate
  output streams opened afterwards ask AAudio for, and `AVAudioApplication.setInputMuted(_:)` makes those inputs
  record silence (not a movie output's sound, which Android's `MediaRecorder` records). The other preferences (I/O
  buffer duration, channel counts, input orientation, echo cancelled input, multichannel content, the interruption
  and haptics preferences) are kept and reported back only. The input gain isn't settable, there are no data
  sources (`inputDataSources`, a port's `dataSources`), no microphone injection
  (`microphoneInjectionPermission` is `.serviceDisabled`), and `renderingMode` is always `.monoStereo`.
- **Routes and the speaker override.** `AudioRouteBridge` (in Android/java) reads `AudioManager`'s devices. The
  current output is the communication device in a call (Android 12 and later), else the devices media plays to
  (Android 13 and later), else the connected device Android prefers (Bluetooth, then a USB or wired headset, then
  the speaker); the current input is a headset's microphone when there is one, else the built-in one. Port names
  are Android's product names, `uid` is Android's device ID, and data sources are nil. `channels` has as many
  channels as `AudioDeviceInfo`'s channel counts or masks give (nil when they give none), named "<port name> 1",
  "<port name> 2" and so on, with an unknown `channelLabel`: Android doesn't name or label a device's channels.
  An output's `isSpatialAudioEnabled` is whether Android's `Spatializer` is on, available on the current route and
  would spatialize multichannel media (Android 12L and later; false before, and for inputs): Android says this for
  the route in use, not for each device.
  `overrideOutputAudioPort` throws (`NSOSStatusErrorDomain`, `'!cat'`) outside `.playAndRecord`, as on iOS; it's
  `AudioManager.setCommunicationDevice` on Android 12 and later and `setSpeakerphoneOn` before, which move call
  audio, not media played in normal mode (Android plays that on the speaker already, unless headphones are
  connected). The override and communication mode need `android.permission.MODIFY_AUDIO_SETTINGS` in the
  manifest. `routeChangeNotification` is posted on the main queue, with `.newDeviceAvailable` or
  `.oldDeviceUnavailable` for devices that come or go, `.override` for the override and `.categoryChange` for
  communication mode, and the previous route; without AudioRouteBridge in the APK, the route is the built-in speaker
  and microphone and nothing is posted.
- **Key-value observation** covers the properties above, through the `observe` methods; there's no general KVO
  (`addObserver(_:forKeyPath:)`), and `@objc dynamic` properties of the app's own classes aren't observable.
- **Rates.** `rate` and `playImmediately(atRate:)` use `PlaybackParams` (Android 6 and later); reverse playback and
  external playback (AirPlay) aren't supported.
- **Background.** Nothing keeps the process running in the background: `.continuesIfPossible` keeps Android's player
  playing only while the system lets the app live (there's no foreground media service or media session). An
  `AVPlayerLayer` with a player checks its place on screen every 50 ms on the main thread, also while it's off
  screen.
- **No HDR.** `availableHDRModes` is empty and `eligibleForHDRPlayback` is false.
- **Audio engine.** The effect units can't be made from an `AudioComponentDescription` or a saved preset, have no
  `audioUnit` or `auAudioUnit`, and sound like, but not the same as, Apple's (the reverb and distortion presets set
  their own character). The time-pitch unit overlaps grains at half their length whatever its `overlap`, and its grains can be heard on
  sustained chords. There are no environment
  (3D) or MIDI units. `AVAudioConverter` converts linear PCM only (an encoded format makes `init(from:to:)` return
  nil); the simple `convert(to:from:)` doesn't change sample rates (as on iOS) and the bit rate, cookie and prime
  settings are kept only. `AVSampleBufferAudioRenderer` plays linear PCM only (an encoded buffer fails it) and a
  synchronizer rate other than 1 changes the pitch; the time-pitch algorithm and spatialization formats are kept.
  The 3D mixing properties are kept but not rendered;
  a player node's or audio player's `rate` resamples, so it changes pitch too. Voice processing is the input preset
  only (no ducking or bypass), and the engine doesn't follow route or configuration changes, so
  `configurationChangeNotification` isn't posted. On hosts the output and input are a silent clock that pulls
  (and gives) silence every 10 ms.
- **Audio files.** Encoded files are decoded whole into a temporary WAVE file when opened, so opening a long one
  takes a while; AAC is the only encoded format written. `AVAudioPlayer` with data writes it to a temporary file
  first. `read(frameCount:)` and `write(from:)` with `AVReadOnlyAudioPCMBuffer` aren't there yet.
- **Speech.** Pausing stops the engine and continuing speaks the rest of the text again from the word it stopped
  at. Android's engines get plain text: an utterance's attributes, and SSML (made by `init(ssmlRepresentation:)`,
  whose markup is dropped) aren't applied. `write(_:toBufferCallback:toMarkerCallback:)` estimates where each word's
  audio starts from its place in the text. Voices have no gender or traits, there's no Personal Voice
  (`personalVoiceAuthorizationStatus` is `.unsupported`) or synthesis provider extensions, and the engine plays on
  its own audio stream, so `usesApplicationAudioSession` and `mixToTelephonyUplink` change nothing. With
  `outputChannels`, an utterance is synthesized into a file first and played on those channels of their port's
  device, so it starts later, its word ranges are estimated from each word's place in the text, and continuing after
  a pause synthesizes the rest again. Without the Java helper (or on hosts) utterances finish at once without being
  spoken.
- **Channel assignments.** `AVAudioPlayer.channelAssignments` and `AVSpeechSynthesizer.outputChannels` play on the
  device of the descriptions' port (AAudio's device ID) and on the channel numbers they give; descriptions of other
  ports are left out, and panning doesn't apply. Android doesn't name or label a device's channels, so a channel
  number is the device's own order. `AVAudioRecorder` has no `channelAssignments` yet.

### AVKit

`AVPlayerViewController`: the player's video filling its view with `videoGravity`, a `contentOverlayView`, and
simple controls (tap to play or pause, and a progress bar) when `showsPlaybackControls` is on. Its `speeds` are
`AVPlaybackSpeed`s (`systemDefaultSpeeds` by default: half, normal, 1.25, 1.5 and double speed, with
`localizedNumericName` such as "1.5×"); `selectSpeed(_:)` makes the player's `defaultRate` the speed's rate, and
changes a playing player's rate at once, and `selectedSpeed` is the one selected (or the one matching `defaultRate`).
The delegate protocol has every method of iOS's, all optional.

`AVPictureInPictureController` (with a player layer or a video call's `ContentSource`,
`AVPictureInPictureVideoCallViewController` and the delegate) runs on Android's Picture in Picture
(`Activity.enterPictureInPictureMode` with `PictureInPictureParams` shaped like the video, through AndroidKit's
`PictureInPictureBridge`). Android shrinks the whole activity, which for a UIKit app is the whole window, so while
it's active the controller's player fills the window (a video call's content view controller covers it instead).
`startPictureInPicture()` tells the delegate `willStart`, then `didStart` once Android has entered it, or
`failedToStart` with `AVKitError.pictureInPictureStartFailed`; `stopPictureInPicture()` brings the app back full
screen. Bringing it back (with Android's expand button or the stop call) asks the delegate to restore the user
interface, then reports `didStop`; dismissing the small window pauses the player and reports `didStop` without
asking. `canStartPictureInPictureAutomaticallyFromInline` enters as the user leaves the app while the video plays
(`setAutoEnterEnabled` on Android 12 and later; on Android 11 the activity must be AndroidKit's `UIKitActivity`,
which enters from `onUserLeaveHint`), and `AVPlayerViewController` does the same when it and
`allowsPictureInPicturePlayback` are set, telling its own delegate. The activity must declare
`android:supportsPictureInPicture="true"` in the manifest (and handle its size changes, with `configChanges`
including `screenSize|smallestScreenSize|screenLayout|orientation`, as a UIKit app's activity does); without it, on
a device without the feature (`FEATURE_PICTURE_IN_PICTURE`) or without the Java helper,
`isPictureInPictureSupported()` is false and starting fails. `isPictureInPicturePossible` is also false while the
user has turned Picture in Picture off for the app, while there's no player item (or video call view) and while
it's active. Changes are seen through the activity's lifecycle, so they reach a plain `NativeActivity` too;
`UIKitActivity` reports entering sooner. `pictureInPictureButtonStartImage` and `pictureInPictureButtonStopImage`
are template images drawn here.

`AVAudioSession.prepareRouteSelectionForPlayback` always answers to play, on `.local`: Android plays through its
current output (the speaker, headphones or the Bluetooth device the system routes to). `AVPlayerItem`'s
`interstitialTimeRanges` is empty, as on iPhone. `AVKitError` and `AVKitErrorDomain`, `AVDisplayDynamicRange`,
`AVVideoFrameAnalysisType`, `AVCaptureEventPhase` and the playback interface values and protocols
(`AVPlaybackUserInterfaceContentMetadata`, its artwork, `AVPlaybackUserInterfaceTimelineSegment`, the playback
position, state and seek capabilities, and the playback, time, volume and metadata protocols) are plain values.

**Limits:**

- **Simple controls.** No scrubbing, full-screen button, speed menu (`selectSpeed(_:)` works, but the controller
  shows no menu), subtitles, or Picture in Picture button; the full-screen and interstitial delegate methods are
  never called.
- **Picture in Picture is the whole app.** The small window shows the app's own window with the video filling it,
  not a separate player: Android's window has no skip or play buttons of its own here, `isPictureInPictureSuspended`
  is always false, `requiresLinearPlayback` and `invalidatePlaybackState()` change nothing, and Android has no call
  that leaves Picture in Picture, so `stopPictureInPicture()` brings the activity to the front again. The video sits over UIKit the way `AVPlayerLayer`'s does, so the controls and
  `contentOverlayView` are under it, seen only where the video doesn't cover them (the bars around a letterboxed
  video). Taps still reach the controller's view.
- **Kept settings.** `preferredDisplayDynamicRange`, `pixelBufferAttributes`, `videoFrameAnalysisTypes` and
  `allowsVideoFrameAnalysis` are kept, and change nothing: Android's video view shows what the decoder gives it.
- **Unavailable on Android:** `toggleLookupAction` (Visual Look Up is an Apple service): using it is a compile error.
- **Route picking is Android's panel.** `AVRoutePickerView` draws a speaker button in `tintColor` and opens
  Android's volume panel (`android.settings.panel.action.VOLUME`), where the user switches outputs; the delegate's
  `routePickerViewWillBeginPresentingRoutes(_:)` comes before it opens and
  `routePickerViewDidEndPresentingRoutes(_:)` when the app is active again. `activeTintColor` and
  `prioritizesVideoDevices` are kept; the panel doesn't show AirPlay video devices.
- **Media selection values only.** `AVPlaybackUserInterfaceMediaSelectionOption` (with secure coding) and the
  `AVPlaybackUserInterfaceMediaSelectionControllable` protocol are there for custom interfaces; the controller's own
  controls show no subtitle or audio menu, and `mediaCharacteristicsForSupportedCustomMediaSelectionSchemes` is
  empty. `AVPlayerItem.externalMetadata` is kept on the item and isn't shown anywhere.
- **Not there yet:** `AVInputPickerInteraction`, `AVLegibleMediaOptionsMenuController`,
  `AVCaptureEventInteraction` and the capture event and device direction types, the sample buffer content source
  (they need AVFoundation types that aren't there yet), and Now Playing integration.

### Photos

The device's photo library through `MediaStore`:
- **Access:** `PHPhotoLibrary.authorizationStatus(for:)` and `requestAuthorization(for:handler:)`.
- **Fetching:** `PHAsset.fetchAssets(with:options:)`, `fetchAssets(withLocalIdentifiers:)` (local identifiers are
  `content://` URIs) and `fetchAssets(in:options:)`. Also `PHFetchResult`, and `PHFetchOptions` with predicates,
  sort descriptors and a fetch limit.
- **Changes:** change observers with `PHChange` and `PHFetchResultChangeDetails`, including
  `init(from:to:changedObjects:)`.
- **Images:** `PHImageManager.requestImage` sizes images to fit or fill the target, synchronously or not.
- **Adding:** `performChanges` with `PHAssetChangeRequest` and `PHAssetCreationRequest` adds photos and videos.
- **Albums:** `PHAssetCollection`. The folders photos are in (MediaStore's `BUCKET_ID`) are albums, newest first.
  The smart albums Android's library can answer are Recents (`smartAlbumUserLibrary`), Favorites, Recently Added
  (the last 30 days), Videos, Screenshots, Screen Recordings and Animated. `fetchAssetCollectionsContaining`,
  transient collections and `PHCollectionList.transientCollectionList` work too. `PHCollection.fetchTopLevelUserCollections`
  lists the albums.
- **Resources:** `PHAssetResource` is the item's file. `PHAssetResourceManager` hands over the original bytes
  (`requestData`, in 1 MB pieces) or writes them to a file (`writeData`, with a completion or `async`).
- **Editing input:** `requestContentEditingInput` copies the original to a temporary file (`fullSizeImageURL`) or
  gives the video as an `AVAsset`. `PHContentEditingOutput` gives the URLs to render to.
- **Location:** `PHAsset.location` is read from the photo's EXIF data, the original's when the app holds
  `ACCESS_MEDIA_LOCATION`.
- **Details:** `PHAsset` also has `addedDate`, `contentType`, `playbackStyle` and the rest of its properties.
  `PHPhotosError` has all its codes.

Add-only access is always authorized, as Android needs no permission to add.

**Threads:**

- Observers are called on a background queue, a quarter of a second after the library settles.
- Handlers and completions run on background queues as on iOS. Image results and content editing inputs come on
  the main thread.
- Fetches, `authorizationStatus` and `performChangesAndWait` work on any thread, the main thread and observers
  included: they read from and write to MediaStore on the calling thread.
- Change blocks run one at a time, and the requests a block makes are its own even while another thread makes
  requests.

`NSSortDescriptor(key:ascending:)` and `NSPredicate(format:)` (from UIKitFoundationShims, see [CoreData](#coredata))
read `PHAsset`'s property names (`creationDate`, `modificationDate`, `pixelWidth`, `pixelHeight`, `duration`,
`mediaType`, `isFavorite` and the rest).

**Limits:**

- **Adding only.** These aren't supported, and a change block that asks for them fails with
  `PHPhotosError.changeNotSupported`:
  - deleting assets;
  - changing their properties (favorite, hidden, dates, rating, caption, location, keywords);
  - saving or reverting an edit (`contentEditingOutput`, `revertAssetContentToOriginal`).
  On a creation request, the properties other than the resources aren't saved. `PHAssetCollectionChangeRequest`
  and `PHCollectionListChangeRequest` aren't there yet. `canPerform(_:)` is false.
- **`NSFastEnumeration` is a plain protocol.** The methods that take a collection of assets or collections, such as
  `PHAssetChangeRequest.deleteAssets(_:)`, take `any NSFastEnumeration` as on iOS: pass a `PHFetchResult` or an
  array `as NSArray`. Android's Foundation has no `NSFastEnumeration`, so UIKitFoundationShims declares one that
  `NSArray`, `NSSet`, `NSOrderedSet`, `NSDictionary` (its keys), `NSEnumerator`, `NSHashTable` and `PHFetchResult`
  conform to. It has no `countByEnumerating(with:objects:count:)`: a type of your own conforms by listing its
  objects in `_fastEnumerationObjects()`, and `for x in NSFastEnumerationIterator(collection)` walks one.
- **No user albums or folders.** `PHCollectionList` fetches are empty. Moments, bursts and the smart albums Android
  has nothing for (panoramas, portraits and so on) aren't listed, nor is the Live Photos album, as finding motion
  photos means reading every photo's file.
- **Not available on Android** (marked unavailable in the generated stubs, see
  [Photos.tsv](Tools/UIKitStubGen/Unavailable/Photos.tsv)):
  - background resource upload (`PHAssetResourceUploadJob` and the upload extension);
  - iCloud identifiers (`PHCloudIdentifier`, `cloudIdentifierMappings`, `exportedAssetID`);
  - the old Assets Library URLs.
- **Not there yet:**
  - editing Live Photos (`PHLivePhotoEditingContext` and its frames), saving one to the library (a creation request
    with a photo and a paired video resource fails), `PHLivePhoto`'s `Transferable` and `NSItemProviderReading`
    forms, and the Live Photos smart album;
  - persistent changes (`PHPersistentChange`, `fetchPersistentChanges`, `currentChangeToken`);
  - `PHPhotoLibrary.register(_:)` for a persistent-changes observer;
  - `PHReferenceImageInfo`;
  - `requestImageDataAndOrientation`.
- **Export sessions take the item's URI.** `requestExportSession(forVideo:options:exportPreset:resultHandler:)`
  makes an `AVAssetExportSession` over an `AVURLAsset` of the video's `content://` URI, on a background queue; the
  options' delivery mode, version and network access are ignored, and an image asset fails with
  `PHPhotosError.requestNotSupportedForAsset` in `PHImageErrorKey`. What the session can export is AVFoundation's
  (see [AVFoundation](#avfoundation)).
- **Sorting and filtering.**
  - Sort descriptors and format predicates know only `PHAsset`'s keys: another key reads as nil where iOS raises an
    exception, and the descriptor's `key` is nil.
  - Without sort descriptors, results are oldest first, as on iOS.
- **Whole listings.** A fetch by media type, or of an album, lists every image (or video) in MediaStore and parses
  it on the calling thread. Then it filters, sorts and limits the list. A change observer that compares a fetch
  result does the same on the observers' queue. On a library of tens of thousands of items that takes a noticeable
  time, so fetch off the main thread. Fetches by identifier look up only those items.
- **Waiting blocks.** `performChangesAndWait` writes the files to MediaStore on the calling thread. On the main
  thread that holds up the UI for as long as copying takes.
- **One image per request.**
  - `.opportunistic` delivers one final image, never a degraded one first.
  - `PHImageResultIsInCloudKey` is always false, and the progress handlers are never called.
  - `PHCachingImageManager`'s caching isn't there (caching calls do nothing).
  - `preferHDR` doesn't change the image.
- **One file per asset.** Android keeps one file per item: `assetResources(for:)` returns it, typed `.photo` or
  `.video`, and for a motion photo also a `.pairedVideo`, read out of the same file. There are no adjustment
  resources, and `adjustmentData` is always nil.
- **Live Photos are motion photos.** Android's motion photos (Google's Motion Photo and Micro Video XMP metadata,
  or a `MotionPhoto_Data` marker, with an MP4 appended to the JPEG or HEIC file) are Live Photos: `mediaSubtypes`
  has `.photoLive`, `playbackStyle` is `.livePhoto`, `requestLivePhoto` copies the video out to a temporary file
  next to the still decoded at the target size, and `PHContentEditingInput.livePhoto` is there. Finding out reads
  the first 256 KB of a JPEG or HEIC photo's file the first time `mediaSubtypes` or `playbackStyle` is asked on the
  calling thread (once per version of the item), so a predicate on them over the whole library reads every photo.
  `PHLivePhoto.request(withResourceFileURLs:…)` takes a photo and a video file, as on iOS, or a single motion photo.
  A `PHLivePhoto` archives the paths of its files. `setLivePhotoVideoPlaybackEnabled` is a property change, which
  fails the change block as the others do.
- **Changes are coarse.** `PHFetchResultChangeDetails` has removed, inserted and changed indexes, but no moves: an
  order change makes the details non-incremental. `changeDetails(for:)` on an object compares its MediaStore
  record.
- **Limited access.** Android 14's "selected photos" is reported as `.limited`. `presentLimitedLibraryPicker` asks
  for the permission again and returns no identifiers. There's no limited-library picker of its own.

### PhotosUI

`PHPickerViewController` over Android's photo picker (`ACTION_PICK_IMAGES`, or `ACTION_GET_CONTENT` where it's
missing), with `PHPickerConfiguration` (`selectionLimit`, `filter`, and `init(photoLibrary:)`, which gives each
result an `assetIdentifier` that `PHAsset.fetchAssets(withLocalIdentifiers:)` finds) and `PHPickerFilter`. Present
it; the delegate gets the results with the picker still presented, and dismisses it, as on iOS. Each result's
`itemProvider` holds a copy of the file in the app's temporary folder, and loads it as a `UIImage`, data or a file.
`PHPickerResult.requestThumbnailImageURL(preferredSize:resultHandler:)` writes a JPEG of an image result to the
temporary folder (PNG where the system has no encoder), at most 120 pixels on its longest side for `.small` and 360
for `.standard`, and fails with `CocoaError.featureUnsupported` for videos. `updatePicker(using:)` before the picker
appears changes what Android's picker is asked for (its selection limit).

The configuration has all of iOS's settings, with their types (`PHPickerMode`, `PHPickerCapabilities`,
`PHPickerMetadataOptions`, `PHPickerSearchText`, `PHPickerAspectRatio`, the button types, the `Update` values), and
compares and hashes by them. `PHPhotosUIError`, `PHPhotosUIErrorDomain`, the Objective-C forms of the configuration's
enums, `PHLivePhotoBadgeOptions` and `PHLivePhotoViewPlaybackStyle` are plain values.

`PHLivePhotoView` shows a Live Photo's still with the view's `contentMode` and plays its video through
AVFoundation's player (see [AVFoundation](#avfoundation)) while the `playbackGestureRecognizer` press is held, or
when `startPlayback(with:)` asks: `.full` plays it all with sound, `.hint` a second around the still, muted. The
delegate is asked whether it may begin and hears when it begins and ends; `livePhotoBadgeImage(options:)` draws a
ring badge.

**Limits:**

- **Filters are images or videos.** Live photos, screenshots, panoramas, the aspect ratio filters and the other kinds
  are photos to Android's picker; a filter is reduced to whether it allows any images and any videos. A filter that
  allows some images (`.all(of: [.images, .not(.screenshots)])`) offers all of them.
- **Kept settings.** Android's picker has its own title, prompt, buttons, search, grid and albums, so `title`,
  `prompt`, `searchText`, the button types, `aspectRatio`, `containerIdentifier`, `edgesWithoutContentMargins`,
  `mode`, `disabledCapabilities` and `minimumSelectionLimit` are kept on the configuration and change nothing; fewer
  items than the minimum may come back. Android's picker leaves the location out of what it hands over unless the app
  may read media locations (`ACCESS_MEDIA_LOCATION`), whatever `metadataOptions` says, and keeps the rest.
- **No in-picker changes.** Once Android's picker is open, `updatePicker`, `deselectAssets`, `moveAsset`, `zoomIn`,
  `zoomOut` and `scrollToInitialPosition` do nothing; preselected assets, ordered and continuous selection and the
  compact and inline modes aren't supported, and `pickerDidPerformPrimaryAction` and
  `pickerDidPerformSecondaryAction` are never called.
- **Copies.** Results are copies, made before the delegate hears; a large video takes time and space to copy.
- **Unavailable on Android:** the shared album controllers and their values (`PHSharedAlbumCreationViewController`,
  `PHSharedAlbumCustomizationViewController`, `PHSharedAlbumPostingViewController`), as iCloud Shared Albums are an
  Apple service, and `PHContentEditingController`, as Photos editing extensions are an iOS app extension point.
- **Live Photo view.** The video is an Android view over UIKit's drawing, so it isn't clipped by the view's
  superviews and `contentsRect` crops only the still. The delegate's `extraMinimumTouchDurationFor` is never asked.

### CoreData

An object graph and persistent store written in Swift, with iOS's API: `NSPersistentContainer` (which loads
`Name.xcdatamodeld` from the main bundle, or the main bundle's merged model), `NSManagedObjectModel` built in code
or read from an Xcode data model, entities with attributes, relationships (inverses kept in step, delete rules
nullify, cascade and deny), fetched properties, uniqueness constraints and fetch indexes, and
`NSManagedObjectContext` on a private or the main queue with `perform`, `performAndWait` and `async` `perform`,
insert, delete, `save` (validation, merge policies on uniqueness constraints, child contexts that save into their
parent), `rollback`, `reset`, `refresh`, `automaticallyMergesChangesFromParent`
and `mergeChanges(fromContextDidSave:)`, with iOS's notifications (`ObjectsDidChange`, `WillSave`, `DidSave`,
`DidSaveObjectIDs`). `NSFetchRequest` fetches objects, IDs, counts or dictionaries, with predicates, sort
descriptors, offset, limit and batch size, pending changes included; `NSBatchInsertRequest`,
`NSBatchUpdateRequest` and `NSBatchDeleteRequest` change the store directly; `NSFetchedResultsController` groups
results into sections and tells its delegate about inserts, deletes, moves and updates, as per-object calls or
a `CollectionDifference`. `NSPersistentStoreCoordinator` adds, removes, migrates (copies), replaces and destroys
stores. Object IDs have iOS's `x-coredata://` URIs.

Android's Foundation has no `NSPredicate(format:)` and no key-based `NSSortDescriptor`. UIKitFoundationShims adds
both ([NSPredicateFormat.swift](Sources/UIKitFoundationShims/NSPredicateFormat.swift)): the format is parsed
here, with comparisons, `BEGINSWITH`, `CONTAINS`, `LIKE`, `MATCHES`, `IN`, `BETWEEN`, the `[cd]` options,
`ANY`/`ALL`/`NONE`, `SUBQUERY`, key paths with `@count`, `@sum`, `@avg`, `@min` and `@max`, `%@` and `%K`
arguments and `$` variables, and values are read with `value(forKey:)`.

**Limits:**

- **No `@NSManaged`.** It compiles but doesn't link, as Android has no Objective-C runtime to write the accessors.
  Write them over `value(forKey:)` and `setValue(_:forKey:)` (`get { value(forKey: "title") as? String }`), which
  work the same on iOS. Subclasses that declare their own designated initializers must also declare
  `required init(_cdFetched:objectID:)`, which the context uses to make fetched objects.
- **A different file.** The SQLite and binary store types write a JSON file of AndroidKit's own, not SQLite: an
  iOS store file can't be opened, and every save writes the whole file (atomically). The store is kept in memory
  while it's open, so very large stores use a lot of memory. There's no faulting: fetched objects have all their
  values.
- **Models.** `.xcdatamodeld` and `.xcdatamodel` folders are read as XML (BundlePacker copies them); compiled
  `.momd` and `.mom` files can't be read. Without the hidden `.xccurrentversion`, the highest-numbered version is
  the current one. Models aren't stored with the file, so `cachedModelForPersistentStore` fails.
- **No value transformers, expressions kept but not evaluated.** Transformable attributes are kept with keyed
  archiving or as property lists; `valueTransformerName` is ignored. `NSExpressionDescription` and
  `NSDerivedAttributeDescription` can be built and copied, but their expressions are never evaluated (Android's
  Foundation `NSExpression` is opaque): a derived attribute is stored like a plain one, and expression values in
  batch updates aren't there. `NSFetchRequestExpressionType` is unavailable on Android.
- **Migration is in Swift, on the whole store.** A model that changes keeps the stored values whose names still
  match, without a mapping model (lightweight migration). `NSMappingModel.inferredMappingModel` matches entities
  and properties by name and `renamingIdentifier`; `NSMappingModel(contentsOf:)` and `init(from:...)` return nil, as
  compiled `.cdm` files can't be read. `NSMigrationManager.migrateStore` copies a store between models through the
  mapping's `NSEntityMigrationPolicy` (by class name, with `NSClassFromString`, so the policy class needs its
  module-qualified name), with `associations`, `migrationProgress` and `cancelMigrationWithError(_:)`.
  `NSStagedMigrationManager`, passed in the store options (`NSPersistentStoreStagedMigrationManagerOptionKey`), runs
  each `NSCustomMigrationStage`'s handlers from the stage whose model the store was saved with; lightweight stages
  do nothing beyond the name matching above, and model checksums are this module's own, not iOS's.
- **Persistent history is in the store file.** With `NSPersistentHistoryTrackingKey`, each save, batch request and
  merge records a transaction (author, context name, timestamp, inserts, updates with their changed properties,
  deletes with tombstones of the attributes marked `preservesValueInHistoryOnDeletion`), kept in the JSON file.
  `NSPersistentHistoryChangeRequest` fetches (after a date, token or transaction, with a fetch request on the
  `NSPersistentHistoryTransaction` and `NSPersistentHistoryChange` entity descriptions) and deletes history;
  a token from before deleted history throws `NSPersistentHistoryTokenExpiredError`. Save notifications carry
  `NSPersistentHistoryTokenKey`, and `NSPersistentHistoryTransaction.objectIDNotification()` merges into other
  contexts. The typed messages (`NSManagedObjectContext.DidSaveMessage` and the rest,
  `NSPersistentStoreCoordinator.StoresDidChangeMessage`, `RemoteChangeMessage`) convert to and from the
  notifications. `NSAtomicStore` and `NSIncrementalStore` aren't written yet (they trap).
- **Fetched results.** `NSFetchRequestResult` is `AnyObject`, as Swift protocols that aren't Objective-C's don't
  conform to themselves. The delegate's methods all have default implementations that do nothing.
- **Threads.** `async` `perform` waits for the context's queue on a thread of the cooperative pool. Contexts don't
  check that they're used on their queue. Changes aren't registered with the context's `undoManager`: `undo()`
  and `redo()` only call it.
- **Predicates.** `NSPredicate(format:)` takes `Any` arguments, as Android's Foundation can't pass arrays, dates or
  UUIDs as `CVarArg`; a format that doesn't parse stops the app, as iOS raises an exception.
  `willChangeValue(forKey:)` and `didChangeValue(forKey:)` do nothing (see [Key-value coding and
  observing](#key-value-coding-and-observing)).
- **iCloud.** `NSPersistentCloudKitContainer` works as a local container that never syncs. Its CloudKit API
  (events, schema initialization, `cloudKitContainerOptions`) and the ubiquitous-content store options are
  unavailable on Android, as it has no iCloud. Core Spotlight indexing (`NSCoreDataCoreSpotlightDelegate`) isn't
  written yet (it traps).


### Network

**Path monitoring.** `NWPathMonitor` (all three initializers, `pathUpdateHandler`, `cancelHandler`, `start(queue:)`,
`cancel()`, `currentPath`, `queue`, and its `AsyncSequence` of paths), `NWPath` (`status`, `unsatisfiedReason`,
`availableInterfaces`, `isExpensive`, `isConstrained`, `supportsIPv4`, `supportsIPv6`, `supportsDNS`,
`usesInterfaceType(_:)`, `localEndpoint`, `remoteEndpoint`, `gateways`, `linkQuality`) and `NWInterface` with its
`InterfaceType` and `RadioType`.

On Android, paths come from `ConnectivityManager`'s default network callback, which
[ConnectivityBridge.java](Android/java/com/soumyamahunt/androidkit/ConnectivityBridge.java) registers on the main
thread and AndroidJNIServices' [Connectivity.swift](Sources/AndroidJNIServices/Connectivity.swift) receives. The
app needs `<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />` in its manifest. A path is
satisfied when the default network has `NET_CAPABILITY_INTERNET` and isn't a captive portal. Its interfaces come from
the network's transports: Wi-Fi (and Wi-Fi Aware) as `.wifi`, cellular as `.cellular`, Ethernet as
`.wiredEthernet`, and VPN, Bluetooth and USB as `.other`. It's expensive when the network is metered (neither
`NOT_METERED` nor `TEMPORARILY_NOT_METERED`), and constrained when Data Saver restricts the app, Android's
counterpart of Low Data Mode. IPv4, IPv6 and DNS support come from the network's link properties. Each change
goes to the handler on the monitor's queue; a change that leaves the path the same isn't reported, and a new
default network is reported once Android has given its capabilities, not before. Monitors may be made and started
on any thread.

Without the services (`hasCode="false"`, no permission, `NDKPlatform.servicesFactory = nil`, or off Android), a
monitor reads the interfaces that are up from `getifaddrs` and names their type from the interface name (`wlan*`
Wi-Fi, `rmnet*` and `ccmni*` cellular, `eth*` wired). Tests can set `NetworkServices.connectivityOverride`
(UIKitPlatform) to a fake `ConnectivityService`.

**Connections and listeners.** `NWConnection` (to an `NWEndpoint` or a host and port; `start(queue:)`, `state` and
`stateUpdateHandler`, `send` with Data or any `DataProtocol` and both kinds of `SendCompletion`, `receive`,
`receiveMessage` and their `DispatchData` forms, `cancel()`, `forceCancel()`, `restart()`,
`cancelCurrentEndpoint()`, `batch(_:)`, `currentPath`, `pathUpdateHandler`, `maximumDatagramSize`,
`metadata(definition:)`, `ContentContext`, `requestEstablishmentReport(queue:completion:)` and
`startDataTransferReport()`) and `NWListener` (`init(using:on:)`, `newConnectionHandler`, `state`,
`stateUpdateHandler`, `port`, `newConnectionLimit`, `start(queue:)`, `cancel()`, and the `Service` value), over
POSIX sockets in [Sources/Network](Sources/Network): TCP, UDP (a listener hands over one connection per peer, as on
iOS) and Unix sockets. Android lets an app open internet sockets only with
`<uses-permission android:name="android.permission.INTERNET" />` in its manifest; without it they fail with `EACCES`. Names resolve with `getaddrinfo`, and each address is tried in turn. As on iOS, a
connection that's refused, has no network or whose name doesn't resolve goes to `.waiting` and tries again when the
default network changes or `restart()` is called; one that times out (`NWProtocolTCP.Options.connectionTimeout`) or
fails TLS goes to `.failed`. Sends made before `.ready` wait for it, completions run on the connection's queue, and
a started connection keeps itself until it's cancelled or fails. TCP's options set `TCP_NODELAY`, keepalive
(`SO_KEEPALIVE`, `TCP_KEEPCNT`, `TCP_KEEPIDLE`, `TCP_KEEPINTVL`), `TCP_MAXSEG` and `TCP_USER_TIMEOUT`; IP's the hop
limit, fragmentation and multicast loopback; the parameters' `requiredLocalEndpoint` and `allowLocalEndpointReuse`
bind the socket, `acceptLocalOnly` makes a listener refuse peers off the local network, and
`prohibitExpensivePaths`, `prohibitConstrainedPaths`, `requiredInterfaceType` and `prohibitedInterfaceTypes` make a
connection wait while the default network doesn't qualify. `NWProtocolTCP.Metadata` reads the socket's buffers
(`FIONREAD`, `TIOCOUTQ`) and sets `SO_MAX_PACING_RATE`.

**TLS** (`NWParameters.tls`, `init(tls:tcp:)`) goes through the platform: on Android
AndroidJNIServices' [TLSSockets.swift](Sources/AndroidJNIServices/TLSSockets.swift) connects a `java.net.Socket`
with the connection's timeout, wraps it with the default `SSLSocketFactory` (the system's trusted roots, the host as
SNI), runs the handshake and checks the host with the default `HostnameVerifier`. It uses framework classes only, so
it needs no Java helper. An untrusted or mismatched certificate fails the connection with `NWError.tls(-9807)`
(`errSSLXCertChainInvalid`), another handshake failure with `-9824`. Off Android there's no TLS: such connections fail
with `NWError.tls(-9810)`; tests can set `NetworkServices.tlsOverride` to a `TLSService` of their own.

**WebSocket.** `NWProtocolWebSocket` (`Options` with `autoReplyPing`, `maximumMessageSize`, `skipHandshake`,
`setAdditionalHeaders(_:)`, `setSubprotocols(_:)` and `setClientRequestHandler(_:handler:)`; `Metadata` with
`opcode`, `closeCode`, `setPongHandler(_:handler:)`, `selectedSubprotocol` and `additionalServerHeaders`;
`Opcode`, `CloseCode`, `Response`) in a TCP or TLS stack: Network runs RFC 6455's opening handshake (a client
connects to a `.url` endpoint such as `ws://` or `wss://`, or a host and port with path `/`; a listener answers each
client, asking the request handler if there is one), and frames, masks and reassembles messages itself. A message's
`ContentContext` carries its opcode as metadata; pings are answered when `autoReplyPing` says so, and a pong
completes the ping's pong handler.

**Values.** `NWEndpoint` (all its cases, `Host`, `Port` with the well-known ports and service names, `interface`,
`init(copying:newPort:)`), `IPv4Address` and `IPv6Address` (parsing with an optional `%interface`, the well-known
addresses, loopback, link-local, multicast and its scope, unique local, 6to4, IPv4-mapped and `asIPv4`), `NWError`
(its POSIX, DNS, TLS and Wi-Fi Aware cases, `CustomNSError`), `NWTXTRecord` (DNS-SD's wire form both ways,
entries, the dictionary views, case-insensitive keys, `Collection`), `NWParameters` (every setting, the builder
methods and `NWParametersProvider`, `copy()`, `defaultProtocolStack`), `NWProtocolDefinition` and the protocols'
options and metadata (`NWProtocolTCP`, `NWProtocolUDP`, `NWProtocolIP`, `NWProtocolTLS`, `NWProtocolWebSocket`).
`DNSServiceErrorType` is `Int32`, and `import Network` brings Dispatch and Security, as on iOS.

**Framers.** `NWProtocolFramer` (`Definition(implementation:)`, `Options` and `Message` with their values,
`Instance` with `parseInput`, `deliverInput`, `deliverInputNoCopy`, `passThroughInput`, `parseOutput`,
`writeOutput`, `writeOutputNoCopy`, `passThroughOutput`, `markReady`, `markFailed`, `scheduleWakeup`, `async`)
and `NWProtocolFramerImplementation`: framer options in the stack's application protocols run the app's framer
over the TCP, TLS, UDP or WebSocket channel below it, on connections and on a listener's. Each instance has a serial
queue of its own, on which every handler runs; the connection becomes ready once every framer is, and a framer that
fails fails the connection. Messages go up whole with their `NWProtocolFramer.Message` as metadata (a receive
smaller than the message gets it in parts), and a send's message is the one in its context's metadata.

**Connection groups.** `NWConnectionGroup` with `NWMulticastGroup` (IPv4 and IPv6 groups, a source filter,
`disableUnicast`): one UDP socket bound to the groups' port (`SO_REUSEADDR`, `SO_REUSEPORT`) that joins each group
(`MCAST_JOIN_GROUP`, or `MCAST_JOIN_SOURCE_GROUP` with a source), `setReceiveHandler` with the sender and receiver
of each message, `send(content:to:message:completion:)` to the groups or to one endpoint, `reply`,
`extract(connectionTo:using:)` and `reinsert`, `NWConnection(message:)` and `NWConnection(from:to:using:)`.

**Privacy contexts and proxies.** `NWParameters.PrivacyContext` (`default`, `init(description:)`,
`requireEncryptedNameResolution`, `proxyConfigurations`, `flushCache()`, `disableLogging()`) and
`setPrivacyContext(_:)`; `ProxyConfiguration` (SOCKSv5, with a user name and password, and HTTP CONNECT, with
Basic authentication; `allowFailover`, `matchDomains`, `excludedDomains`, `applyCredential`): a plain TCP
connection whose privacy context has a proxy for its host is tunnelled through it, and `preferNoProxies` makes it
go direct.

**The structured API.** `NetworkConnection` and `NetworkChannel` (sends and receives as async calls: `send`,
`sendIdempotent`, `receive(atLeast:atMost:)`, `receive(exactly:)`, `receive(as:)` for big-endian integers,
`receive()` and `messages` for message protocols, `state`, `onStateUpdate`, `onPathUpdate`, `onViabilityUpdate`,
`onBetterPathUpdate`, `establishmentReport()`, `dataTransferReport()`, `tryNextEndpoint()`), `NetworkListener`
(`run(_:)`, which runs a task per connection, `port`, `newConnectionLimit`, `onStateUpdate`),
`withNetworkConnection`, the protocol values `IP`, `TCP`, `UDP`, `TLS`, `WebSocket` (with `ping`, `pong`, `close`,
`startSend` and `startReceive`), `TLV`, `Framer` (with `FramerProtocol`) and `Coder` (with `NetworkJSONCoder`,
`NetworkPropertyListCoder` and `NetworkCoder`), `ProtocolStackBuilder`, `ProtocolMetadataBuilder`,
`NWParametersBuilder` and `UnexpectedEndpointType`. A stack becomes `NWParameters` (`TLS { TCP { IP() } }`), and
the connection is an `NWConnection` underneath; it starts at its first send or receive, and is cancelled when it's
released (or, for `withNetworkConnection` and a listener's connections, when the handler returns).

**The nw_* C API** is a layer over the Swift types: each `nw_*_t` object wraps the Swift value it stands for, and
the functions for connections, listeners, groups, parameters and the protocol stack, protocol options and metadata
(TCP, UDP, IP, TLS, WebSocket and its requests and responses), endpoints, interfaces, paths and path monitors,
content contexts, errors, establishment and data transfer reports, framers, multicast group descriptors, privacy
contexts, resolver configurations and proxy configurations call into it. The constants (`nw_connection_state_ready`
and the others), `_nw_content_context_default_message` and the other C macros' values
(`NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT`, `NW_PARAMETERS_DISABLE_PROTOCOL`, `NW_DEFAULT_PRIVACY_CONTEXT`, …) have
iOS's values. Passing an object of the wrong kind traps, as it does on iOS. `dispatch_data_t` is `DispatchData`.

**Bonjour.** `NWBrowser` (`.bonjour` and `.bonjourWithTXTRecord` descriptors, `start(queue:)`, `cancel()`, `state`
and `stateUpdateHandler`, `browseResults` and `browseResultsChangedHandler` with each change, `Result` with its
endpoint and `Metadata`, `Result.Change` and its flags), advertising a listener (`NWListener(service:using:)`,
`service`, `serviceRegistrationUpdateHandler`) and connecting to a browsed `.service` endpoint, on Android's
`NsdManager` through
[ServiceDiscoveryBridge.java](Android/java/com/soumyamahunt/androidkit/ServiceDiscoveryBridge.java) and
AndroidJNIServices' [ServiceDiscovery.swift](Sources/AndroidJNIServices/ServiceDiscovery.swift). A browser reports
`.ready` once discovery has started; with TXT records, each service found is resolved first and its result carries
`.bonjour(record)`, which the endpoint's `txtRecord` then returns too. A listener with a service registers it on its
port once it's ready (without a name, Android's device name) and reports `.add` with the name it got, then
`.remove` when it's cancelled; its TXT record is sent with the service. A connection to a `.service` endpoint
resolves it to an address and port first (for up to 10 seconds), and waits like a name that doesn't resolve when it
can't. The app needs `<uses-permission android:name="android.permission.INTERNET" />`. Tests can set
`NetworkServices.serviceDiscoveryOverride` (UIKitPlatform) to a fake `ServiceDiscoveryService`. The C API has the
same over `NWBrowser` and `NWListener`: `nw_browse_descriptor_*`, `nw_browser_*` (the results handler is called
once per change, with an empty result on the missing side of an addition or removal, which
`nw_browse_result_get_changes` reads as iOS does), `nw_browse_result_*`, `nw_advertise_descriptor_*` with
`nw_listener_set_advertise_descriptor` and `nw_listener_set_advertised_endpoint_changed_handler`, the Bonjour
endpoint calls, and `nw_txt_record_*` (dictionaries and wire bytes, over `NWTXTRecord`).

**Limits:**

- **Unavailable on Android** (a compile error naming the reason): QUIC (`NWProtocolQUIC`, `NWParameters(quic:)`,
  `quic(alpn:)`, `quicDatagram(alpn:)` and the newer `QUIC`, `QUICStream` and `QUICDatagram`), as Android gives apps
  no QUIC transport (and there's no QUIC written in Swift to build one on); DTLS (`NWParameters.dtls` and `DTLS`), as Android's TLS has none (`init(dtls:udp:)` with options
  makes connections that fail with `NWError.tls`); and the Ethernet channel's types, as apps can't send raw frames.
- **Also unavailable:** `NWMultiplexGroup` and `nw_group_descriptor_create_multiplex` (multiplex groups are QUIC's),
  privacy relays (`ProxyConfiguration.RelayHop`, `init(relayHops:)`, the Oblivious HTTP relay and their nw_*
  functions), as Android has no relay service, and application services (`NWParameters.applicationService`,
  `NWListener(applicationService:using:)`, `nw_parameters_create_application_service`), as Android has none.
- **Not here yet** (they trap): `NetworkBrowser` and the structured API's Bonjour pieces (`NetworkListener.service`
  and `onServiceRegistrationUpdate`), `NWProtocolTLS.Options.securityProtocolOptions` and the `sec_protocol_*` side
  of the C API (Network doesn't hand out or apply Security's `sec_protocol_options_t`), and `TLS`'s
  `certificateValidator`, `cipherSuites`, `cipherSuiteGroups` and `localIdentity`.
- **Bonjour is `NsdManager`'s.** Only the `local.` domain is browsed and advertised, whatever the descriptor says,
  and results have no interfaces (Android doesn't say which interface saw a service). TXT values are advertised as
  UTF-8 text (`NsdServiceInfo` takes strings), so binary values that aren't UTF-8 change on the way; keys alone and
  empty values go as they are. Android renames a service whose name is taken whatever `noAutoRename` says, resolves
  one service at a time, and gives the TXT record only when a service is resolved, so a `.bonjour` browse's results
  carry no metadata. A TXT record that changes after a service was found isn't seen until it's found again. A
  browser for an `.applicationService` (Wi-Fi Aware), and one made with
  `nw_browse_descriptor_create_application_service`, fails with `kDNSServiceErr_Unsupported`;
  `nw_advertise_descriptor_create_application_service` is unavailable, as `NWListener.Service(applicationService:)` is; without the services
  (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`, or off Android) browsers, advertised listeners and
  `.service` connections fail with `kDNSServiceErr_ServiceNotRunning` (-65563).
- **Framers:** `prependApplicationProtocol` and `prependApplicationProtocolIgnoringReady` throw
  `NWError.posix(.EOPNOTSUPP)` (`nw_framer_prepend_application_protocol` returns false): a framer can't add a
  protocol above itself. A framer goes above WebSocket, not below it. `stop` that returns false gets a second to
  call `markFailed(error: nil)` before the framer is cleaned up.
- **Connection groups:** the group's socket gets everything sent to its port, so two groups on one port share what
  they receive (as `SO_REUSEPORT` sockets do). An app on Wi-Fi may need a `WifiManager.MulticastLock` (Java, with
  the `CHANGE_WIFI_MULTICAST_STATE` permission) to receive multicast at all; AndroidKit doesn't take one.
  `NWListener.newConnectionGroupHandler` is kept but never called (only QUIC listeners make groups), and
  `nw_listener_create_with_connection` returns nil.
- **Privacy contexts:** connections resolve names with the system's resolver (Android's Private DNS decides whether
  that's encrypted), whatever `requireEncryptedNameResolution` says, and `flushCache()` does nothing (Android keeps
  the cache).
- **Proxies carry plain TCP only** (and WebSocket over it): TLS connections are made in Java and UDP has no tunnel,
  so they go direct, as does an HTTP CONNECT proxy with `tlsOptions` (Android can't put TLS under the tunnel). The
  first proxy whose domain rules cover the host is used (an address matches only when there are no match domains);
  when it fails, the connection goes direct if `allowFailover` says so and fails otherwise. The connection's
  endpoints and establishment report are the proxy's (`usedProxy` stays false), and Android's own proxy setting
  isn't read.
- **The structured API's own framing:** `TLV` puts a 4-byte big-endian type and a 4-byte big-endian length before
  each message (other sizes with `init(type:length:_:)`), and `Coder` over a stream a 4-byte big-endian length
  before each encoded value (over UDP each value is a datagram). `WebSocket`'s `startSend` gathers the parts and
  sends one message, and `startReceive` reads the whole message and gives it in parts. A stream's `receive` at the
  end of the stream returns what's left, perhaps nothing, with `endOfStream` set; a message protocol's `receive`
  throws `NWError.posix(.ENODATA)` once the peer has ended, where `messages` ends. A `Connectable` that isn't an
  endpoint AndroidKit knows makes a connection that fails with `NWError.posix(.EAFNOSUPPORT)`. Handlers
  (`onStateUpdate` and the others) run one at a time, in order, on a task of their own.
- **C API:** the radio type in data transfer reports is `nw_interface_radio_type_unknown`, and C strings a `get`
  function returns live as long as the object.
- **TLS has the platform's defaults:** no ALPN, client certificates, pinning or custom verification (they go
  through `sec_protocol_options_t`; `TLS`'s `applicationProtocols`, `version`, `peerAuthentication`,
  `ticketsEnabled` and `earlyDataEnabled` are kept, not applied), and a listener can't serve TLS (it has no identity): `NWListener(using: .tls)`
  throws `NWError.posix(.EINVAL)`. TLS connections resolve and connect in Java, so the interface rules and
  `requiredLocalEndpoint` don't apply to them, and they can't half-close: a final message is sent when they close.
- **Interfaces:** `requiredInterface` isn't applied (binding a socket to an interface needs Android's `Network`
  object), and a connection's path doesn't change once it's ready, so `viabilityUpdateHandler` and
  `betterPathUpdateHandler` are never called. `NWPath.gateways` is empty (Android hides the routing table),
  `linkQuality` is `.unknown`, `isUltraConstrained` false, and `radioType` in reports nil.
- **Kept but not applied:** `serviceClass`, `multipathServiceType` (no Multipath TCP for apps), `allowFastOpen`,
  `expiredDNSBehavior`, `requiresDNSSECValidation`, `includePeerToPeer`, `attribution`, and the TCP options Linux lacks (`noPush`, `noOptions`, `persistTimeout`,
  `retransmitFinDrop`, `disableAckStretching`, `enableFastOpen`, `disableECN`).
- **Reports** count what the app sent and received; RTTs, retransmissions and DNS details are 0 or `.unknown`, and an
  establishment report has one resolution and a handshake entry per protocol.
- **The default network only.** The path describes the network Android routes the app's traffic over. A VPN's
  underlying Wi-Fi or cellular network shows only where Android lists it among the VPN's transports, and
  `availableInterfaces` has one entry per transport, the first named after the network's interface.
- **`unsatisfiedReason`** is always `.notAvailable`, and `.requiresConnection` is never reported: Android doesn't
  tell the app it was denied a network.
- **Without the services there are no changes,** no cost or Data Saver information, and the type is guessed from
  the interface's name. A monitor's first path then comes from `getifaddrs` too, as does `currentPath` until the
  connectivity service has reported once (soon after the services start). Interface `index` is 0 on a monitor's
  paths.
- **`CFNetworkCopySystemProxySettings` knows no system proxy on Android.** It returns the dictionary iOS code reads
  (`takeRetainedValue() as? [String: Any]`), with `HTTPEnable` and `HTTPSEnable` 0 unless the `http_proxy` or
  `https_proxy` environment variables name one (Linux), and under `__SCOPED__` an entry for each interface that's up
  (`wlan0`, `rmnet0`, `tun0` for a VPN), read with `getifaddrs`. It's `Unmanaged<NSDictionary>`, not
  `Unmanaged<CFDictionary>`, and the `__SCOPED__` value and its entries are Swift dictionaries. Android's per-network HTTP proxy (Java's `ProxySelector`) isn't read.
- **The module is named `Network`, which other packages test with `#if canImport(Network)`.** SwiftPM puts every
  module of a build in one folder, so in a build that includes this product, packages such as
  swift-nio-transport-services and async-http-client (its NIOTransportServices code), and with them anything built on
  them (grpc-swift's NIOTS transport, for one), see `canImport(Network)` true on Android and compile their
  `NWConnection`, `NWParameters` and `NWProtocolTLS` code against a module that has only part of what they use
  (`sec_protocol_options_t` and the `sec_protocol_*` functions). That fails, and since it depends on build
  order, it may fail only some of the time. Don't depend on the `Network` product in a package graph that has them;
  their other transports (NIOPosix) don't need it.
- **Each `for await` over a monitor uses a monitor of its own,** with the same interface types, started for the
  iteration and cancelled when it ends: iterating doesn't start the monitor, replace its `pathUpdateHandler` or
  cancel it.

### CoreTelephony

`CTTelephonyNetworkInfo` (`serviceSubscriberCellularProviders`, `serviceCurrentRadioAccessTechnology`,
`dataServiceIdentifier`, `delegate`, the update notifier, and the deprecated single-SIM properties) and `CTCarrier`
(`carrierName`, `mobileCountryCode`, `mobileNetworkCode`, `isoCountryCode`, `allowsVOIP`), from `TelephonyManager`
through the same services as Network: `getSimOperatorName`, `getSimOperator` and `getSimCountryIso` while the SIM is
ready, and `getDataNetworkType` mapped to the `CTRadioAccessTechnology…` constants. Both are read again whenever the
default network changes: a new technology posts `CTServiceRadioAccessTechnologyDidChange` with the service's
identifier (and the typed `RadioAccessTechnologyDidChangeMessage` once an app has named
`.radioAccessTechnologyDidChange`), and a new carrier calls `serviceSubscriberCellularProvidersDidUpdateNotifier` on
the main queue.

Also: `CTSubscriberInfo.subscribers()` and `CTSubscriber` (`identifier`, `isSIMInserted` from the SIM's state),
`CTCellularData` (`restrictedState` and its notifier, from Data Saver: `restricted` while it restricts the app's
data, `RESTRICT_BACKGROUND_STATUS_ENABLED`), `CTCellularPlanProvisioning.supportsEmbeddedSIM` and
`supportsCellularPlan()` (`EuiccManager.isEnabled()`), the plan values (`CTCellularPlanProvisioningRequest` and
`CTCellularPlanProperties` with secure coding, `CTCellularPlanCapability`, `CTCellularPlanProvisioningAddPlanResult`),
the plan status and Quick Switch enums, `CTError` with the `kCTErrorDomain…` constants, and `CTCallCenter`
(`callEventHandler`, `currentCalls`) with `CTCall` (`callID`, `callState`, one of the `CTCallState…` strings). The
calls come from `TelephonyManager`'s call state, through
[CallStateBridge.java](Android/java/com/soumyamahunt/androidkit/CallStateBridge.java): a
`TelephonyCallback.CallStateListener` on Android 12 and later, a `PhoneStateListener` before. Events go to the
handler on a global queue, as on iOS. Tests can set `NetworkServices.callStateOverride` (UIKitPlatform) to a fake
`CallStateService`.

**Limits:**

- **One SIM.** The dictionaries have one entry, for the default data SIM, under the identifier iOS gives the first,
  and `subscribers()` has one subscriber. A locked SIM reads as not inserted. The data service never changes, so
  the delegate's `dataServiceIdentifierDidChange(_:)` isn't called.
- **The radio technology needs `READ_PHONE_STATE`.** It's only read when the app has been granted it; otherwise
  `serviceCurrentRadioAccessTechnology` is nil. 5G non-standalone reads as LTE.
- **Changes are seen with network changes.** Android tells apps when the network changes, not the radio, so a
  technology change within one network (LTE to 5G on the same connection) shows only at the next network change.
- **Values are read on the main thread.** Off it, the values last read there are returned (nil until the services
  have started). `supportsEmbeddedSIM` is false until it's been read once on the main thread.
- **No carrier tokens.** `CTSubscriber.carrierToken` is nil and `refreshCarrierToken()` returns false: carrier tokens
  come with Apple's carrier entitlement.
- **Cellular data means Data Saver.** Android has no per-app cellular switch apps can read; `CTCellularData` is
  `restrictedStateUnknown` until the system has reported the network, or without `ACCESS_NETWORK_STATE`.
- **Unavailable on Android** (a use doesn't compile): `CTCellularPlanStatus` (cellular plan status tokens are an
  Apple carrier service) and `CTQuickSwitchManager` (moving a phone number between Apple devices).
- **Calls are made up from the phone's state.** Android tells apps whether the phone is idle, ringing or off the
  hook, not about each call, so: a ring is a new call (`CTCallStateIncoming`), answering it makes it
  `CTCallStateConnected`, going off the hook from idle is an outgoing call reported `CTCallStateDialing` and at once
  `CTCallStateConnected` (Android doesn't say when the other side answers), and going idle disconnects every call.
  A second call that rings during one is a new incoming call, but when one of two calls ends nothing is reported
  until both have. Call identifiers are made up and last for the call. A call going on when the center is made is in
  `currentCalls` without an event. VoIP calls (`ConnectionService` apps) show only when they use the phone's call
  state.
- **Calls need `READ_PHONE_STATE` on Android 12 and later.** The app declares it and asks for it (iOS asks nothing);
  without it there are no calls or events. Before Android 12 no permission is needed. Without the services
  (`hasCode="false"`, `NDKPlatform.servicesFactory = nil`, or off Android) there are none either.
- **Network slices are Android 13's prioritized networks.** `CTSlicingManager` asks `ConnectivityManager` for a
  cellular network with `NET_CAPABILITY_PRIORITIZE_LATENCY` (gaming, communication, mission critical) or
  `NET_CAPABILITY_PRIORITIZE_BANDWIDTH` (streaming), through
  [NetworkSlicingBridge.java](Android/java/com/soumyamahunt/androidkit/NetworkSlicingBridge.java), and binds the
  process to it (`bindProcessToNetwork`) until `disableSlicing()`. On Android 14 and later a latency slice the carrier
  sells as a premium capability is bought first, with the carrier's prompt. The app declares
  `CHANGE_NETWORK_STATE`, and on Android 14 and later the capabilities it uses
  (`android.net.PROPERTY_SELF_CERTIFIED_NETWORK_CAPABILITIES`) and `READ_BASIC_PHONE_STATE` for the purchase. Android
  says little about what the carrier offers: `availableSliceAppCategories` lists the categories of the default
  network's slice, of the slice the app holds and, on Android 14 and later, of the latency slice it can buy; a slice
  the carrier provides only on request isn't listed. The slice's `trafficClass` is nil. Activating throws in
  `NSPOSIXErrorDomain`: `ENETUNREACH` when the carrier gives no network within 10 seconds, `EPERM` when the app may
  not ask for it, `ECANCELED` when the purchase is declined. Below Android 13, or without the services, there are no
  categories and activating throws `ENOTSUP`. Tests can set `NetworkServices.slicingOverride` (UIKitPlatform).
- **Not provided yet:** adding and updating plans (`CTCellularPlanProvisioning.addPlan`, `update`; Android lets
  carrier apps download profiles through `EuiccManager`).

### DeviceCheck

`DCDevice` (`current`, `isSupported`, `generateToken`), `DCAppAttestService` (`shared`, `isSupported`,
`generateKey`, `attestKey(_:clientDataHash:)`, `generateAssertion(_:clientDataHash:)`), each with its completion
handler and `async` forms, `DCError` with its codes and `DCErrorDomain`. An `NSError` in `DCErrorDomain` casts to
`DCError` (`as? DCError`, `catch let error as DCError`), as it does on iOS.

Android has no DeviceCheck. The answers come from providers: set `DCDevice.provider` to a `DeviceCheckProvider` and
`DCAppAttestService.provider` to an `AppAttestProvider`, for example backed by the Play Integrity API. By default
(`UnsupportedDeviceCheckProvider`) `isSupported` is false and every call throws `DCError.featureUnsupported`.

**Limits:**

- **No built-in attestation.** There's no Play Integrity backend, so no default provider that works. The app adds
  `com.google.android.play:integrity:<version>` to `DEPENDENCIES` with `PACKAGING=gradle` (see
  [Packaging with Gradle](#packaging-with-gradle)) and sets providers that call it.
- **Different tokens.** A provider's tokens, attestations and assertions are whatever its service makes (Play
  Integrity's verdict tokens, for example), not Apple's: the app's server has to verify them with that service.
- **Completion handlers** run on a task's thread, not a particular queue.

### AppTrackingTransparency and AdSupport

`ATTrackingManager.trackingAuthorizationStatus`, `requestTrackingAuthorization(completionHandler:)` and its `async`
form, `requestTrackingAuthorization(preferExpandedInterface:additionalInformationAction:)` with a completion handler
or `async`, with `AuthorizationStatus`; `ASIdentifierManager.shared().advertisingIdentifier` and the deprecated
`isAdvertisingTrackingEnabled`.

Android has no App Tracking Transparency prompt, and its advertising ID comes from Google Play services. Both are
providers the app can set: `ATTrackingManager.provider` (a `TrackingAuthorizationProvider`) and
`ASIdentifierManager.provider` (an `AdvertisingIdentifierProvider`). The defaults keep the app from tracking:
the status is `.restricted` (the system doesn't let the app ask) and asking returns it at once without a prompt,
and the advertising identifier is all zeros, as on iOS when tracking isn't authorized.

**Limits:**

- **The expanded prompt is the provider's too.** A provider gets `preferExpandedInterface` and the "learn more"
  action, and decides whether to show more and when to call the action; by default it asks as the plain request does
  and never calls it.
- **The mapping is the provider's.** A provider backed by Play services' `AdvertisingIdClient` could report the
  user's "Delete advertising ID" or opt-out as `.denied` and otherwise `.authorized`, and give that ID; one backed
  by a consent dialog could ask. Android 13 and later also need the `com.google.android.gms.permission.AD_ID`
  permission for the ID. Neither provider is built in.
- **Completion handlers** run on a task's thread, not the main queue.

### MetricKit

Both APIs: the newer Swift one (`MetricManager` with its `metricReports` and `diagnosticReports` async sequences,
`MetricReport`, `DiagnosticReport`, the metric and diagnostic structs, `MetricGroup`, `Histogram`, the units,
`trackLaunchTask`) and the older classes (`MXMetricManager` with subscribers and past payloads, `MXMetricPayload`
with every metric class, `MXDiagnosticPayload` with crash, hang, CPU, disk-write and launch diagnostics,
`MXCallStackTree`, `MXMetaData`, `MXHistogram`, `MXAverage`, `extendLaunchMeasurement`, `makeLogHandle`).

What's reported comes from Android itself:

- **Diagnostics** come from the exit records Android keeps for the app (`ActivityManager`'s
  `getHistoricalProcessExitReasons`, through `UIKitPlatform`'s `AppExitServices`): a crash becomes a crash
  diagnostic (its description as the termination reason), a native crash one with its signal (`SIGSEGV` and `SIGBUS`
  as bad access), and an ANR a hang diagnostic. Each exit is reported once, at the next launch, as on iOS.
- **A daily metric report**, once at least 24 hours have passed since the last one (the first covers the 24 hours
  before it): CPU time and peak memory (`getrusage`), logical disk writes (`/proc/self/io`), the app's disk use
  (its files and binaries), foreground and background exit counts by reason from the exit records, and the extended
  launch tasks' durations. The app's version, the device model and the OS build come from `Bundle` and Android's
  system properties.
- **Launch tasks** (`trackLaunchTask`, `extendLaunchMeasurement`) are checked as on iOS: at most 16, with unique
  IDs, started within the launch window.

Reports are delivered to subscribers and the sequences when the app starts and then hourly, and the past ones are
replayed to new observers.

**Limits:**

- **Android 11 and later** for diagnostics and exit counts; on older versions, reports only have what the process
  measures itself.
- **No call stacks, signposts or states.** Diagnostics carry empty call stack trees (Android's tombstones and ANR
  traces aren't readable as frames), a hang's duration is Android's 5 s ANR threshold, `mxSignpost` and the signpost
  metrics aren't provided (the `os` module has no signpost types), and state-reporting domains are kept but never
  filled (`ReportedState.stableMetadata` needs a StateReporting module AndroidKit doesn't have).
- **Not measured:** GPU time, display luminance, cellular conditions, location activity, network transfer, launch
  and resume times, hitches and scroll times are reported as zero or empty.
- **Process-level numbers.** CPU, memory and disk writes are measured for the running process, not summed over the
  day's launches.

### LinkPresentation

`LPLinkMetadata` (`originalURL`, `url`, `title`, `iconProvider`, `imageProvider`, `videoProvider`,
`remoteVideoURL`, `NSCopying`), `LPMetadataProvider` (`startFetchingMetadata(for:)` with a URL or a request, with a
completion handler or `async`, `cancel()`, `timeout`, `shouldFetchSubresources`), `LPError` with `LPErrorDomain`,
and a minimal `LPLinkView` (in UIKit). Share sheet items can return metadata from
`activityViewControllerLinkMetadata(_:)`, which `UIActivityItemProvider` subclasses can override.

`LinkMetadata` is the same metadata as a value ([LinkMetadata.swift](Sources/LinkPresentation/LinkMetadata.swift)):
`url`, `originalURL`, `title` and `remoteVideo`, `init(url:)`, `init(fetching:timeout:includeSubresources:)` with a URL
or a request (the provider's fetch, so the same errors), `init(_:)` from an `LPLinkMetadata` (nil without a URL), and
`Codable`, which keeps the icon and image bytes. `LinkMetadata.Attachment` names the image, icon and video.

The provider loads the page with `URLSession` and reads its head: the title from `og:title`, `twitter:title` or
`<title>`; the image from `og:image` or `twitter:image`; the video URL from `og:video`; the icon from
`apple-touch-icon`, else `icon` (SVG last), else `/favicon.ico`. With `shouldFetchSubresources` (the default) it
downloads the icon and image and puts their bytes in item providers under their image type, which
`loadObject(ofClass: UIImage.self)` and `loadDataRepresentation(forTypeIdentifier:)` read. A URL that is itself an
image becomes the image. The page's charset comes from the response, else a `<meta charset>`, else UTF-8.

**Limits:**

- **A simple reader, no JavaScript.** Pages that build their head in script, or need cookies or a login, give
  what their HTML has. Only the first megabyte of a page is read, and only common named entities are decoded.
- **A provider fetches once:** a second fetch fails with `LPError.unknown` (iOS raises an exception). Only `http`,
  `https` and `file` URLs are fetched; others fail with `.metadataFetchNotAllowed`.
- **No video downloads:** `videoProvider` stays nil. No `NSSecureCoding` for `LPLinkMetadata`.
- **`LinkMetadata`'s media need CoreTransferable,** which AndroidKit doesn't have: `media(_:as:)`,
  `containsMedia(_:exportableAs:)`, `setMedia(_:for:)` and the `Transferable` conformance aren't provided. Encoding
  one made from an `LPLinkMetadata` reads its item providers then, waiting up to ten seconds for each.
- **`LPLinkView`** is a card with the image, icon, title and host that opens the URL when tapped, not iOS's
  layouts; it has no `UIContextMenuInteraction` or size classes of its own.

### DeclaredAgeRange

`AgeRangeService.shared.requestAgeRange(ageGates:_:_:in:)` with its `Response` (`.sharing(range:)`,
`.declinedSharing`), `AgeRange` (`lowerBound`, `upperBound`, `ageRangeDeclaration`, `activeParentalControls`),
`ParentalControls`, `AgeRangeDeclaration` (with `.confirmed` and the deprecated cases) and `Error` (`.invalidRequest`,
`.notAvailable`, `.invalidAccount`, `.declinedOnboarding`, `.network`). The age gates are checked (at least 1,
ascending) before the provider is asked. `isEligibleForAgeFeatures`, `requiredRegulatoryFeatures` (a set of
`RegulatoryFeature`) and `showSignificantUpdateAcknowledgment(in:updateDescription:)` ask the provider too. In
SwiftUI, the environment's `requestAgeRange` and `showSignificantUpdateAcknowledgment` actions do the same over the
app's foreground window scene (its key window's top view controller), and throw `.notAvailable` when there's none.

Android's counterpart is Google Play's Age Signals API, set as `AgeRangeService.provider` (an `AgeRangeProvider`).
The default throws `.notAvailable` for requests and acknowledgments, and answers that no age features apply
(`isEligibleForAgeFeatures` false, no required features); a provider written before these requirements gets the
same defaults.

**Limits:**

- **No built-in provider.** There's no Age Signals backend: the app adds Play's Age Signals library
  (`com.google.android.play:age-signals:<version>`) to `DEPENDENCIES` with `PACKAGING=gradle` (see
  [Packaging with Gradle](#packaging-with-gradle)) and sets an `AgeRangeProvider` that calls it. Gates closer than iOS's minimum spacing aren't rejected.
- **`ParentalControls`' raw values** are AndroidKit's own (1 and 2); iOS doesn't publish its values.

### Accessibility framework

`AccessibilityNotification.Announcement`, `.PageScrolled` (from a string, an `AttributedString` or an
`NSAttributedString`), `.ScreenChanged` and `.LayoutChanged` (with an optional element), and their `post()`. Each
goes through UIKit's `UIAccessibility.post(notification:argument:)` to TalkBack (see [Accessibility](#accessibility)
under UIKit): at once on the main thread, else on the main queue. `AXCustomContent` (label, value and importance)
and the `AXCustomContentProvider` protocol (with its optional `accessibilityCustomContentBlock`) hold custom
content, which SwiftUI's `accessibilityCustomContent` uses.

`AccessibilitySettings` reads the platform's accessibility service, as UIKit does, on any thread:
`animatedImagesEnabled` is off while "Remove animations" is on, and `isApplicationAccessibilityEnabled` is on while
an accessibility service (TalkBack, Switch Access, …) reads the app's elements. Their notifications are reposted from
UIKit's (reduce motion; screen reader, Switch Access and Select to Speak), also as the typed
`ApplicationAccessibilityEnabledDidChangeMessage`. `openSettings(for:)` starts Android's captions page for
`.captionStyles` and the accessibility page for `.assistiveTouch`, `.assistiveTouchDevices` and `.dwellControl`
(Android's Accessibility Menu and autoclick are there), through `startActivity` with the Settings action;
`canOpenSettings(for:)` asks the package manager. The deprecated `AXAnimatedImagesEnabled()` and
`AXPrefersHorizontalTextLayout()` and their notification names are here too.

Written in Swift: chart descriptors (`AXChart`, `AXChartDescriptor`, numeric and categorical axes, series and data
points), math expressions (`AXMathExpressionProvider` and every `AXMathExpression…` class, whose `description` reads
the expression on one line, e.g. `(x + 1) / 2`), `AXNameFromColor` (a short English name: "dark blue", "light
gray"), the accessibility attributes of `AttributedString` (`AttributeScopes.AccessibilityAttributes`:
`accessibilityHeadingLevel`, `accessibilitySpeechSpellsOutCharacters`, `accessibilityTextualContext`, …, and
`NSAttributedString.Key.AXSpeechAttributeSSML`), `AccessibilityTechnology` and `AccessibilityRequest`, and braille
translation (`AXBrailleTable`, `AXBrailleTranslator`, `AXBrailleTranslationResult`) with two tables: English
uncontracted Unified English Braille (`en-ueb-g1`: letters, capitals, numbers and common punctuation) and US 8-dot
computer braille (`en-us-comp8`), into Unicode braille cells and back, with each cell's source character.

**Limits:**

- **TalkBack reads none of the descriptors.** UIKit doesn't read `AXCustomContentProvider`, `AXChart` or
  `AXMathExpressionProvider`: TalkBack has no rotor for custom content, no audio graphs and no math navigation, so
  only SwiftUI speaks custom content (with the value or the hint) and an app gives a chart's `summary` or a formula's
  `description` as its label. An attributed announcement, label or value loses its attributes, so TalkBack doesn't
  follow the accessibility attributes either (spell out, pitch, SSML, …); they stay in the text.
- **Settings Android doesn't have** report what iOS reports with them off: `isAssistiveAccessEnabled`,
  `isReduceHighlightingEffectsEnabled`, `prefersActionSliderAlternative`, `prefersHorizontalTextLayout`,
  `prefersNonBlinkingTextInsertionIndicator` and `showBordersEnabled` are false, and their notifications are never
  posted. Personal Voice and adding audio to calls have no Settings page: `canOpenSettings` is false and
  `openSettings` throws.
- **No current request.** Android doesn't say which service asks for the app's elements, so
  `AccessibilityRequest.current` is always nil.
- **Braille** has only the two tables: no contracted braille and no other languages.
- **Unavailable on Android** ([Accessibility.tsv](Tools/UIKitStubGen/Unavailable/Accessibility.tsv)): braille maps
  (`AXBrailleMap`, `AXBrailleMapRenderer`), as Android has no API for tactile graphics on a braille display;
  feature override sessions (`AXFeatureOverrideSessionManager` and its session, options and errors), as apps can't
  turn TalkBack or magnification on or off; and `AXMFiHearingDevice`, as Made for iPhone hearing devices are Apple's.
- **Not provided:** `AXLiveAudioGraph` (playing a value as a tone).

## Releasing

AndroidKit is a library and has no store release. HelloUIKit is a debug-signed example and isn't
published. A release build for a device is `make apk CONFIG=release`. To publish an app built on it, sign
with your own keystore (`KEYSTORE=...`, which `package-apk.sh` and `package-gradle.sh` read; the passwords are
currently the debug key's) and set `TARGET_SDK` as the store requires.

Published apps must include the third-party notices. `package-apk.sh` puts
[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) in the APK's assets (so does `package-gradle.sh`); package it too
if you build the APK another way, and show it in the app, e.g. on an acknowledgements screen. The notices of
libraries in `DEPENDENCIES` aren't in it: they're the app's to add.

## Contributing

Issues and pull requests are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md) and the
[code of conduct](CODE_OF_CONDUCT.md). [CI](.github/workflows/main.yml) runs the Linux tests, the Android
build and the stub generator's tests on every pull request.

## Privacy

AndroidKit collects and sends no data, and HelloUIKit has no analytics, ads or accounts. HelloUIKit's
`INTERNET` permission is for its web view demo, and files it opens or saves stay on the device. Logs go
to the device's logcat only.

## Third-party code

This repo includes third-party code under its own licences, which the licence below doesn't cover:

- **FreeType 2.15.0**, under the FreeType License: [Sources/CFreeType/FTL.TXT](Sources/CFreeType/FTL.TXT)
  (see [LICENSE.TXT](Sources/CFreeType/LICENSE.TXT)). Portions of this software are copyright © The
  FreeType Project (https://freetype.org). All rights reserved.
- **HarfBuzz 15.2.0**, under the "Old MIT" licence: [Sources/CHarfBuzz/COPYING](Sources/CHarfBuzz/COPYING).
- **kiwi**, under the Modified BSD License: Auto Layout's solver,
  [Cassowary.swift](Sources/UIKit/Implemented/Layout/Cassowary.swift), is a Swift port of it and carries its notice.
- **material-color-utilities**, under the Apache License 2.0: the colors of `UITheme.material(seed:)`,
  [MaterialColorScheme.swift](Sources/UIKit/Implemented/Theme/MaterialColorScheme.swift), are made by a Swift port of
  part of it, which carries its notice.

Apps that use the `CryptoKit` or `CommonCrypto` product also contain [swift-crypto](https://github.com/apple/swift-crypto), under the
Apache License 2.0, and the BoringSSL code it vendors, under its own licences; they're package dependencies, not part
of this repo, and [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) doesn't list them yet, so add their notices
yourself. Apps also contain the Swift, ICU and libc++ runtime libraries. [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)
has the notices for everything in an APK.

## License

AndroidKit is available under the [Mozilla Public License 2.0](LICENSE). This applies to every file in this
repo except the third-party code listed above:

> This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL
> was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
