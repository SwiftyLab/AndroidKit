[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Packaging

How an app becomes an APK: the plain packaging script, and Gradle for Android libraries from Maven and iOS resources.

[Scripts/package-apk.sh](../../Scripts/package-apk.sh) builds the APK without Gradle:

<details>
<summary>More about Packaging</summary>

- `aapt2` compiles `Android/res` (and an app's own `RES` folder, if set) and links the manifest.
- The libraries are stored uncompressed and 16 KB-aligned (`zipalign -P 16`), so they load straight
  from the APK (`extractNativeLibs="false"`).
- Unless the manifest has `hasCode="false"`, `javac` compiles `Android/java` (the bridges and helpers) and an
  app's own `JAVA_SRC` folder, if set, against `android.jar`, and `d8` turns them into `classes.dex`. Nothing is
  shrunk or obfuscated, so the native method names stay as they are.
- `THEME` or `THEME_FILE` goes in as `assets/AndroidKit/theme.json`, the app's [theme](themes-and-controls.md#themes).
- `apksigner` signs the APK with the debug key.
- `EXTRA_LIBS` adds more libraries (`make apk VALIDATION=1` adds the validation layer this way) and
  `DEBUGGABLE=1` marks the app debuggable.

[collect-libs.sh](../../Scripts/collect-libs.sh) copies `libmain.so` and every library it needs from the
Swift SDK and the NDK (`libc++_shared.so`), following `DT_NEEDED`.

Swift 6.4's Foundation for Android never reads the device's language and region: `Locale.current` is always
`en_001` (English, World), so it measures in metric, weeks start on Monday and dates put the day first wherever
the device is. swift-foundation 6.5 reads them from Android's system properties. Until the SDK has that,
`make foundation` ([build-foundation.sh](../../Scripts/build-foundation.sh)) rebuilds `libFoundationEssentials.so` from
swift-foundation's source for the SDK's release with the patches in [Docker/foundation](../../Docker/foundation), with the
flags and SDK libraries of swift-foundation's own build, into a `foundation-6.4.3` folder in `Docker/cache/`, and `collect-libs.sh`
packages it instead of the SDK's (it warns when it isn't there). Apps still build against the SDK's
`FoundationEssentials` module, so a patch only changes what Foundation does, never its API; the script fails unless
the new library exports every symbol of the SDK's and needs no other library. The patch makes `Locale.current` the
device's locale, as 6.5 does: the first of `persist.sys.locale`, then `persist.sys.language` with
`persist.sys.country` and `persist.sys.localevar` (devices upgraded from Android 5), then `ro.product.locale`, then
`ro.product.locale.language` and `ro.product.locale.region` (default `en-US`). A device set to English (United
States) gets `en_US`, the US measurement system, weeks from Sunday and `["en-US"]` as `Locale.preferredLanguages`,
as on iOS.

Apps must use `android:theme="@style/Theme.UIKit"` ([themes.xml](../../Android/res/values/themes.xml)). It
makes the system bars transparent, with dark icons by day and light icons in dark mode, since UIKit
draws the bars' area itself. `TARGET_SDK` defaults to 35, where Android draws apps edge to edge. The
safe area comes from the JNI insets service then, so an app that turns the services off should build
with `TARGET_SDK=34`. The activity's `configChanges` should include
`fontScale|fontWeightAdjustment|assetsPaths`, as the example's
[manifest](../../Examples/HelloUIKit/Android/AndroidManifest.xml) does, so changes to the text size and the wallpaper
colors reach UIKit instead of recreating the activity.
The window is white, or black in dark mode, until UIKit draws its first frame. In the default theme, or a `THEME_FILE` based on
`material` without a seed or colors of its own, it has the device's surface color instead on Android 14 and later. Other themes keep white and black.

</details>

## Packaging with Gradle

`make apk PACKAGING=gradle` (after `make gradle-builder` once) builds the same APK with Gradle and the Android
Gradle plugin, in the Gradle container. [Scripts/package-gradle.sh](../../Scripts/package-gradle.sh) takes the same
arguments and variables as `package-apk.sh` (`RES`, `JAVA_SRC`, `THEME`, `THEME_FILE`, `EXTRA_LIBS`, `DEBUGGABLE`,
`TARGET_SDK`, `KEYSTORE`), stages them, and builds [Android/gradle](../../Android/gradle). The libraries still come from
`collect-libs.sh`, and are stored uncompressed and 16 KB-aligned as before. It also takes:

<details>
<summary>More about Packaging with Gradle</summary>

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

  The app's Swift code reaches them through JNI, as AndroidKit's own [Java services](services.md#java-services-through-jni) do,
  or through [swift-java](../frameworks/README.md#swift-java).
- `MAVEN_REPOS`: more Maven repository URLs, space-separated, after Google's and Maven Central.
- `GRADLE_EXTRA`: a `.gradle.kts` file applied to the app's build, for anything else (Gradle plugins aside).
- `RESOURCES` and `INFO_PLIST`: the app's iOS resources and its `Info.plist`, which go into `Bundle.main` (see
  [Bundle and resources](../frameworks/README.md#bundle-and-resources)). With `PACKAGING=gradle` they default to HelloUIKit's
  [Resources](../../Examples/HelloUIKit/Resources).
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

</details>

## Play libraries

Several frameworks' defaults call Google's Play and Firebase libraries, which AndroidKit doesn't depend on itself.
An app turns one on by listing its library in its `DEPENDENCIES` file with `PACKAGING=gradle`: Gradle downloads it,
and the packaging compiles AndroidKit's bridge to it into the APK. Without the library the framework behaves as on an
iPhone without that service.

<details>
<summary>More about Play libraries</summary>

[Android/java-play/dependencies.txt](../../Android/java-play/dependencies.txt) lists the libraries, with the versions
the bridges were built against; copy the lines the app wants:

| Library | Framework |
| --- | --- |
| `com.google.android.play:review` | StoreKit's review requests, on Play's In-App Review |
| `com.android.billingclient:billing` | StoreKit's products, purchases and transactions, on Google Play Billing |
| `com.google.android.play:integrity` | DeviceCheck's `DCDevice`, on Play Integrity |
| `com.google.android.play:age-signals` | DeclaredAgeRange, on Play Age Signals |
| `com.google.android.gms:play-services-wallet` | PassKit's payment sheet, on Google Pay |
| `androidx.credentials:credentials` (with `credentials-play-services-auth`) | PassKit's identity documents, on Credential Manager |
| `com.google.firebase:firebase-messaging` | UserNotifications' remote push, on Firebase Cloud Messaging |

[Scripts/package-gradle.sh](../../Scripts/package-gradle.sh) compiles a bridge (`Android/java-play/<folder>`) when the
`DEPENDENCIES` file names its library, with any version, and merges the folder's `manifest.xml` into the app's
manifest (FCM's messaging service, Google Pay's sheet activity). The Swift side finds each bridge at run time through
`PlayLibraries` ([Android/java](../../Android/java/com/soumyamahunt/androidkit/PlayLibraries.java)): calls go to the
main thread, and answers and events (a push message, a purchase made outside the app) come back through JNI. Each
framework's page says what it reads from the `Info.plist` (Google Pay's tokenization, Play Billing's licensing key
and consumables, Play Integrity's cloud project) and how its answers differ from iOS's. Firebase also needs the
app's Firebase project values as string resources (`google_app_id`, `gcm_defaultSenderId`, `project_id`,
`google_api_key`) in `RES`, as the google-services Gradle plugin would write them.

</details>

<details>
<summary>Limits (5 items)</summary>

- Gradle plugins can't be applied, `google-services` included: Firebase needs its values as string resources in
  `RES` (`google_app_id`, `gcm_defaultSenderId`, `google_api_key`, `project_id`) or `FirebaseOptions` set from code.
- Nothing is shrunk (no R8), so a large library makes a large `classes.dex`. Only Java sources build; Kotlin
  libraries come in as AARs.
- arm64 only, and only an APK: no app bundle (AAB) yet.
- `KEYSTORE` is signed with the debug key's passwords and alias, as with `package-apk.sh`.
- An app's own `GRADLE_EXTRA` that sets `androidResources.ignoreAssetsPattern` again can leave bundle files out; the
  check after the build then fails.

</details>
