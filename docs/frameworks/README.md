[AndroidKit](../../README.md)

# Other frameworks

AndroidKit's frameworks besides UIKit, each a product of its own. This page covers what they share: what each import
brings, bundles and resources, and calling Java with swift-java. Each framework has a page of its own, listed below.

## Framework pages

| Page | What it covers |
| --- | --- |
| [OSLog and os](oslog.md) | `Logger`, `os_log` and signposts, written to logcat and the system trace |
| [CryptoKit](cryptokit.md) | CryptoKit on swift-crypto |
| [Combine](combine.md) | Publishers, subscribers, subjects, operators and schedulers |
| [SwiftUI](swiftui.md) | SwiftUI drawn with UIKit; `#Preview` |
| [ObjectiveC](objectivec.md) | Selector and target-action macros, migrating Objective-C-style code, key-value coding and observing |
| [CommonCrypto, zlib and Compression](c-libraries.md) | CommonCrypto, zlib and Compression |
| [GLKit](glkit.md) | GLKit's math, `GLKView` and the texture loader, and OpenGLES over EGL |
| [CoreText, CoreFoundation names and Symbols](coretext.md) | CoreText and text layers, CoreFoundation names, Symbols |
| [CoreLocation](corelocation.md) | Locations, headings, geocoding and regions on `android.location` |
| [MapKit](mapkit.md) | A map view on raster tiles, annotations and overlays, and SwiftUI's `Map` |
| [UserNotifications](usernotifications.md) | Local notifications, categories and actions, and a hook for a push service |
| [App extensions and Siri](app-extensions.md) | AppIntents, Intents, WidgetKit, CoreSpotlight, Messages and UserNotificationsUI |
| [Security and LocalAuthentication](security.md) | Security (keychain, keys, certificates and trust), LocalAuthentication |
| [WebKit and SafariServices](webkit.md) | WebKit, SafariServices |
| [System apps' frameworks](system-apps.md) | PassKit, MessageUI, StoreKit, Contacts and ContactsUI, EventKit and EventKitUI |
| [Core Image](coreimage.md) | `CIImage`, `CIFilter` and `CIContext`, rendered on the CPU |
| [Core Media, AVFoundation and AVKit](avfoundation.md) | Core Media, AVFoundation (playback, capture, audio, speech), AVKit |
| [Photos and PhotosUI](photos.md) | Photos, PhotosUI |
| [CoreData](coredata.md) | Object graph and persistent store |
| [Network](network.md) | Path monitoring, connections, listeners, TLS, WebSocket and Bonjour |
| [System frameworks](system-frameworks.md) | CoreTelephony, DeviceCheck, AppTrackingTransparency and AdSupport, MetricKit, LinkPresentation, DeclaredAgeRange, Accessibility |

<details>
<summary>The frameworks, by group</summary>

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

</details>

<details>
<summary>What each framework depends on</summary>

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

</details>

What all the frameworks share, on this page:

- [Imports and re-exports](#imports-and-re-exports)
- [Importing a module into a whole target](#importing-a-module-into-a-whole-target)
- [Bundle and resources](#bundle-and-resources)
- [swift-java](#swift-java)

## Imports and re-exports

Each module re-exports what its iOS counterpart does (checked against the iOS SDK's module maps and Swift
interfaces), so a file that imports only one framework sees the same names as on iOS:

<details>
<summary>What each import brings</summary>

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
| `OSLog`, `os`, `os.log` | Foundation; `os` and `os.log` also OSLog and the C library (see [OSLog and os](oslog.md)) |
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

</details>

<details>
<summary>Limits (7 items)</summary>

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
  runs and frames (see [CoreText and text layers](coretext.md#coretext-and-text-layers)), but not the calls that take or give a
  `CGFont`.
- **Some imports bring more than on iOS.** `import CoreGraphics` brings all of Foundation (and so does `import CoreText`, through it), `import os` brings
  Foundation, and `SwiftUI` and `UIKit` bring Combine's `AnyCancellable` and the rest of Combine. Code that compiles on
  iOS compiles here; code written here may need an extra import on iOS.
- **The cost.** Every module above that brings FoundationNetworking links it (on Android
  `libFoundationNetworking.so`, about 16 MB uncompressed per ABI). UIKit and Combine already did. `OSLog` and `os`
  don't, as packages that check `canImport(os)` (swift-syntax, swift-java) then import them.

</details>

## Importing a module into a whole target

A module that only the Android build needs (`ObjectiveC`, or `FoundationNetworking` and `Combine` in files
that import only Foundation) can be imported into every file of a target, instead of with an `import` in each file
under `#if canImport(...)`. The Swift frontend's `-import-module` flag does that. Declare the dependency as before
and add the flag to the target's `swiftSettings`, for Android only:

<details>
<summary>More about Importing a module into a whole target</summary>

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
on, directly or through a product that builds it, fails with "no such module". [ObjCMigrate](objectivec.md#migrating-objective-c-code)'s
`--no-imports` leaves out the `import ObjectiveC` it would otherwise add to each file.

SwiftPM accepts `unsafeFlags` in the root package and in packages it depends on by path, branch or revision, and
refuses a package it depends on by version that has them ("contains unsafe build flags"). Put the flags in the
app's own manifest.

</details>

## Bundle and resources

With `PACKAGING=gradle`, an app's iOS resources go into `Bundle.main`, so `NSLocalizedString`,
`String(localized:)`, `Bundle.main.url(forResource:withExtension:)`, `path(forResource:ofType:)`, `infoDictionary`,
`bundleIdentifier`, `preferredLocalizations`, and `UIImage(named:)`, `UIColor(named:)` and `NSDataAsset` work as
on iOS. `RESOURCES` lists files and folders (separated by spaces), searched the way Xcode copies them:

<details>
<summary>More about Bundle and resources</summary>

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

[Tools/BundlePacker](../../Tools/BundlePacker) writes the files under `assets/AndroidKit/Bundle` with an index. When the
activity is created, before the app's code runs, AndroidKit copies them once (again only when the APK changes) into
`files/AndroidKit/Bundle` and lays out `Bundle.main` there
([MainBundle.swift](../../Sources/UIKitPlatform/MainBundle.swift)). `Bundle(for:)` gives `Bundle.main` too, as
the app is one library.

</details>

<details>
<summary>Limits (11 items)</summary>

- Foundation on Android has one preferred language (always English with the SDK's own `libFoundationEssentials.so`;
  see [Packaging](../uikit/packaging.md)), so the bundle holds one localization: the best match for the
  device's languages (or the app's own language setting), filled in from its fallbacks (`fr-CA` from `fr`,
  `zh-HK` from `zh-Hant`), then the development region, then `Base`. `localizations`, `preferredLocalizations`
  and `developmentLocalization` all report it. A language change takes effect at the next launch. The other
  localizations' folders are inside that one's, so `path(forResource: "fr", ofType: "lproj")`, a `Bundle` made
  from it, and `inDirectory: "fr.lproj"` (or `"Base.lproj"`) lookups still find them, unfilled; but
  `forLocalization:` lookups for them find nothing, since Foundation doesn't count them as localizations.
- `Locale.current` (and so `Calendar.current`, `DateFormatter`, `NumberFormatter` and the format styles by default)
  is the device's language and region only in an APK that packages the `libFoundationEssentials.so` that
  `make foundation` rebuilds (see [Packaging](../uikit/packaging.md)); with the SDK's own library it's the bundle's language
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

</details>

## swift-java

[swift-java](https://github.com/swiftlang/swift-java) builds for Android and works in an AndroidKit app:
`make apk SWIFT_JAVA=1` adds its `SwiftJava` library to HelloUIKit (statically, inside `libmain.so`), and the System
demo reads `android.os.Build` through `@JavaClass` wrappers
([SwiftJavaDemo.swift](../../Examples/HelloUIKit/Sources/HelloUIKit/SwiftJavaDemo.swift)). `JavaVirtualMachine.shared()`
picks up the app's VM; no setup is needed. Apps can call Java libraries from `DEPENDENCIES` the same way, with
wrappers written by hand or by its `swift-java wrap-java` tool.

<details>
<summary>More about swift-java</summary>

swift-java's SwiftJavaJNICore picks its lock with `#if canImport(os)`. In an app that also uses AndroidKit's `os`
module that check is true (SwiftPM puts every module of a build in one folder), so the `os` module provides
`os_unfair_lock` and re-exports the C library, as Apple's does (see [OSLog and os](oslog.md)). Other packages
that check `canImport(os)` for `os_unfair_lock` build the same way; ones that use other parts of Apple's `os`
(`os_signpost`, `os_activity`) don't.

AndroidKit's own Java services stay on plain JNI for now: swift-java brings swift-syntax, swift-system,
swift-log, swift-collections and swift-subprocess into every app, it pins one of its packages to a branch, which
keeps AndroidKit from versioned releases, and generating wrappers needs a JVM and the libraries' classes at build
time. Its version is pinned to a commit in HelloUIKit's [Package.swift](../../Examples/HelloUIKit/Package.swift).

</details>
