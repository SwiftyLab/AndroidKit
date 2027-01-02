# Example apps

HelloUIKit has a UIKit demo per area, a demo of each other framework, and checks that try the frameworks' round trips
through Android on a device. [EmulatorTests](#emulator-tests) runs automated checks and compares screenshots in CI.

## What's here

The repo holds the Swift package (`Package.swift`, with the products `UIKit` and `UIKitThemes` and those of the
other frameworks above) and an example app,
[Examples/HelloUIKit](../Examples/HelloUIKit), whose code is plain UIKit and which `make run` installs and
launches on an emulator or device as `com.soumyamahunt.hellouikit`.

<details>
<summary>HelloUIKit's demos, search and checks</summary>

HelloUIKit's home screen ([HomeViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/HomeViewController.swift))
is a scroll view laid out with Auto Layout. It shows a card you can drag and tap (with a "Move back" custom
action for TalkBack), a "Show details" button that pushes a detail screen, and a "More demos" list that opens
each demo, one view controller per file in [Sources/HelloUIKit](../Examples/HelloUIKit/Sources/HelloUIKit).

The search bar above it finds a demo by its name or description, a framework demo or its group, a check, or a
section or row on a UIKit demo: a section heading, a label, a button's title, or a table's header or row. Choosing a
result opens its page as the list would, then scrolls to the section or row, flashes a highlight over it and moves
TalkBack's focus to it. The pages' sections and rows come from making each UIKit demo off screen the first time
search is used, a page at a time, and reading its labels (those with the header trait start a section), buttons and
table data sources ([Search](../Examples/HelloUIKit/Sources/HelloUIKit/Search)). The demos:

| Demo | What it shows |
| --- | --- |
| Auto Layout | Constraints, stack views, baseline alignment and animated constraint changes. |
| Scroll view | Flinging, bouncing, a paging strip, a button inside the scroll view, and a text field that stays above the keyboard (`keyboardLayoutGuide`). |
| Text input | Text fields (one secure), a text view, the clipboard, announcements, and the keyboard, safe area and text size as UIKit sees them. |
| TextKit | Text flowing around an exclusion path, an inline image and an inline switch, a list and a table, tab stops, tappable and detected links, and `NSStringDrawingContext` scaling ([TextKitDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/TextKitDemoViewController.swift)). |
| TextKit 2 | A custom document view like Apple's TextKit 2 sample: one view per layout fragment, only for the paragraphs in view, with its own selection, and rendering attributes that highlight a word ([TextKit2DemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/TextKit2DemoViewController.swift)). |
| Text services | Spell checking, find and replace, the formatting panel, a custom `UITextInput` view with selection and the edit menu, a field with its own keyboard (`inputView`), the font picker and a custom edit menu item ([TextServicesDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/TextServicesDemoViewController.swift)). |
| Color emoji | Emoji with `NSShadow`s, in colored and translucent text, over a card with a layer shadow. |
| Grouped table, Plain table | Built-in cell styles, accessories, a checkmark section, a text field in a cell, and 250 reused rows; the plain table pins its section headers. The title counts the cells made. |
| Collection view | A flow-layout grid with pinned section headers that re-flows as the width changes. |
| Controls | Switches, sliders, steppers, segmented controls, page controls, progress and activity indicators, a color well, and buttons in several configurations and system types ([ControlsDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/ControlsDemoViewController.swift)). |
| Pickers | A search bar with scopes filtering a list, a two-component picker view, date pickers in each style and mode, and a calendar view with decorations ([PickersDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/PickersDemoViewController.swift)). |
| Navigation | A large title that collapses over a list, a search controller that filters it, bar button items with a menu, a toolbar, an appearance switch, and a pushed screen whose back button reads "Fruits". It opens full screen in its own navigation controller, with a Close button ([NavigationDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/NavigationDemoViewController.swift)). |
| Containers | A tab bar controller with badges and a navigation stack, one with seven tabs and a More tab, a page view controller with page dots, and a split view controller that collapses when upright ([ContainersDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/ContainersDemoViewController.swift)). |
| Presentation | Sheets with detents, popovers, alerts and action sheets, and custom and interactive transitions ([PresentationDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/PresentationDemoViewController.swift)). |
| App controllers | The status bar and immersive mode, a storyboard registered in code with a segue, the color picker from a color well, a popover with its own background, bar button badges, a panel themed by appearance proxies, and keyboard shortcuts (hold Ctrl to list them) ([AppControllersDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/AppControllersDemoViewController.swift)). |
| Documents | Opening and saving files, the document browser, the photo picker and camera, saving to Photos, making and printing a PDF, sharing, a paste control, a local notification and a web view ([DocumentsDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/DocumentsDemoViewController.swift)). |
| Animation | Springs, keyframes, view transitions, a blur, property animators, layer animations and UIKit Dynamics ([AnimationDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/AnimationDemoViewController.swift)). |
| Interaction | Gestures with a live readout, context and button menus, the edit menu on text, haptics and keyboard shortcuts ([InteractionDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/InteractionDemoViewController.swift)). |
| Accessibility | The live status of every accessibility setting, an announcement that reports when it finishes, a card with custom actions and a heading rotor (TalkBack lists it as "Next Headings" and "Previous Headings" actions), a spelled-out attributed label, toolbar buttons that show the large content viewer at accessibility text sizes, and two focus groups of tiles that a hardware keyboard moves through with Tab and the arrows ([AccessibilityDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/AccessibilityDemoViewController.swift)). |
| Lists | Compositional-layout lists with list cells and accessories, swipe actions, editing, pull to refresh and content-unavailable views ([ListsDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/ListsDemoViewController.swift)). |
| Drag and drop | Dragging letters between two grids and a table, a spring-loaded folder, dragging selected text, selecting dots with a mouse band, a grid pinched between two layouts, an auto-advancing page control, a slider with ticks and search suggestions ([DragDropDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/DragDropDemoViewController.swift)). |
| Views | Snapshots, parallax, hover effects, corners and shapes, windows at two levels, shake to undo and tint dimming ([ViewsDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/ViewsDemoViewController.swift)). |
| System | The device, screen and traits, dark mode, SF Symbols, orientation and opening URLs ([SystemDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/SystemDemoViewController.swift)). |
| Frameworks | A demo of each framework other than UIKit, in groups: maps, location, SwiftUI, media, contacts, photos, web views, the keychain, Play libraries and the rest ([Frameworks](../Examples/HelloUIKit/Sources/HelloUIKit/Frameworks)). |
| Checks | The frameworks' round trips through Android, each with its last result (below). |
| Theme | Switches the whole app between iOS's look, Material (also in a few seed colors), the phone makers' presets and the one for this device, with or without the device's own colors, in light and dark, over sample text, colors, buttons and a switch. Android only ([ThemeDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/ThemeDemoViewController.swift)). |

The code also compiles on iOS: Android-only bits (closure-based gesture recognizers instead of selectors)
sit behind `#if os(Android)`.

The Checks screen ([Checks](../Examples/HelloUIKit/Sources/HelloUIKit/Checks)) is a smoke test of the other
frameworks on a device, written as plain iOS code: a list of checks, each of which logs one line per step to logcat
under the `HelloUIKit` tag (`[smoke] <check> PASS|FAIL|INFO <detail>`) and shows its last result in its row. The app's
[manifest](../Examples/HelloUIKit/Android/AndroidManifest.xml) declares what those frameworks need. `make run` (or
`PACKAGING=gradle`) builds, installs and launches the app, and `adb logcat -s HelloUIKit` shows the results. At
launch the app logs `launch INFO launched` and checks that every framework links (`linked PASS`). The first time
the Checks screen opens, it runs the checks that ask for nothing: OSLog and
`os_log`, CryptoKit's and CommonCrypto's SHA-256 and AES-GCM, `Locale.current` (which fails when its region is the
World, `001`), a keychain item written at each launch and read at the
next (so a second launch shows that items survive a restart), `NWPathMonitor`, a `URLSession` request and `AVPlayer`
playing a tone it writes as a WAV file. The others run when tapped, or from adb with
`adb shell am start -a android.intent.action.VIEW -d hellouikit://run/<check>`, which opens the Checks screen:

| Check | What it does |
| --- | --- |
| `location` | Asks for when-in-use authorization, calls `requestLocation()` and reverse geocodes the result. On the emulator, set the location first with `adb emu geo fix <longitude> <latitude>`. |
| `notifications` | Asks to post notifications, sets a category with an action and schedules a notification five seconds out; `willPresent` and `didReceive` (the action, a tap, or a tap that launches the app) are logged. |
| `webkit` | A `WKWebView` loads HTML whose inline script posts to a script message handler, then `evaluateJavaScript` reads the page back. `hellouikit://run/webkit?url=<URL>` loads that page instead and logs whether it loads or fails (a device that doesn't trust the server's certificate fails it). |
| `safari` | Presents `SFSafariViewController` and logs `safariViewControllerDidFinish`. |
| `map` | An `MKMapView` with a pin, logging when its tiles load or fail. `hellouikit://run/map?tiles=<URL template>` uses another tile server, such as one on the development machine (`http://10.0.2.2:<port>/{z}/{x}/{y}.png` from the emulator). |
| `swiftui` | A `UIHostingController` whose `@State` counter changes by itself three times and then with each tap. |
| `photos`, `imagepicker` | Asks for the photo library and opens `PHPickerViewController`, loading the picked image; opens `UIImagePickerController`. |
| `avkit` | Presents `AVPlayerViewController` playing the tone. |

</details>

## Emulator tests

With a running API 36 Google APIs phone emulator, JDK 17 or newer on `PATH` and the
[build container](getting-started.md#toolchain-setup-macos), run `make api-tests` for package tests and
`make e2e` for the app. CI runs them in parallel on separate emulators. Set `DEVICE=emulator-5556` to pick
another emulator. Use `ANDROID_ARCH=x86_64` for an x86_64 system image, as CI does. The default is arm64.
`make api-tests-run` and `make e2e-run` reuse the last test executable and APK respectively.

<details>
<summary>Package tests and coverage</summary>

`make api-tests-build` cross-compiles SwiftPM's test executable with LLVM coverage. The
[device runner](../Scripts/run-device-tests.sh) copies the executable and its libraries to a temporary
directory on the emulator, uses Android's fonts and runs XCTest and Swift Testing there. Tests run
serially to limit memory use. The directory is removed on exit. The five macro expansion test targets
run on the Linux compiler host. Calls marked unavailable on Android stay in host tests.

For the bitmap glyph test on images with outline emoji, place a CBDT build of Noto Color Emoji
in `build/fonts/NotoColorEmoji-CBDT.ttf`. The device runner copies this optional fixture alongside
the system font without replacing it. Both the device and Linux tests use the same fixture path.

The shell process has no activity or Java VM. Tests using a headless platform or fake services still
use those fixtures. Android-only tests also pass partial camera, media, calendar, web history,
speech and discovery responses through the same decoders that read the Java services' JSON.
The runner isolates two tests that supply temporary JNI function tables. The Swift Testing process
(`jni-lifecycle`) delivers callbacks and checks how services recover from rejected calls, including
storage failures during reads and writes. It also tests overlapping OSLog captures whose scopes
end out of order, so any stale capture state expires before other logging tests run.
A synchronous XCTest process (`jni-main`) checks how the
eSIM service caches a failed lookup on the original process thread. Each process writes its own
`.log` and `.profraw` files. Its cached class references expire with the process.
The APK separately exercises the real platform, including signing and key agreement
with Android Keystore and importing a PKCS#12 identity with both correct and incorrect passwords.
The host runner uses the JDK's keytool to generate a temporary certificate for 127.0.0.1. The test app
trusts that certificate in its own process and exchanges binary data over a TLS loopback socket.
On the recovery launch, the app reopens its encrypted keychain and signs a new message with a
permanent Android Keystore key. It checks the signature against the original public key, removes
both entries and reopens the opaque CryptoKit references from the test app's preferences.

Look in `build/api-results` or the `emulator-api-results` CI artifact for the suite logs, `coverage.txt`
by file and `targets.txt` by source directory. Open `html/index.html` to see the lines each test run reached
and the lines still missing coverage. The runner fails if a device test target or instrumented
source target has no executed functions, except for AndroidJNIServices, NDKPlatform and VulkanRenderer.
Those three run in the APK, which checks Java services and verifies that the NDK presenter uses Vulkan
throughout the UI tests.

After both runs on the same revision and architecture, use `make e2e-coverage`. The test APK is debuggable
so the runner can read the main and recovery profiles with `run-as`. The [report script](../Scripts/report-device-coverage.sh)
merges them with all four package test profiles and uses the test executable's coverage maps. The combined
check requires activity coverage too. CI uploads the combined `build/device-coverage/coverage.lcov` to
[Codecov](https://app.codecov.io/gh/SwiftyLab/AndroidKit) using GitHub OIDC. Pull requests from forks and
Dependabot get no OIDC token, so for them CI skips the upload and keeps the report in the `device-coverage` artifact.

Open `build/device-coverage/html/index.html` or download the `device-coverage` CI artifact.
Start with `targets.txt` for module totals, then `coverage.txt` for files
and `uncovered.txt` for source locations. The number in brackets counts uncalled function
instantiations that start on that line. These add up to the missed instantiations column in `coverage.txt`.
For reached and total instantiations by module, see `instantiations.txt`. It separates implicit and
explicit closures by their demangled Swift names. Other entries include accessors and functions.
Without a demangler the report lists unclassified totals. Both hit and missed counts must agree with LLVM.
One generic function can have multiple instantiations. Accessors and closures can share a line.
Use `uncovered-functions.txt` to distinguish them. Each row gives the source location, the display name
(demangled when Swift is available) and the original LLVM symbol, separated by tabs. The merge fails if
the row count differs from LLVM's missed instantiation total. The list includes implicit closures and
deliberate traps, so check the source before exercising a missed function.

For public Swift APIs, start with `public-api-gaps.txt`. Each row names a function or accessor with
zero calls and points to its declaration. `public-api.txt` counts a declaration once per source target,
as covered only when every matching LLVM counter was hit. This measures execution. Use the tests to check
what they assert and the LLVM report for internal code and C functions.

`public-api-skipped.txt` lists mapped declarations whose bodies immediately trap or contain an empty
switch over an uninhabited type. These are excluded from the public API percentage. Conditional failures
remain in scope, and the raw LLVM reports retain all counters.

`make api-tests-build` runs `make api-tests-index` on the compiled Android modules. The
[indexer](../Scripts/device-api.py) collects public functions, initializers, subscripts and properties
from Swift symbol graphs, skipping generated files. The builder uses its own SwiftParser and SwiftSyntax
libraries to distinguish stored bindings from computed properties by source position. The indexer checks
protocol requirements using symbol graph relationships. It matches LLVM names for allocating and
generic initializers, reads, writes, modifications, property observers and initial values. For a closure
literal assigned to a property it tracks the callback or immediately invoked initializer separately.
Matching uses symbol identifiers. Sharing a line with a covered declaration gives no credit.

`public-api-audit.txt` lists the source location, name, declaration kind, counter hits and Swift symbol
identifier for each graph entry. An initial value hit only proves initialization. A protocol extension
can appear on several conformers. Entries with the same underlying identifier and source location count
once in the totals. `public-api-unmapped.txt` lists declarations without counters by kind, outside the
percentage. Constants, stored variables and protocol requirements often have no instrumented body.
Check `public-api-unresolved.txt` for any other unmapped declarations. Run
`python3 Scripts/test-device-api.py` to test the reporting rules.

Some mapped counters can stay at zero even after testing the public behavior. For example,
`AttributedString` uses key paths for its attributes. Android Foundation provides no public instances of
`AttributeScopes`, `AttributeDynamicLookup` or `AttributeScopes.FoundationAttributes` on which to call the
getters directly. The `UICollectionViewController` default for an index title also stays in the report.
It traps without an implementation, and the optional requirement probe cannot return an `IndexPath`
on this SDK. Keep these counters visible when reviewing the gaps after a toolchain update.

The totals cover instrumented package sources, excluding generated declarations in Generated folders,
third-party sources, compiler plugins, the example and test code. A dash means LLVM found no counters
for that metric. A function hit records execution. It cannot establish that all behaviors of a public API
were checked. Some paths deliberately trap, such as the body of a primitive SwiftUI view.

</details>

<details>
<summary>What runs and how to update screenshots</summary>

[The test APK](../Examples/EmulatorTests) runs a check for each library product and supporting modules
including CoreData, CoreText and QuartzCore. It uses the Android services installed at launch. For example,
it writes and reads a keychain item, loads a local page in WebKit and reads its DOM, and filters pixels drawn by
OpenGL ES. No accounts, permission dialogs or external servers are needed. Frameworks that require external
providers exercise their default unavailable behavior or a local provider. The test APK uses its own
[activity](../Examples/EmulatorTests/Android/java/TestActivity.java) to reject outgoing intents, including
those launched through fragments. This exercises the missing-handler paths for pickers, editors, sharing
and composers without leaving the test app. For selected requests, the activity returns a cancellation
or a local document URI. The importer reads the file through the app's private content provider and
the test checks the copied bytes. The permission-denial checks use the test manifest's lack
of contacts, calendar and location permissions. The renderer recovery launch uses an in-memory provider
with synthetic events, reminders, attendees, contacts, groups and media metadata. It adds, edits,
reads back and deletes a contact group, an event and a calendar within the same provider. Only the
synchronous checks get simulated write access. The calendar editor checks for a new event on its worker
thread using a separate in-memory query. A private picker provider returns one selected contact without
granting directory access. A private activity alias lets mail drafts resolve even on images with no mail app.
The activity intercepts the draft, verifies its contents and returns a cancellation. The test also checks
that a low-memory warning reaches the app delegate.
The main launch schedules both a local reminder and a UserNotifications request. The activity sends
their pending broadcasts directly to check foreground delivery without waiting for the alarms. A test
action sent to the same receiver checks the response payload. The runner enables accessibility and input-method
logging for startup and restores the original debug properties after the first screen.
The APK includes a small bundle fixture to compare a raw asset with the installed resource and
check localized string lookup through `Bundle.main`. Two source data models define the same entity
with different attributes. Named containers select a single model and the test verifies that the
ambiguous merge fails. A second coordinator reads back the SQLite store made with the selected model.

The activity also sends input through Android’s `InputConnection` to a UIKit text field, checks dynamic
shortcuts and uses the accessibility node provider to edit text, scroll and activate custom actions.
It replays audio route, media library, Picture in Picture and connectivity callbacks through JNI. The
test verifies notification order, observer removal and suppression of duplicate network changes.
Synthetic battery broadcasts cover missing values and a partially charged, unplugged device.
The battery test advances the next monitor poll and checks that a broadcast without extras clears
the previous level and state. An activity-local configuration checks bold text without changing the
device's display settings.
The editor keeps focus and its edited text across a configuration change. A private broadcast delivers queued
region crossings while the app lacks location permission. The recovery checks exercise both activity
recreation and a new activity attaching before its predecessor is destroyed.

CI sets `ANDROIDKIT_SILENT_INPUT=1` only on the disposable emulator started with `-no-audio`.
The host grants the test APK recording permission for the recovery launch and revokes it afterward.
The app checks input tap timestamps, a 2,400-frame WAV file and the recording delegate's error callback
when the output closes early. It removes the temporary files. Leave this option unset on emulators
that can receive host microphone input.

CI sets `ANDROIDKIT_ISOLATED_CLIPBOARD=1` on a fresh emulator to test mixed text and URL clips.
Use this option only on a disposable emulator without host clipboard sharing. The activity checks
that it has focus and that the clipboard is empty before writing. It clears the test clip before returning.
The host checks the colors of two overlapping Vulkan textures before and after their pixels change
at the same size. Both frames use the same texture IDs and omit an explicit clip.
The offline WebKit page loads a script through a custom URL scheme and returns a dialog response through
a script message. The activity also replays missing callback fields to check the default navigation,
dialog and URL scheme responses. [Android service payload tests](../Tests/AndroidJNIServicesTests) run in the device
test executable with synthetic contact, document, location, camera and spelling data.

[The host runner](../Scripts/EmulatorTests.java) installs the APK, clears its test data and temporarily sets the emulator to 720 × 1280
pixels at 320 dpi. It records the display overrides, debug properties and permission grants it changes, and
puts them back when it finishes, fails or is interrupted with Ctrl-C (a shutdown hook), so a developer's emulator
is left as it was. It also enlarges logcat's buffer and clears it first, so no event scrolls out during the run. It reads the app's logcat events,
checks the root manifest, public UIControl hierarchy and implemented public UIViewController hierarchy,
and drives taps, swipes, text input and Android Back. The class check includes indirect subclasses
and UIHostingController. Controllers declared only in Generated folders are outside this check.
For each new controller, add an assertion named `Controllers.TypeName` or `TypeName` to the APK.
Before opening the controls, the runner samples both sides of a high-contrast edge through a
`UIVisualEffectView` and checks for a gradual transition within the blur.
The runner also increases the display height while browsing, restores it and compares the resulting screen
to the original snapshot. This exercises Vulkan surface resizing while the activity is running.
After checking the reset screen, the runner presses Home. The app finishes its activity on entering the
background. When the test APK is built for coverage, `applicationWillTerminate` writes the LLVM counters to the
app's cache folder, because Android ends the process without running LLVM's exit handler. The runner waits for
the exit log and the "coverage saved" event before pulling the profile.

The test APK uses no linker wrappers or symbol interposition. A check that needs a failure goes through a seam or a fake service, such as the test activity's permission lookup or the
Vulkan debug properties below.

The package suites also exercise imported values whose Swift type differs from the Foundation
object it bridges to. For example, [ImportedAttachmentTests](../Tests/CoreMediaTests/ImportedAttachmentTests.swift)
enumerates attachment keys from a custom dictionary and checks the fields after converting to
a ready sample buffer. Passing a plain Swift string would bypass the NSString conversion.

CI enables `VALIDATION=1` for the test APK and the host runner. The APK carries the Khronos layer
for the selected Android architecture. The runner checks both launches for layer activation and
validation errors.

The recovery launch sets `debug.uikit.vulkan.skip_every` and `debug.uikit.vulkan.fail_after`
to simulate a skipped frame followed by device loss. The runner samples pixels inside and outside a
multisampled OpenGL panel as it expands and disappears over a software-rendered control.
The test activity simulates a system discard by reporting `isFinishing() == false` during one teardown.
The app checks that the native host releases its window and services, and requests a frame before
the next activity attaches. The runner verifies that the original screen survives, recreates the
activity with frame timing enabled and opens another instance in the same process. The replacements
run without Java services. A repeated letter from the input method and a function key exercise the
native keyboard layout. On emulators that support mouse wheel input, it
scrolls in both directions and checks the resulting colors. It restores each debug property after the check.
The app checks UIKit control events, text editing, date and wheel selection, pass buttons and pull-to-refresh.
It also exercises SwiftUI bindings, forms, lists, tables and accessibility, and UIKit navigation, drawing,
documents, sharing, drag and drop and media. Some checks drive mounted views directly, including text edits
that would otherwise depend on the installed keyboard. The runner searches a table, opens a detail,
switches tabs, pushes a pass that hides the tab bar, then returns with Android Back and the navigation
bar back button. It checks the independent stacks, selected row, badge and restored screens.
A workshop feed then mirrors a busy discovery screen: pages switched from a pill strip or by swiping, each a
compositional layout fed by a diffable data source, with a paging carousel that scales its cards from
`visibleItemsInvalidationHandler`, filter chips, pinned headers and an empty page pulled to refresh. A
filters sheet in a custom presentation controller dims the feed, keeps a live count on its apply button,
expands a section by changing the snapshot and dismisses on a tap outside. A studio page stacks child
view controllers in a scroll view, fades in a bar, pins anchor tabs under it and centers a chosen time. A
booking sheet with a custom detent and grabber picks guests and a time, and is dragged away and reopened.
The workshop booking checks filtering, the disabled
submit button, returning to filtered results, choosing a time, confirming and starting over. A failed check,
missing event, process exit or snapshot mismatch fails the run. When adding a product, add its dependency
and a check in the test app.

The runner waits for consecutive matching frames, excluding the top 64 and bottom 96 pixels for system bars.
It compares the result to the [reference PNGs](../Examples/EmulatorTests/Snapshots). More than 0.1% of pixels
differing by over 12 levels in any RGB channel fails the comparison. Inspect the captures, highlighted differences
and suite log in `build/emulator-tests` or CI's `emulator-ui-results` artifact. For an intentional change, run
`make e2e RECORD=1` locally, inspect all reference PNGs, then run `make e2e-run` to check the new references.
CI always compares and never records. CI renders on an x86_64 image: before merging new references recorded on an
arm64 emulator, check them against the captures in a CI run's `emulator-ui-results` artifact, and record from that
artifact when they differ.

</details>
