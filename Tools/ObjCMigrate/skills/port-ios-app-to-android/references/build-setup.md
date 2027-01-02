# Build setup: the app's `Android/` folder

Templates for the files phase 3 adds. Replace `MyApp`, `MyAppKit`, the folders and the package name with the app's
own. Paths are relative to `Android/`.

```text
<app repository>/
  MyApp.xcodeproj, MyApp/, MyAppKit/, ...      the iOS app, unchanged
  Android/
    .gitignore
    Makefile                                   make generate | build | apk | install | run | logs | screenshot
    Package.swift                              one target per module, built from the migrated copy
    AndroidManifest.xml
    migrate.sh                                 objc-migrate → .generated/objc
    generate.sh                                migrate.sh, then IBCodegen, then staging the resources
    Sources/
      MyAppKit/Source  -> ../../.generated/objc/MyAppKit      symbolic links into the migrated copy
      MyApp/Source     -> ../../.generated/objc/MyApp
      MyApp/Generated/InterfaceBuilder/        IBCodegen's output (git-ignored)
    .generated/                                git-ignored: migrated Swift, staged resources, Info.plist
```

SwiftPM wants each target's sources inside the package folder. The symbolic links put the migrated copy there,
while the iOS sources stay where Xcode expects them. Make the links once and commit them. They point into
`.generated`, which `make generate` fills.

## `.gitignore`

```gitignore
.generated/
.build/
Sources/*/Generated/
Package.resolved
local.mk
```

## `Package.swift`

```swift
// swift-tools-version: 6.0
import PackageDescription

// Where AndroidKit is: a local clone, so the build can use its scripts and tools too.
let androidKit = Context.environment["ANDROIDKIT"] ?? "../../AndroidKit"
let android: TargetDependencyCondition? = .when(platforms: [.android])

/// Imported into every file of a target, as the iOS build gets them from Objective-C interop and the SDK.
let importedModules = ["ObjectiveC"]
let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v5),   // or .v6, as the Xcode target builds
    .unsafeFlags(importedModules.flatMap { ["-Xfrontend", "-import-module", "-Xfrontend", $0] },
                 .when(platforms: [.android])),
    // The Xcode target's active compilation conditions, if the code checks them.
    // .define("DEBUG", .when(configuration: .debug)),
]

func product(_ name: String) -> Target.Dependency {
    .product(name: name, package: "AndroidKit", condition: android)
}

let package = Package(
    name: "MyAppAndroid",
    dependencies: [
        .package(name: "AndroidKit", path: androidKit),
        // .package(name: "ThirdPartyStandIns", path: "../../ThirdPartyStandIns"),
    ],
    targets: [
        .target(
            name: "MyAppKit",
            dependencies: [product("UIKit"), product("ObjectiveC"), product("OSLog")],
            path: "Sources/MyAppKit",
            swiftSettings: swiftSettings
        ),
        // The app: Android's NativeActivity loads it as libmain.so and calls its `main`, which @main writes.
        .executableTarget(
            name: "MyApp",
            dependencies: ["MyAppKit", product("UIKit"), product("SwiftUI"), product("ObjectiveC")],
            path: "Sources/MyApp",
            swiftSettings: swiftSettings,
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-shared"], .when(platforms: [.android]))]
        ),
    ]
)
```

- **Nothing to exclude.** The migrated copy holds only Swift files, so the targets need no `exclude:` for the
  modules' resources, storyboards and `Info.plist`, which stay with the iOS sources.
- **The executable's product name** becomes the binary that `collect-libs.sh` packages as `libmain.so`.
- **`unsafeFlags`** are allowed because this package is the root and AndroidKit is a path dependency.
- **A module that uses a macro package of the app's own** (for example a Swift macro target the Xcode project builds)
  needs that package listed here too.

## `migrate.sh`

