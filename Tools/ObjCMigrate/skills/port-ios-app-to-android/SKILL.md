---
name: port-ios-app-to-android
description: Ports an iOS app written in Swift (UIKit, SwiftUI, storyboards and xibs) to Android with AndroidKit, keeping the iOS sources building for iOS. Surveys the app, sets up an Android build beside the Xcode project, migrates Objective-C interop with objc-migrate, compiles Interface Builder files with IBCodegen, packages resources into Bundle.main, and iterates on build errors and on-device behavior. Use when asked to port, migrate, convert or build an iOS app (or an iOS Swift module) for Android with AndroidKit, or to fix such a port's build or runtime problems.
---

# Port an iOS app to Android with AndroidKit

[AndroidKit](https://github.com/SwiftyLab/AndroidKit) gives Swift on Android the iOS frameworks (UIKit, SwiftUI,
Foundation's companions, MapKit, CoreLocation and about forty more), so ordinary iOS code compiles unchanged and runs
as an Android app. A port is mostly build setup and mechanical migration, not a rewrite. This skill walks through it
in phases. Do them in order, and finish each phase's check before starting the next.

**If `Android/setup-report.md` exists,** AndroidKit's one-command setup (`Scripts/setup-app.sh`) has done phases 1 to 3:
it surveyed the app (`Android/.generated/survey.txt`), checked the toolchain and wrote `Android/` from the templates
in [references/build-setup.md](references/build-setup.md). Read the report, show the user its module list,
stand-ins and the frameworks AndroidKit lacks, check `Android/` against what phase 3 asks for, and go on with phase 4.

## Ground rules

- **The iOS app keeps working.** Never change what the iOS build compiles or does. Put the Android build in a folder
  of its own (`Android/` at the root of the app's repository). Edit shared sources only where Android needs it, and
  then only inside `#if os(Android)` (Android-only code) or `#if !os(Android)` (iOS-only code that Android can't
  compile).
- **Migrate at build time, not in place.** Run `objc-migrate --mode android --output <dir>` on every build, so the iOS
  sources keep `@objc`, `#selector` and `@IBOutlet` and the Android targets compile a migrated copy. Never edit the
  migrated copy or anything generated: change the source or the generator's input, then run it again.
- **Keep generated files out of version control.** The migrated copy, IBCodegen's output, staged resources and build
  folders go under `Android/.generated` and `Android/.build` (git-ignored), or outside the repository.
- **Check `_runtime(_ObjC)`, not `canImport(ObjectiveC)`.** AndroidKit has a module named `ObjectiveC`, so
  `canImport(ObjectiveC)` is true on Android. objc-migrate rewrites these checks; write new ones as `_runtime(_ObjC)`
  or `os(Android)`.
- **Don't commit, push, stash, reset or switch branches** in the app's repository unless the user asks. Show the
  diff and leave the changes for them to review.
- **Read AndroidKit's docs before working around something.** Most iOS API is there. API Android can't support is
  marked `@available(Android, unavailable, message: "Not available on Android: <reason>")`, and the error says why.
  Each framework's documentation page lists its differences from iOS under "Limits".

## Phase 1: survey the app

Run the survey script on the app's repository. It needs only Python 3:

```sh
python3 <this skill>/scripts/survey.py <path to the app's repository>
```

It counts, by folder:
- Apple framework imports;
- Objective-C interop: `@objc`, `#selector`, `#keyPath`, `@IBOutlet`, swizzling, KVO, `NSClassFromString`;
- Interface Builder files;
- resources: `.lproj`, `.xcassets`, string catalogs, `Info.plist`;
- vector (PDF and SVG) image sets;
- third-party dependencies: CocoaPods, Carthage, SwiftPM, vendored `.framework` and `.xcframework` bundles.

From it, write down:

1. **The modules to build**, in dependency order, and the folder of each. Take them from the Xcode targets (their
   synchronized folders or file lists) or the app's own `Package.swift`. Leave out app extensions, widgets, watch
   apps and test targets for now.
2. **The AndroidKit products each module needs**, from its imports. Compare them with the modules table in
   AndroidKit's [README](https://github.com/SwiftyLab/AndroidKit#modules).
3. **The third-party SDKs** (see [references/third-party-sdks.md](references/third-party-sdks.md)).
4. **What objc-migrate reports but doesn't migrate**: swizzling, runtime introspection, `@NSManaged`, uses of
   `perform(_:)`'s result. These need edits by hand.

**Check:** you have a module list with folders and dependencies, the AndroidKit products for each, and a list of
the third-party SDKs. Show it to the user before setting up the build.

## Phase 2: set up the toolchain

On a Mac, AndroidKit builds in a Docker container, because the package builds only for Linux and Android. Follow
[Getting started](https://github.com/SwiftyLab/AndroidKit/blob/main/docs/getting-started.md). In short:

- Install `colima` and `docker` and start colima with enough memory: `colima start --cpu 8 --memory 16` or more for a
  large app.
- Install the Android SDK with build-tools, platform-tools, the emulator and an arm64 system image, and NDK r30.
- Clone AndroidKit. In it, run `make builder` once, then `make gradle-builder` once for Gradle packaging.
- **Behind a TLS-inspecting proxy:** pass a PEM file of the proxy's root certificates as `CA_BUNDLE` and mount it
  into the containers. Never turn off TLS verification.

**Check:** `make apk` in AndroidKit builds HelloUIKit, and `make run` shows it on the emulator.

## Phase 3: create the Android build

Add an `Android/` folder to the app's repository, with:
- a `Package.swift` that builds each module from the migrated copy;
- a `migrate.sh` that runs objc-migrate;
- a `generate.sh` that runs IBCodegen and stages the resources;
- an `AndroidManifest.xml`;
- a `Makefile` that runs all of it in AndroidKit's containers;
- a `.gitignore`.

[references/build-setup.md](references/build-setup.md) has a template for each file, and explains the layout:
`Android/Sources/<Module>/Source` is a symbolic link into the migrated copy, and `-import-module ObjectiveC` is set
for the whole target.

Start with the lowest module, the one that depends on no other module of the app. Get it compiling before adding
the next.

**Check:** `make build TARGET=<lowest module>` compiles, or fails only with errors in the app's code, not in the
build setup.

## Phase 4: migrate Objective-C interop

`migrate.sh` runs objc-migrate on all the modules' folders in one run, because a `#selector` in one module can make a
class in another a selector target:

```sh
objc-migrate --mode android --no-imports --output Android/.generated/objc --base . <module folders>...
```

- Read its findings on standard error. Each one names a file and a line it couldn't migrate.
- Fix them in the iOS sources, in a way that keeps iOS behavior: a closure API (`UIAction`, `addAction(_:for:)`)
  instead of a selector made from a string, a method moved from an extension into the class body, an
  `#if os(Android)` branch for swizzling.
- Run it again. Runs are incremental and print the same findings until their causes are fixed.

What it rewrites, and its limits, are in
[Migrating Objective-C code](https://github.com/SwiftyLab/AndroidKit/blob/main/docs/frameworks/objectivec.md#migrating-objective-c-code).
Preview a single folder with `--dry-run`.

**Check:** the findings that are left are ones you have decided to leave, and you know what each one does at run
time.

## Phase 5: Interface Builder files

Android has no nib loader, so IBCodegen compiles each `.storyboard` and `.xib` to Swift. In `generate.sh`, for each
module, run:

```sh
ibcodegen generate --output Android/Sources/<Module>/Generated/InterfaceBuilder --module <Module> \
    --namespace _<Module>InterfaceBuilderFiles \
    --swift-sources <Module>=Android/.generated/objc/<module folder> \
    --swift-sources <Dependency>=Android/.generated/objc/<its folder> ... \
    --framework-sources UIKit=<AndroidKit>/Sources/UIKit <module folder>
```

- Give it the **migrated** Swift, not the sources. The copy's outlets are internal, so the generated code can set
  them.
- Give every module's Swift with `--swift-sources <Module>=…`, and AndroidKit's UIKit with `--framework-sources`.
  Then it can resolve custom classes, outlets and actions the way iOS's nib loader does.
- Call each module's `registerAll()` once at launch, before anything loads a nib or storyboard, under
  `#if os(Android)`: at the top of `application(_:willFinishLaunchingWithOptions:)`. AndroidKit loads the main
  storyboard (`UIMainStoryboardFile`, or a scene's `UISceneStoryboardFile`) just after it. A `generate.sh` the setup
  wrote makes `AndroidInterfaceBuilder.registerAll()`, which registers every module's.
- `ibcodegen coverage` reports how much of each document the generator understands. Read its warnings: each one is
  a place where Android may differ from iOS.

See [Interface Builder files](https://github.com/SwiftyLab/AndroidKit/blob/main/docs/uikit/interface-builder.md).

**Check:** the module with storyboards compiles with the generated files in it.

## Phase 6: fix build errors, module by module

Build one module at a time (`make build TARGET=<Module>`), lowest first. Sort each error into one of these kinds and
fix it as [references/fixing-build-errors.md](references/fixing-build-errors.md) says:

1. **Build setup:** a missing product, a missing `-import-module`, or a wrong path. Fix it in `Android/`.
2. **API AndroidKit marks unavailable:** the message says why. Add an `#if os(Android)` branch with the Android
   way, or leave the feature out on Android.
3. **API AndroidKit lacks:** a "has no member" or "cannot find" error on an Apple type. Check whether the symbol is
   spelled differently on Android (the framework's page says). If it is missing, put the use in `#if !os(Android)`
   with a fallback, and add it to the list of AndroidKit gaps for the user to report upstream.
4. **Objective-C leftovers** that objc-migrate reported (phase 4).
5. **Third-party SDKs:** add a stand-in module (phase 7).
6. **Swift differences on Linux and Android:** `Foundation` types that differ from Apple's
   (`FoundationNetworking` for `URLSession`, `NSString` bridging, `CFAbsoluteTime`). Import the module or use the
   portable spelling.

Don't cast to `Any`, use force-unwraps or comment code out to get past an error. If a fix would change iOS
behavior, stop and ask the user.

**Check:** every module, then the app target, builds with `make build`.

## Phase 7: third-party SDKs

A binary iOS SDK (an `.xcframework`) can't link on Android. For each SDK the app imports, add a **stand-in package**
with the same module name, outside the app's sources. It declares only the API the app uses, and does one of three
things:
- calls the vendor's Android SDK through JNI or swift-java;
- does the work in pure Swift;
- does nothing, and logs that it did nothing.

Then the app's code compiles unchanged. See [references/third-party-sdks.md](references/third-party-sdks.md).

**Check:** every SDK has a stand-in, and the user knows which ones do nothing on Android.

## Phase 8: resources and packaging

Package with Gradle (`package-gradle.sh`), which puts the iOS resources into `Bundle.main`:
- `RESOURCES`: the `.lproj` folders, asset catalogs, fonts and other files the iOS targets copy;
- `INFO_PLIST`: the app's `Info.plist`, with the build settings filled in;
- `DEPENDENCIES`: the Maven libraries for the stand-ins.

Watch for these, from [Bundle and resources](https://github.com/SwiftyLab/AndroidKit/blob/main/docs/frameworks/README.md#bundle-and-resources):
- **String catalogs (`.xcstrings`)** are skipped. Export them to `.strings` and `.stringsdict` first.
- **Vector image sets (PDF, SVG)** don't decode: `UIImage(named:)` gives nil. In `generate.sh`, rasterize the staged
  copy to PNG at the scale its `Contents.json` gives (on macOS, `sips` can).
- **`object(forInfoDictionaryKey:)` is always nil** on Android. Read `Bundle.main.infoDictionary?[key]` instead, in
  an `#if os(Android)` branch.
- **`Bundle(for:)` gives `Bundle.main`.** Give each module's string tables a name of its own.
- Build `libFoundationEssentials.so` with AndroidKit's `make foundation` and package it. Without it,
  `Locale.current` is always `en_001`.

Declare in `AndroidManifest.xml` the permissions the app asks for (location, camera, notifications, contacts and so
on). Declare the URL schemes it opens or handles too: under `<queries>` for `canOpenURL`, and in an intent filter
for its own scheme. HelloUIKit's manifest shows each one with a comment.

**Check:** `make apk` writes an APK, and `make run` launches it on the emulator.

## Phase 9: run and compare with iOS

Follow [references/verifying-on-device.md](references/verifying-on-device.md). In short:

1. Launch the app with `make run`, and keep `make logs` running to see crashes and `Logger` output.
2. Walk through the app's main flows. Take a screenshot of each screen (`make screenshot`) and compare it with the
   same screen on iOS.
3. For each difference, decide which kind it is:
   - an app bug, which belongs in the app's `#if os(Android)` code;
   - a missing feature, such as a stand-in that does nothing;
   - an AndroidKit bug. Reduce it to a few lines of plain UIKit or SwiftUI, and write it down for the user to report
     upstream with that reproduction. Don't patch AndroidKit from the app.
4. Android draws the app in **Material** style by default. Use `THEME=iOS` only to check layout against iOS
   screenshots. Ship with the default unless the user asks otherwise.

**Check:** the main flows work on the emulator, and every difference you found is fixed or written down.

## Report

Finish with a short report for the user. It covers:
- what builds and runs;
- the edits to shared iOS sources, which are all inside `#if os(Android)` or `#if !os(Android)` (list the files);
- the stand-ins, and which of them do nothing;
- the objc-migrate findings left;
- the AndroidKit gaps found, each with a reproduction;
- the commands to build and run: `make generate`, `make apk`, `make run`.
