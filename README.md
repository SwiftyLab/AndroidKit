# AndroidKit

[![CI](https://github.com/SwiftyLab/AndroidKit/actions/workflows/main.yml/badge.svg)](https://github.com/SwiftyLab/AndroidKit/actions/workflows/main.yml)
[![Codecov](https://codecov.io/gh/SwiftyLab/AndroidKit/branch/main/graph/badge.svg)](https://app.codecov.io/gh/SwiftyLab/AndroidKit)
[![Swift](https://img.shields.io/badge/Swift-6.4-orange)](https://www.swift.org)
[![Platform](https://img.shields.io/badge/Platform-Android_11+_arm64-3ddc84)](docs/getting-started.md#requirements-and-installation)
[![License](https://img.shields.io/badge/License-MPL_2.0-blue)](LICENSE)

iOS APIs for Swift on Android. AndroidKit is the home for iOS-specific frameworks ported to Android, so that ordinary
iOS code (an `@main` app delegate, view controllers, views, Auto Layout, SwiftUI screens) compiles unchanged and runs
as an Android app. The first is **UIKit**, with the parts of Core Animation and Core Graphics it needs. AndroidKit
draws every pixel itself, the way Core Animation and UIKit do on iOS, and apps have Android's Material look by
default. Other frameworks that apps import alongside it are separate products.

AndroidKit is an independent project. It isn't affiliated with or endorsed by Apple, and contains none of Apple's
implementation code or artwork: the API's names, signatures and constant values follow the iOS SDK, and what's behind
them is written here, on the [third-party libraries](#third-party-code) listed below.

## Modules

Each module is a product of its own: add only the ones the app imports.

| Products | What they are | Docs |
| --- | --- | --- |
| `UIKit` | UIKit, with Core Animation and Core Graphics, drawn with Vulkan; also brings Combine, Security and LinkPresentation | [How it works](docs/how-it-works.md) |
| `UIKitThemes` | Optional themes after phone makers' looks | [Themes](docs/uikit/themes-and-controls.md#themes) |
| `SwiftUI` | SwiftUI drawn with UIKit, and `#Preview` | [SwiftUI](docs/frameworks/swiftui.md) |
| `Combine` | Publishers, subscribers, operators and schedulers | [Combine](docs/frameworks/combine.md) |
| `OSLog` (with `os`) | `Logger` and `os_log`, written to logcat | [OSLog and os](docs/frameworks/oslog.md) |
| `CryptoKit` | CryptoKit on swift-crypto | [CryptoKit](docs/frameworks/cryptokit.md) |
| `ObjectiveC` | Macros that stand in for `#selector` and `@objc` target-action | [ObjectiveC](docs/frameworks/objectivec.md) |
| `CommonCrypto`, `zlib`, `Compression` | The C libraries | [C libraries](docs/frameworks/c-libraries.md) |
| `GLKit`, `OpenGLES` | GLKit's math and views, `EAGLContext` over EGL | [GLKit](docs/frameworks/glkit.md) |
| `CoreLocation` | Locations, geocoding and regions on `android.location` | [CoreLocation](docs/frameworks/corelocation.md) |
| `MapKit` | A map view on raster tiles, and SwiftUI's `Map` | [MapKit](docs/frameworks/mapkit.md) |
| `UserNotifications`, `UserNotificationsUI` | Local notifications, and a hook for a push service | [UserNotifications](docs/frameworks/usernotifications.md) |
| `AppIntents`, `Intents`, `WidgetKit`, `CoreSpotlight`, `Messages` | Stand-ins for app extension and Siri frameworks | [App extensions and Siri](docs/frameworks/app-extensions.md) |
| `Security`, `LocalAuthentication` | Keychain items on the Android Keystore; the lock screen and biometrics | [Security](docs/frameworks/security.md) |
| `WebKit`, `SafariServices` | `WKWebView` on Android's web view; Custom Tabs | [WebKit](docs/frameworks/webkit.md) |
| `PassKit`, `MessageUI`, `StoreKit`, `Contacts`, `ContactsUI`, `EventKit`, `EventKitUI` | Frameworks over Android's other apps | [System apps' frameworks](docs/frameworks/system-apps.md) |
| `CoreImage` | Core Image's filters, rendered in software | [Core Image](docs/frameworks/coreimage.md) |
| `CoreMedia`, `AVFoundation`, `AVKit` | Playback, camera capture, audio and the player view controller | [AVFoundation](docs/frameworks/avfoundation.md) |
| `Photos`, `PhotosUI` | The photo library over `MediaStore`, and the photo picker | [Photos](docs/frameworks/photos.md) |
| `Network` | `NWPathMonitor`, connections, listeners and Bonjour | [Network](docs/frameworks/network.md) |
| `CoreTelephony`, `DeviceCheck`, `AppTrackingTransparency`, `AdSupport`, `MetricKit`, `DeclaredAgeRange`, `Accessibility` | System frameworks | [System frameworks](docs/frameworks/system-frameworks.md) |

CoreText, CoreData and LinkPresentation are modules UIKit depends on, so they come with the `UIKit` product: see [CoreText](docs/frameworks/coretext.md),
[CoreData](docs/frameworks/coredata.md) and [LinkPresentation](docs/frameworks/system-frameworks.md#linkpresentation).

## Quick start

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

An Android app also needs a manifest, resources and a few Java classes in its APK: start from
[Examples/HelloUIKit](Examples/HelloUIKit) (see [Packaging](docs/uikit/packaging.md)).

To build and run the example app, on a Mac with Docker, the Android SDK, NDK r30 and a JDK (see
[Toolchain setup](docs/getting-started.md#toolchain-setup-macos)):

```sh
make builder    # once: downloads the Swift SDK for Android and builds the build container
make emulator   # starts the emulator and waits for it to boot
make run        # builds HelloUIKit, installs it and launches it
make test       # runs the tests on Linux, in the container
```

`make` lists every task. See [Getting started](docs/getting-started.md) for all the products, the other tasks and
their options.

## Documentation

- [Getting started](docs/getting-started.md): requirements and installation, every product, the `make` tasks and the
  toolchain setup on macOS.
- [Porting an app with an agent](docs/porting-an-app.md): a one-command setup for an app's Android build, and an
  agent skill that ports an iOS app to Android with AndroidKit, step by step, while it keeps building for iOS.
- [Example apps](docs/examples.md): HelloUIKit's demos, search and framework checks.
- [Project layout](docs/project-layout.md): where each module, tool, test target and script lives.
- [How it works](docs/how-it-works.md): how UIKit runs on Android, with a page per topic:
  - [API surface, app lifecycle and views](docs/uikit/architecture.md)
  - [Rendering, animation and drawing](docs/uikit/rendering.md)
  - [Text, TextKit and text input](docs/uikit/text.md)
  - [Auto Layout, scrolling and gestures](docs/uikit/layout-and-gestures.md)
  - [Tables, collections and drag and drop](docs/uikit/lists-and-drag-drop.md)
  - [Navigation, containers and presentation](docs/uikit/navigation-and-presentation.md)
  - [Interface Builder files](docs/uikit/interface-builder.md)
  - [JNI services, system and environment](docs/uikit/services.md)
  - [Accessibility and keyboard focus](docs/uikit/accessibility.md)
  - [Packaging](docs/uikit/packaging.md), with Gradle for Maven libraries and iOS resources
  - [Themes, controls and pickers](docs/uikit/themes-and-controls.md)
  - [Limits](docs/uikit/limits.md): where UIKit on Android differs from iOS
- [Other frameworks](docs/frameworks/README.md): imports and re-exports, bundles and resources, swift-java, and a
  page per framework (linked from [Modules](#modules)).
- [Releasing](docs/releasing.md): building an app for release and the third-party notices it must include.

The docs keep a short summary visible and the details in collapsed sections: expand one to read it.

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

<details>
<summary>FreeType, HarfBuzz, kiwi and material-color-utilities, and what apps also contain</summary>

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

</details>

## License

AndroidKit is available under the [Mozilla Public License 2.0](LICENSE). This applies to every file in this
repo except the third-party code listed above:

> This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL
> was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