```sh
#!/usr/bin/env bash
# Writes .generated/objc: the modules' Swift migrated for Android. Incremental: with nothing changed it only checks
# hashes. Runs in AndroidKit's build container.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
androidkit=${ANDROIDKIT:?set ANDROIDKIT to AndroidKit\'s folder}
tools=${TOOLS:-$HOME/.cache/androidkit-tools}

# Every module's folder, in one run: a #selector in one module can make a class in another a selector target.
folders=(MyAppKit MyApp)

migrate=$tools/objc-migrate/release/objc-migrate
if [ ! -x "$migrate" ] || [ -n "$(find "$androidkit/Tools/ObjCMigrate/Sources" "$androidkit/Tools/IBCodegen/Sources" \
    -newer "$migrate" -name '*.swift' | head -1)" ]; then
  swift build -c release --package-path "$androidkit/Tools/ObjCMigrate" --scratch-path "$tools/objc-migrate" \
    --product objc-migrate
fi

mkdir -p "$here/.generated"
cd "$repo"
"$migrate" --mode android --no-imports --output "$here/.generated/objc" --base "$repo" "${folders[@]}" \
  2>"$here/.generated/objc-migrate.log" || { tail -20 "$here/.generated/objc-migrate.log" >&2; exit 1; }
tail -1 "$here/.generated/objc-migrate.log"
```

`--no-imports` matches `importedModules` in `Package.swift`. Without `-import-module`, leave it out, and each
migrated file that needs the module gets `import ObjectiveC`.

## `generate.sh`

It does four things, in this order:

1. **Runs `migrate.sh`.**
2. **Runs IBCodegen for each module** that has `.storyboard` or `.xib` files. The options are in phase 5 of
   SKILL.md. Build IBCodegen as `migrate.sh` builds objc-migrate, from `$androidkit/Tools/IBCodegen` with the
   product `ibcodegen`. Then write one Swift file in the app target that calls every module's
   `_<Module>InterfaceBuilderFiles.registerAll()`, and call it at launch under `#if os(Android)`.
3. **Stages the resources** under `.generated/Resources/<Module>/`: the `.lproj` folders, asset catalogs, fonts and
   loose files each iOS target copies. Leave out storyboards, xibs and `Info.plist`. Rasterize PDF and SVG image sets
   in the staged copy. Write the list of staged folders to `.generated/resources.txt`.
4. **Writes `.generated/Info.plist`**: the app's `Info.plist` with the build settings the iOS build would fill in. Those
   are the ones AndroidKit doesn't fill in itself, such as values from `.xcconfig` files.

## `AndroidManifest.xml`

