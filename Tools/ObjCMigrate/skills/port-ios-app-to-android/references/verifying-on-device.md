# Verifying on a device

## Start the emulator

Use an arm64 image of Android 11 (API 30) or newer: on an Apple-silicon Mac, any arm64 system image.

```sh
$ANDROID_HOME/emulator/emulator -list-avds
$ANDROID_HOME/emulator/emulator -avd <name> -no-snapshot-save -no-boot-anim &
adb -s emulator-5554 wait-for-device
```

When a physical device is also attached, always pass `-s <serial>` to `adb`, and `DEVICE=<serial>` to `make`.

## Run and watch

```sh
make run        # build, install, launch
make logs       # UIKit's and the Swift runtime's log, crashes, and the app's Logger output
make screenshot # writes screenshot.png in the build folder
```

- **A crash right at launch**, with nothing from the app in the log, is usually a library that didn't load. Look for
  `dlopen failed` or `cannot locate symbol` in `make logs`. Then check that `collect-libs.sh` ran on the right
  binary, and that the app's executable target links with `-shared`.
- **A Swift runtime error** (`Fatal error:`, `Unexpectedly found nil`) shows in the log with the file and line.
- **"… is not implemented on Android"** is a generated stub: see the "API AndroidKit lacks" section of
  [fixing-build-errors.md](fixing-build-errors.md).
- **An unrecognized selector** reaches `SelectorDispatch.failureHandler`. Its default writes to standard error,
  which logcat doesn't show. Set a handler that writes through `Logger` early in launch, in `#if os(Android)`.
- **A blank screen with no crash** is often a storyboard that wasn't registered. Check that each module's
  `registerAll()` runs before the first nib loads.
- **Images missing** usually means a PDF or SVG image set that wasn't rasterized, or a resource folder missing from
  `RESOURCES`.
- **Strings showing their keys:** the `.lproj` folder isn't staged, the table is a string catalog (`.xcstrings`), or
  two modules' tables share a name.

## Drive the app

```sh
adb -s emulator-5554 shell input tap <x> <y>
adb -s emulator-5554 shell input text 'hello'
adb -s emulator-5554 shell input keyevent KEYCODE_BACK
adb -s emulator-5554 shell input swipe <x1> <y1> <x2> <y2> 300
adb -s emulator-5554 shell am start -a android.intent.action.VIEW -d '<app scheme>://<path>'   # deep links
```

Coordinates are in device pixels: the screenshot's. Use `uiautomator dump` to find a view's bounds; AndroidKit's
accessibility bridge exposes UIKit's accessibility elements to it. Use deep links to reach a screen quickly.

## Compare with iOS

For each main flow (launch, sign-in, the main tabs, the most-used detail screens, any payment or booking flow):

1. Take the iOS screenshot in the simulator, on a device of a similar size.
2. Take the Android screenshot of the same state.
3. Note each difference, and sort it:
   - **Expected:** Material controls, the system back gesture, Android's keyboard and fonts. These aren't bugs.
   - **App:** a layout that relies on an iOS-only behavior, or a stand-in that does nothing. Fix it in
     `#if os(Android)`, or list it.
   - **AndroidKit:** UIKit or SwiftUI behaves differently from iOS for the same code. Reduce it to the smallest
     plain UIKit or SwiftUI code that shows it, and list it for the user to report to AndroidKit, with both
     screenshots.

To check layout against iOS, build with `THEME=iOS`, which draws the controls as iOS does. Then switch back to the
default Material theme, which is what Android users expect.

Test what the app uses of the hardware and system on a physical device as well as the emulator: the camera,
location, notifications, biometrics, the keyboard, rotation and dark mode. The emulator only simulates them.
