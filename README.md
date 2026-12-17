# AndroidKit

[![CI](https://github.com/SwiftyLab/AndroidKit/actions/workflows/main.yml/badge.svg)](https://github.com/SwiftyLab/AndroidKit/actions/workflows/main.yml)
[![Swift](https://img.shields.io/badge/Swift-6.4-orange)](https://www.swift.org)
[![Platform](https://img.shields.io/badge/Platform-Android_11+_arm64-3ddc84)](#requirements-and-installation)
[![License](https://img.shields.io/badge/License-MPL_2.0-blue)](LICENSE)

iOS APIs for Swift on Android. AndroidKit is the home for iOS-specific frameworks ported to Android; the
first is **UIKit**, with the parts of Core Animation and Core Graphics it needs. The rest of this README is
about that port.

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
Animation and UIKit do on iOS; only web views are Android's. Apps have Android's Material look by default, with the
device's colors, and can switch to iOS's or a look of their own (see [Themes](#themes)).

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

An Android app also needs a manifest, resources and a few Java classes in its APK. Use
[Examples/HelloUIKit](Examples/HelloUIKit) and [Scripts/package-apk.sh](Scripts/package-apk.sh) as the
template.

## What's here

The repo holds the Swift package (`Package.swift`, products `UIKit` and `UIKitThemes`) and an example app,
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

## Build and run

All builds run in a Docker container (`androidkit-builder:6.4.3`), because the package only builds for
Linux and Android. Its CoreGraphics and QuartzCore shims clash with Apple's, so it doesn't build on macOS.
Run `make` to list every task. The main ones:

| Target | What it does |
| --- | --- |
| `make builder` | Downloads the Swift 6.4.3 Android SDK into `Docker/cache/` (checksum-verified) and builds the container image. Run it once. |
| `make build` / `make build-android` | Builds the package for Linux / Android arm64 (`.build/linux`, `.build/android`). |
| `make test` | Runs the tests on Linux. Suites run in parallel, except that those that use UIKit's global state run one test at a time, inside [`SharedStateTests`](Tests/UIKitTests/SharedStateTests.swift) (put new UIKit suites there too). `FILTER=TextEngineTests` picks a suite or test. `SANITIZE=thread` runs them under ThreadSanitizer, built apart in `.build/thread` (see [Drawing off the main thread](#drawing-off-the-main-thread)). |
| `make example-android` | Builds HelloUIKit for Android without packaging it. |
| `make apk` | Builds HelloUIKit for Android and packages `build/HelloUIKit.apk`. `VALIDATION=1` adds the Vulkan validation layer (see [Rendering](#rendering)). `THEME=material` or `THEME_FILE=mytheme.json` picks the app's theme (see [Themes](#themes)). |
| `make emulator` | Starts the emulator `AVD` (default `Medium_Phone_API_36.1`) and waits for it to boot. |
| `make run` | Builds the APK, installs it on `DEVICE` (default `emulator-5554`) and launches it. `make install` stops after installing. |
| `make stop`, `make logs`, `make screenshot` | Quits the app, streams the `UIKit` and `SwiftRuntime` log tags plus crash output, or saves `build/screenshot.png`. |
| `make symbols`, `make stubs`, `make coverage` | Extracts the iOS and Android symbol graphs, regenerates the API stubs from them, and shows how much of UIKit is implemented (see [API surface](#api-surface)). |
| `make shaders` | Recompiles the Vulkan shaders in `Shaders/` (see [Rendering](#rendering)). |
| `make test-fonts` | Pulls Roboto and Noto Color Emoji from the device into `build/fonts` for the text and background drawing tests. Tests that need those fonts skip without them. |
| `make dock CMD="..."` | Runs any command in the build container. Without `CMD` it opens a shell there. |
| `make clean` / `make reset` | `clean` removes `.build`, `build/apk` and the APK. `reset` also removes the stub generator's build and the container image. |

Options: `CONFIG=debug|release` (default `debug`) applies to `build`, `build-android`, `example-android`, `apk`, `install` and `run`. Debug
builds still compile the CPU drawing code (`Rasterizer`, `Compositor`, `TextEngine`, `CoreGraphics`) with
`-O`, so a debug app draws about as fast as a release one: the Makefile runs the container with
`ANDROIDKIT_OPTIMIZE_DEBUG=1`, which makes [Package.swift](Package.swift) add `-O` to those targets through
`unsafeFlags`. Without that variable the manifest has no `unsafeFlags`, so the package also works as a remote
(URL) dependency, which SwiftPM refuses `unsafeFlags` in; such an app should build with `-c release` (or set
the variable while the package is a local one). Use `CONFIG=release` for everything else to run at full speed. `THEME` or `THEME_FILE`, not both,
applies to `apk`, `install` and `run`; leave both out for the default theme. `DEVICE`, `AVD`, `ANDROID_HOME` and `ANDROID_NDK` can be set on the command line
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

The Swift SDK is downloaded on the Mac rather than inside Docker, because containers behind a
TLS-inspecting proxy can't reach swift.org (see [Docker/Dockerfile](Docker/Dockerfile)).

## Project layout

| Path | What lives there |
| --- | --- |
| [Sources/UIKit](Sources/UIKit) | The `UIKit` module. `Implemented/` holds the hand-written types: views, controls, bars (`UIBarButtonItem`, `UIBarAppearance`, the navigation bar and toolbar) in `Implemented/Bars`, view controllers (navigation, containers, and presentation in `ViewControllers/Presentation`), app lifecycle and system services, graphics, text, Auto Layout in `Implemented/Layout`, tables, collection views and lists in `Implemented/Lists`, pickers, the calendar view and the search bar in `Implemented/Pickers`, property animators, dynamics and `UIUpdateLink` in `Implemented/Animation`, menus, context and edit menus, text selection handles, haptics and keyboard shortcuts in `Implemented/Interaction` (the keyboard focus system in `Interaction/Focus`), drag and drop in `Implemented/DragDrop`, TextKit 1 and 2 in `Implemented/Text/TextKit` and `TextKit2`, and documents, printing and PDF, photos, sharing and pasting, local notifications and `UIWebView` in `Implemented/Documents`, `Printing`, `Media`, `Sharing`, `Notifications` and `Web`. `Generated/` holds the stubs `make stubs` writes; never edit them. |
| [Sources/UIKitThemes](Sources/UIKitThemes) | The optional `UIKitThemes` module: themes after phone makers' looks (`Presets.swift`, with the source of each value) and `UITheme.matchingDevice` (see [Phone makers' looks](#phone-makers-looks)). |
| [Sources/QuartzCore](Sources/QuartzCore), [Sources/CoreGraphics](Sources/CoreGraphics) | Shims for the parts of Core Animation (layers, animations, presentation values, `CADisplayLink`) and Core Graphics (geometry, colors, paths, `CGContext`, images) that UIKit needs. |
| [Sources/UIKitFoundationShims](Sources/UIKitFoundationShims) | Foundation API that UIKit mentions but Android's Foundation lacks, e.g. `Selector`, `NSItemProvider` and `UndoManager`. |
| `Sources/CoreImage`, `CoreData`, `CoreLocation`, `CoreText`, `LinkPresentation`, `UniformTypeIdentifiers`, `UserNotifications`, `Symbols`, `DeveloperToolsSupport` | Placeholder modules, mostly generated: just the types UIKit's API mentions, so signatures compile. See `placeholderModules` in [Package.swift](Package.swift). `UTType` is hand-written ([UTType.swift](Sources/UniformTypeIdentifiers/UTType.swift)): the system types, conformance, filename extensions and MIME types. |
| [Sources/UIKitPlatform](Sources/UIKitPlatform) | The `Platform` protocol between UIKit and the OS (display, vsync, input, lifecycle, fonts, assets, image decoding, logging), the optional `PlatformServices` (insets, text input, pasteboard, accessibility; see [Services.swift](Sources/UIKitPlatform/Services.swift)) and `DocumentServicesProviding` (pickers, photos, printing, notifications, web views; see [DocumentServices.swift](Sources/UIKitPlatform/DocumentServices.swift)), plus `HeadlessPlatform` for tests. |
| [Sources/NDKPlatform](Sources/NDKPlatform), [Sources/CAndroidNDK](Sources/CAndroidNDK) | The Android implementation of the protocol. It covers NativeActivity glue, the main dispatch queue on the activity's `ALooper`, `AChoreographer` vsync, `AInputQueue` touches and keys, `AAssetManager`, `AImageDecoder`, `ASystemFontIterator` and logcat. |
| [Sources/AndroidJNIServices](Sources/AndroidJNIServices) | The services that need Android's Java APIs, called through JNI on the activity NativeActivity hands to native code (see [Java services through JNI](#java-services-through-jni)), and the Swift halves of the accessibility and text input bridges ([AccessibilityBridge.swift](Sources/AndroidJNIServices/AccessibilityBridge.swift), [TextInputBridge.swift](Sources/AndroidJNIServices/TextInputBridge.swift)). |
| [Sources/Compositor](Sources/Compositor) | Turns a frame's layer tree (render tree) into a draw list of quads, and renders that list on the CPU (`SoftwareRenderer`, the fallback and the test reference). |
| [Sources/VulkanRenderer](Sources/VulkanRenderer), [Shaders](Shaders), [Sources/CVulkan](Sources/CVulkan) | The Vulkan presenter Android renders with (see [Rendering](#rendering)). |
| [Sources/Rasterizer](Sources/Rasterizer) | A pure-Swift CPU rasterizer: anti-aliased path filling and stroking into premultiplied RGBA bitmaps. `CGContext` draws through it. |
| [Sources/TextEngine](Sources/TextEngine), [Sources/CFreeType](Sources/CFreeType), [Sources/CHarfBuzz](Sources/CHarfBuzz) | Text: font selection and fallback, shaping, line breaking and glyph rasterizing, on vendored FreeType and HarfBuzz. |
| [Tools/UIKitStubGen](Tools/UIKitStubGen) | The generator for UIKit's API surface. It's a separate package that runs on the Mac, so Android builds don't fetch swift-syntax. |
| [Tests](Tests) | `RasterizerTests`, `TextEngineTests`, `CompositorTests` (the `SoftwareRenderer` reference and shortcut tests), `UIKitTests` (run on Linux with `HeadlessPlatform`). |
| [Examples/HelloUIKit](Examples/HelloUIKit) | The example app: its own package depending on `../..`, one view controller per screen and demo in `Sources/HelloUIKit`, and its `Android/AndroidManifest.xml`. |
| [Android/res](Android/res) | Android resources every app gets: the `Theme.UIKit` activity theme (light and night). |
| [Android/java](Android/java) | Java every app gets: [AccessibilityBridge.java](Android/java/com/soumyamahunt/androidkit/AccessibilityBridge.java), the `AccessibilityNodeProvider` TalkBack reads UIKit's views through (see [Accessibility](#accessibility)), [TextInputBridge.java](Android/java/com/soumyamahunt/androidkit/TextInputBridge.java), the view whose `InputConnection` the input method edits UIKit's text through (see [Text input](#text-input)), [UIKitActivity.java](Android/java/com/soumyamahunt/androidkit/UIKitActivity.java), NativeActivity with `onNewIntent`, for URLs opened while the app runs, [TextServicesBridge.java](Android/java/com/soumyamahunt/androidkit/TextServicesBridge.java) for spell checking, and the helpers for [Documents, printing and notifications](#documents-printing-and-notifications): `DocumentsBridge`, `UIKitFileProvider`, `NotificationBridge`, `UIKitNotificationReceiver` and `WebViewBridge`. |
| [Scripts](Scripts) | `collect-libs.sh` gathers the app's `.so` files (runs in the container). `package-apk.sh` builds and signs the APK (runs on the Mac). `theme-asset.sh` checks `THEME` or `THEME_FILE` and writes the theme that `package-apk.sh` packages. `compile-shaders.sh` compiles the shaders. |
| [Docker](Docker) | The build container's `Dockerfile` and entry point. `cache/` (git-ignored) holds the SDK download and, after `make apk VALIDATION=1`, the Vulkan validation layer. [.dockerignore](Docker/.dockerignore) sends only the SDK bundle and the scripts to `docker build`. |

## How it works

### API surface

UIKit's whole public API exists, so unchanged code compiles, and no member traps for being unimplemented
(`make coverage` counts them). When a new SDK adds members, the generator writes them as **stubs** that stop the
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
`make stubs`. The generator's own tests run on the Mac with `swift test --package-path Tools/UIKitStubGen`.

**Implementing a type:**

1. Move it into a file under `Sources/UIKit/Implemented`, starting from its generated declaration.
2. Write the members you implement.
3. Add an empty `// MARK: @generated stubs begin <Type>` / `// MARK: @generated stubs end` region inside
   the class body (see `UILabel.swift`).
4. Run `make stubs`. The generator leaves out what you wrote, drops the type from `Generated/`, and puts
   the remaining stubs into your region, where subclasses can still override them. Hand-written structs
   and enums without a region get their stubs in an extension.
5. Run `make build test` and commit the regenerated files with your change.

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
fragment shader draws rounded rects, border rings, blurred shadows, textures and rounded clips, with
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
CPU; a 3D `m34` perspective is drawn projectively by both renderers.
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
has the blur materials' tints, and approximates `UIGlassEffect` as a light, saturated blur.
[UIDynamics.swift](Sources/UIKit/Implemented/Animation/UIDynamics.swift) is a small rigid-body solver
for `UIDynamicAnimator` and its behaviors, stepped from a display link. The HelloUIKit example has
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
yours), edits made to the storage show, attachments with a view provider get their view hosted in the line,
and links (and, in text that isn't editable, web links, email addresses and phone numbers found by a small
built-in detector) take `linkTextAttributes` and act on a tap through the delegate, opening with
`UIApplication.open` by default. `UITextView(usingTextLayoutManager: true)`, or a container whose
`textLayoutManager` you set up, puts the view on [TextKit 2](#textkit-2) instead, with the same editing,
links, attachments, find and formatting; asking such a view for its `layoutManager` moves it to TextKit 1 for
good, as on iOS.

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
constraint-based frames to apply. Optional priorities have a weight of `10^(priority/150)`, so 1000
means required. When required constraints conflict, the engine logs "Unable to simultaneously satisfy
constraints" once and breaks one of them. `UIStackView` builds its layout from constraints too.

Approximations and gaps:

- Baselines come from the font's ascender and descender, and other views use their bottom edge.
- `readableContentGuide` is at most 672 pt wide, centred in the layout margins.
- `isBaselineRelativeArrangement` is ignored. `alignmentRectInsets` moves a view's own frame off its
  alignment rect, but its subviews are still placed from its frame.
- Constraints to a scroll view's own edges place views in its content, as on iOS. Its `contentLayoutGuide`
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
on-screen self-sizing rows, so an empty `beginUpdates()` / `endUpdates()` resizes a changed cell. Header
and footer views are only kept for visible sections (views made to measure a height go back to their
queue), and touches on a pinned header never select the row or item under it. The row holding the first
responder isn't recycled while it's off screen (behind the keyboard, or after a rotation), so its text field
keeps editing. A content size category change re-measures self-sizing rows and items. A scroll view's content
offset is pulled back into range, without animating, when its range shrinks while it rests (a smaller content
size, a taller view after the keyboard hides or a rotation). Recycling cells holds back the end of a text
field's editing in them until the list's bookkeeping is done, so a delegate that reloads the list then is safe.

The collection view asks its layout for the elements in the visible rect. `UICollectionViewFlowLayout`
lays out lines in either direction with spacing, section insets, headers and footers (optionally pinned)
and `UICollectionViewDelegateFlowLayout` sizes. With `estimatedItemSize`, items start at the estimate (`itemSize`
for `automaticSize`) and are measured as they come on screen, keeping the first visible item in place; items
that only move in a batch update keep their measured size. Any `UICollectionViewLayout` subclass that implements
`prepare()`, `collectionViewContentSize` and `layoutAttributesForElements(in:)` works too.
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
them to turn a page). Split view controllers tile their columns when the window is wide and collapse onto
the primary column's navigation stack when it's compact, asking the delegate as iOS does: as there, one that
starts out collapsed shows its secondary column unless the delegate's
`splitViewController(_:topColumnForCollapsingToProposedTopColumn:)` returns `.primary`. In a right-to-left
layout the tab bar's items, the pages and the split view's columns run from the right.
`ContainersDemoViewController` in HelloUIKit shows them.

### Presenting view controllers

`present(_:animated:completion:)` and `dismiss(animated:completion:)` run through presentation controllers
([Implemented/ViewControllers/Presentation](Sources/UIKit/Implemented/ViewControllers/Presentation)), as on
iOS. `.automatic` is a page sheet: a card below the status bar with rounded top corners, the presenter scaled
back and dimmed behind it (sheets presented over sheets stack), dismissed by a swipe down. Over the black
behind the shrunken presenter the status bar's clock and icons turn light (`StatusBarService` in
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
- **Web views.** `UIWebView` places an Android `WebView` in a panel window over its frame, kept in step as it
  moves, and hidden while it's off screen or under a presented view controller. The delegate gets
  `shouldStartLoadWith`, start, finish and failure (as `NSURLError` codes). A touched web view has the key focus,
  and passes Back, the key and the gesture, on to the app rather than going back in the page's history.

The app's manifest needs the helpers' components and permissions, as the example's
[manifest](Examples/HelloUIKit/Android/AndroidManifest.xml) has them: the `UIKitFileProvider` provider with
the authority `<package>.uikit.files` and `grantUriPermissions`, the `UIKitNotificationReceiver` receiver,
`POST_NOTIFICATIONS`, and `INTERNET` for web views.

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
  the user hid it. The back gesture hides a showing keyboard instead of going back. Android 13 and later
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
  listed under Accessibility below.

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
  `registerForRemoteNotifications()` reports `didFailToRegisterForRemoteNotificationsWithError`.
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
  Changing a proxy restyles views the next time they enter a window. A new appearance property in UIKit needs
  a case in `_AppearanceSlot` and an `_appearanceDidSet` call in its setter; a default that UIKit sets on
  itself goes in `_withoutAppearanceTracking`.
- **Windows** stack by `windowLevel`, post their key and visibility notifications, and hand key status to
  the frontmost visible window when the key window hides. A presented sheet dims the tint of the views behind
  it (`tintAdjustmentMode`). Media keys reach the first responder's `remoteControlReceived(with:)` between
  `beginReceivingRemoteControlEvents()` and `endReceivingRemoteControlEvents()`.
- `setNeedsUpdateProperties()` and `updateProperties()` run before layout and re-run when an `@Observable`
  value they read changes; `@Invalidating` properties invalidate layout, display, constraints and the rest.
  Color and data assets (`UIColor(named:)`, `NSDataAsset`) are read from the bundle's asset catalog.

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
  the labels inside it. Unlike iOS, an image view also becomes an element once it has a label.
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
  checkmark; a cell holding controls or text input stays a container. A list cell's accessories are part of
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

### Themes

`UITheme` holds the values behind UIKit's semantic colors (`label`, `systemBackground`, `separator`, …), the default
tint and the text styles ([Implemented/Theme](Sources/UIKit/Implemented/Theme)), and Material's color roles
(`surfaceContainer`, `onPrimary`, …), and the sizes, shapes and colors of controls, bars, lists, alerts, menus, sheets
and pickers, and how they move. The built-in themes:

- **`.material`**, the default: Material 3's colors, text sizes, controls, bars, lists and overlays (see below). On Android 12 and later it takes the device's own colors (from
  the wallpaper) and follows them when they change; elsewhere it has Material's baseline colors.
- **`.iOS`**: the look of iOS. `UITheme.current = .iOS`, or `make apk THEME=iOS`, gives the whole app this look.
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
| `UIButton` with a configuration | `.filled()` and `.borderedProminent()` are filled buttons, `.plain()` and `.borderless()` text buttons, or outlined ones with a `background.strokeWidth`, and the others tonal. They're 40 points high by default (Material's Small), 32 for `.mini` and `.small` (XSmall) and 56 for `.large` (Medium). The round corners get smaller while pressed. `.destructive` buttons have the error colors. |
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
| `UINavigationBar` | A top app bar of 64 points. The title is at the leading side, unless the app sets `titleAlignment = .center` or a `titleView`. The back button is an arrow without the previous title, which screen readers still read; a `backButtonTitle`, `backBarButtonItem` title or back indicator image that the app sets shows. Icons are 24 points in touch targets of 48. Instead of a blur and a line, the bar turns from clear to surfaceContainer when content scrolls under it. |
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
| `controls` | By the names in `UITheme.Controls` (`button`, `segmentedControl`, `stepper`, `textField`, `switch`, `slider`, `progress`, `activityIndicator`, `pageControl`, `refreshControl`, `navigationBar`, `toolbar`, `tabBar`, `searchBar`, `list`, `stateLayer`, `minimumTouchTarget`, `textSelectionOpacity`), an object with the properties that differ: `{ "switch": { "size": [56, 32], "corner": "medium", "onTrack": "tertiary" } }`. Corners are a name from `shapes`, `none`, `full` or a radius. Titles and other text take a `size`, a `weight` or both, as in `typography`. Colors are a name from `colors`, `tint`, `"#RRGGBB"`, an object with `light` and `dark`, or `{ "color": "onSurface", "opacity": 0.38 }`. Where a color goes by state, it's one of these for every state but disabled, or an object with `normal`, `hovered`, `focused`, `pressed` and `disabled`. Lengths are from 0 to 1000, and opacities from 0 to 1. |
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

- **No Objective-C runtime.** There's no `#selector`, `@objc`, KVO or `perform(_:)`. Target-action works with
  closures (`UIAction`, `addAction(_:for:)`, `CADisplayLink(handler:)`), or with targets that adopt
  `SelectorPerforming` (see [Selector.swift](Sources/UIKitFoundationShims/Selector.swift)).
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
  throws (RTFD needs file wrappers) and `data(from:)` writes plain text, HTML and RTF.
- **The clipboard holds text and URLs.** Images and other data stay in the app. `localOnly` has no effect, and
  `setItemProviders` keeps only what a provider gives right away (registered objects, and data its loaders hand
  back before returning), not representations that load later. Android lets only the focused app read the
  clipboard, and from Android 12 shows a toast when an app reads another app's copy.
- **Control gaps.** The color picker has no eyedropper and no extended-range colors (`supportsEyedropper` and
  `maximumLinearExposure` are kept). The glass button styles are drawn as plain capsules, a slider's tick titles
  aren't drawn (ticks are dots on the track), and `UIProgressView.observedProgress` is polled every 0.1 s instead
  of observed. `UIRefreshControl` draws its own spinner rather than a `UIActivityIndicatorView`.
- **Few system symbols.** `UIImage(systemName:)` knows the symbols in
  [UIImage+Symbols.swift](Sources/UIKit/Implemented/Graphics/UIImage+Symbols.swift), drawn in one color
  (hierarchical, palette and multicolor configurations are kept but not drawn), without symbol effects or variable
  values; other names return nil and log a warning, so menus and bars show only the images they find.
- **Interaction gaps.** Menus have no blur, only a solid panel. Pointer styles and accessories are kept but the
  pointer's icon isn't changed (Android's pointer icons need Java), and the pointer is never locked
  (`UIPointerLockState.isLocked` is false). Presses don't reach gesture recognizers, and there's no main menu bar
  (its key commands work and are listed while Ctrl is held). 3D Touch peeks (`registerForPreviewing`) show as
  context menus on a long press, and `UIPreviewInteraction` never begins. Context menu previews don't support drag
  and drop. A bar button item's menu actions get the item's button as their sender.
- **System gaps.** A URL or shortcut reaches a running app only when the manifest's activity is `UIKitActivity`
  with `launchMode="singleTask"` (plain NativeActivity drops `onNewIntent`, and the default launch mode starts a
  second activity instead). Remote notifications, alternate icons, extra scenes and HEIF encoding aren't supported,
  the badge number and shortcut icons aren't shown, symbol effects don't animate, and battery and orientation
  changes are polled rather than pushed. `canOpenURL` sees only what the manifest's `<queries>` names.
- **Dark mode reaches what resolves dynamic colors.** Views re-resolve their background color and redraw when the
  appearance changes; a color already turned into a `CGColor` (a layer's border, a bar's fixed background, a list
  content image's stroke, an alert button's highlight) stays as it was until the view sets it again in
  `traitCollectionDidChange(_:)`.
- **`Timer` and `RunLoop` don't run.** The main thread runs Android's looper, not a `RunLoop`. Use `DispatchQueue`
  / `DispatchSourceTimer` or `CADisplayLink` instead.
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
  magnify or show a search glyph. A layer's clip rounds all four corners with one radius, so a row swiped in an
  inset-grouped list is kept inside its section by covering the margins in the list's background color (lists with
  a background view or a see-through background show the row crossing them), and an inset-grouped table's first
  separator is drawn by its second row. Cell, header-footer and reusable-view subclasses must override every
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
  `UndoManager.prepare(withInvocationTarget:)` traps, as its proxy needs Objective-C message forwarding: register
  undo with a closure or a `SelectorPerforming` target. Motion effects and shakes read the accelerometer only while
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
- **Notification and web view gaps.** Notification actions, categories' buttons, badges, region triggers and custom
  sounds aren't shown (the default sound plays for any `soundName`). A web view always draws above UIKit's views,
  and `stringByEvaluatingJavaScript(from:)` returns nil (the script runs asynchronously).
- **SVG color glyphs aren't supported.** COLR and bitmap (CBDT, sbix) color fonts are.
- **State restoration is UIKit's own.** It's saved when the app goes to the background, not in the activity's saved
  instance state, and view controllers aren't re-created from restoration classes: the app builds them as usual and
  they decode their state.
- **The keyboard comes back after a rotation, a return from the background and an activity recreation** while a
  text input is first responder, even if the user had hidden it with the back gesture or the input method's own
  button, since native code isn't told why it went away.
- **Animation gaps.** Curl transitions are drawn as flips. Vibrancy only fades the content view, and the blur is an
  approximation (without blit support on the surface, Vulkan shows a frosted tint instead). UIKit Dynamics
  collisions are approximate (contacts along normals, little torque), and there's no collection-view dynamic
  animator. `UIDynamicAnimator` is `@MainActor`. The `.layoutSubviews` animation option lays out every window.
  Stopping a property animator at `.start` restores layer values, not UIView-only state. Touches hit animating
  views where their model puts them, not where they're drawn (`isManualHitTestingEnabled` is stored but unused),
  and `UIUpdateLink` ignores `requiresContinuousUpdates`. `UIGlassEffect` has no refraction or specular edge, and
  glass views in a `UIGlassContainerEffect` don't merge. Shape layers with animated paths or strokes and gradients
  with animated colors are drawn again on the CPU every frame. A layer's `duration`, `repeatCount` and
  `autoreverses` are ignored (its `beginTime`, `speed` and `timeOffset` work).
- **Custom `NSObject` attribute values.** Foundation on Linux and Android keeps attributed-string attributes in
  CoreFoundation dictionaries, and `CFEqual` can halt on a Swift `NSObject` subclass whose first stored word has
  bits 8–17 clear. UIKit's value classes start with `private let _cfHeader = _cfSwiftObjectHeader` for this.
  App-defined `NSObject` subclasses used as attribute values need the same (see `_cfSwiftObjectHeader` in
  [Unimplemented.swift](Sources/UIKit/Implemented/Unimplemented.swift)).

## Releasing

AndroidKit is a library and has no store release. HelloUIKit is a debug-signed example and isn't
published. A release build for a device is `make apk CONFIG=release`. To publish an app built on it, sign
with your own keystore (`KEYSTORE=...`, which `package-apk.sh` reads; the passwords are currently the debug
key's) and set `TARGET_SDK` as the store requires.

Published apps must include the third-party notices. `package-apk.sh` puts
[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) in the APK's assets; package it too if you build the APK another
way, and show it in the app, e.g. on an acknowledgements screen.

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

Apps also contain the Swift, ICU and libc++ runtime libraries. [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)
has the notices for everything in an APK.

## License

AndroidKit is available under the [Mozilla Public License 2.0](LICENSE). This applies to every file in this
repo except the third-party code listed above:

> This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL
> was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