Start from AndroidKit's
[HelloUIKit manifest](https://github.com/SwiftyLab/AndroidKit/blob/main/Examples/HelloUIKit/Android/AndroidManifest.xml).
Keep:

- `android:theme="@style/Theme.UIKit"`, `hasCode="true"` and `extractNativeLibs="false"` on `<application>`;
- the activity `com.soumyamahunt.androidkit.UIKitActivity`, with `launchMode="singleTask"`, the long
  `configChanges` list, `windowSoftInputMode="adjustResize"` and `<meta-data android:name="android.app.lib_name"
  android:value="main" />`;
- the `UIKitFileProvider` (its authority is the package name plus `.uikit.files`) and the `UIKitNotificationReceiver`.

Set `package` to the app's application ID, and `versionCode` and `versionName` to its build number and version.
Gradle packaging also fills these into `Bundle.main`'s `CFBundleIdentifier` and versions. Add:
- the app's permissions;
- a `<queries>` entry for each scheme the app checks with `canOpenURL`;
- an intent filter for each URL scheme the app handles.

## `Makefile`

```make
-include local.mk                # CA_BUNDLE, DEVICE, AVD: per machine, git-ignored

ANDROIDKIT   ?= $(abspath ../../AndroidKit)
SCRATCH      ?= $(HOME)/.cache/myapp-android        # build output, outside the repository
CONFIG       ?= debug
THEME        ?= material
J            ?= 4
TARGET       ?=
ANDROID_HOME ?= $(HOME)/Library/Android/sdk
ANDROID_NDK  ?= $(ANDROID_HOME)/ndk/30.0.16248370
DEVICE       ?= emulator-5554
ADB           = "$(ANDROID_HOME)/platform-tools/adb" -s $(DEVICE)
APP_ID       := com.example.myapp
TRIPLE       := aarch64-unknown-linux-android30
BIN          := $(SCRATCH)/main/$(TRIPLE)/$(CONFIG)/MyApp
APK          := $(SCRATCH)/MyApp.apk
SWIFT_BUILD   = swift build --build-system native -c $(CONFIG) --swift-sdk $(TRIPLE) -j $(J) --scratch-path $(SCRATCH)/main

# The repository's parent is mounted at the same path, so relative paths to AndroidKit work in the container.
ROOT         := $(abspath ../..)
DOCKER_ARGS   = --rm -e ANDROIDKIT_OPTIMIZE_DEBUG=1 -e ANDROIDKIT=$(ANDROIDKIT) -e TOOLS=$(SCRATCH)/tools \
	-v "$(ANDROID_NDK)":/ndk:ro -v "$(ROOT)":"$(ROOT)" -v "$(SCRATCH)":"$(SCRATCH)" -w "$(CURDIR)" \
	$(if $(CA_BUNDLE),-v "$(CA_BUNDLE)":/certs/ca.pem:ro -e SSL_CERT_FILE=/certs/ca.pem -e GIT_SSL_CAINFO=/certs/ca.pem)
DOCKER        = docker run $(DOCKER_ARGS) androidkit-builder:6.4.3
GRADLE_DOCKER = docker run $(DOCKER_ARGS) -v "$(ANDROID_HOME)":/android-sdk:ro -v "$(HOME)/.android":/root/.android \
	-e RESOURCES -e INFO_PLIST -e DEBUGGABLE -e THEME -e DEPENDENCIES androidkit-gradle:6.4.3

.PHONY: migrate generate build apk install run stop logs screenshot

$(SCRATCH): ; @mkdir -p "$@"

migrate: | $(SCRATCH)
	$(DOCKER) bash migrate.sh

generate: | $(SCRATCH)
	$(DOCKER) bash generate.sh

build: | $(SCRATCH)
	$(DOCKER) bash -c 'bash migrate.sh && $(SWIFT_BUILD) $(if $(TARGET),--target $(TARGET))'

apk: export RESOURCES = $(shell cat .generated/resources.txt 2>/dev/null)
apk: export INFO_PLIST = $(CURDIR)/.generated/Info.plist
apk: export DEBUGGABLE = 1
apk: export THEME := $(THEME)
apk: | $(SCRATCH)
	$(MAKE) -C "$(ANDROIDKIT)" foundation ANDROID_NDK="$(ANDROID_NDK)"
	$(GRADLE_DOCKER) bash -c 'bash migrate.sh && $(SWIFT_BUILD) --product MyApp && \
		bash "$(ANDROIDKIT)/Scripts/collect-libs.sh" "$(BIN)" "$(SCRATCH)/libs" strip && \
		bash "$(ANDROIDKIT)/Scripts/package-gradle.sh" AndroidManifest.xml "$(SCRATCH)/libs" - "$(APK)"'

install: apk ; $(ADB) install -r "$(APK)"
run: install ; $(ADB) shell am start -S -n $(APP_ID)/com.soumyamahunt.androidkit.UIKitActivity
stop: ; -$(ADB) shell am force-stop $(APP_ID)
logs: ; $(ADB) logcat -v time -s UIKit SwiftRuntime AndroidRuntime DEBUG libc
screenshot: | $(SCRATCH)
	$(ADB) exec-out screencap -p > "$(SCRATCH)/screenshot.png"
```

- `--build-system native` and a modest `-j` keep memory use within what colima gives the container. With an
  out-of-memory kill ("signal 9"), lower `J` or give colima more memory.
- `package-gradle.sh` takes the manifest, the libraries' folder, an extra assets folder (`-` for none) and the APK's path. It keeps Gradle's downloads in `.build/gradle`, which `.gitignore` covers.
  Its variables are described in AndroidKit's
  [Packaging with Gradle](https://github.com/SwiftyLab/AndroidKit/blob/main/docs/uikit/packaging.md#packaging-with-gradle).
- Paths the containers read must be under a mounted folder: here, `ROOT` and `SCRATCH`.
