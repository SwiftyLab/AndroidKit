[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# API surface, app lifecycle and views

How UIKit's API is generated and filled in, how an app starts and runs on Android's threads, and how views and windows
map to the screen.

On this page:

- [API surface](#api-surface)
- [App lifecycle and threads](#app-lifecycle-and-threads)
- [Views and windows](#views-and-windows)

## API surface

UIKit's whole public API exists, so unchanged code compiles, and no member traps for being unimplemented
(`make coverage` counts them). The few members Android can't do at all are marked unavailable on Android, so
using one is a compile error that says why (see [Limits](limits.md)). When a new SDK adds members, the generator writes them as **stubs** that stop the
app with a message naming the member, e.g. `UIKit: UIView.newMember() is not implemented on Android` (see
`_unimplemented` in [Unimplemented.swift](../../Sources/UIKit/Implemented/Unimplemented.swift)), until they're
written by hand. Members that exist but do less than on iOS are listed in [Limits](limits.md). Optional protocol requirements
that iOS checks with `respondsToSelector:` are called through `_OptionalRequirement.probe` instead.

<details>
<summary>More about API surface</summary>

[UIKitStubGen](../../Tools/UIKitStubGen/Sources/UIKitStubGen/main.swift) builds the surface from symbol graphs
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

</details>

<details>
<summary>The other frameworks</summary>

**The other frameworks** get the same treatment. For each framework module (CoreLocation, AVFoundation, SwiftUI and
the rest; the list is `frameworkModules` in [Frameworks.swift](../../Tools/UIKitStubGen/Sources/UIKitStubGen/Frameworks.swift)),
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
- [Tools/UIKitStubGen/Unavailable](../../Tools/UIKitStubGen/Unavailable/README.md) lists, per module, the API Android can't
  do at all; those generated declarations are marked `@available(Android, unavailable)` with the reason. An entry can
  name another framework's type the module's API uses (Metal's `MTLTexture` in Core Image's), which Android doesn't
  have: the module then declares it as an empty unavailable type, so that API is generated unavailable rather than
  left out. The report lists the entries that matched nothing it wrote, and those a type's entry already covers.

`make stubs MODULES=CoreLocation,MapKit` regenerates only those modules. The report's `framework` lines count, per
module, the iOS symbols, the hand-written ones, the generated ones that work (constants, typealiases, enum cases), the
stubs, the unavailable ones and the skipped ones; `make coverage` prints them as a table under UIKit's line.

</details>

<details>
<summary>Implementing a type</summary>

**Implementing a type:**

1. Move it into a file under `Sources/UIKit/Implemented`, starting from its generated declaration.
2. Write the members you implement.
3. Add an empty `// MARK: @generated stubs begin <Type>` / `// MARK: @generated stubs end` region inside
   the class body (see `UILabel.swift`).
4. Run `make stubs`. The generator leaves out what you wrote, drops the type from `Generated/`, and puts
   the remaining stubs into your region, where subclasses can still override them. Hand-written structs
   and enums without a region get their stubs in an extension.
5. Run `make build test` and commit the regenerated files with your change.

</details>

<details>
<summary>Main-actor isolation</summary>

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

</details>

<details>
<summary>Sendable types</summary>

**Sendable types:** as on iOS, `UIColor` and `UIFont` are `Sendable` (`@unchecked`: neither changes once made), so
Swift 6 code can keep them in `Sendable` enums and in static constants.

</details>

## App lifecycle and threads

The manifest's activity is `android.app.NativeActivity`, or AndroidKit's `UIKitActivity` subclass of it,
which HelloUIKit uses so URLs opened while it runs reach it (see [System and environment](services.md#system-and-environment)).

<details>
<summary>More about App lifecycle and threads</summary>

`hasCode="true"` is only for that class and the other helpers of [Android/java](../../Android/java) in
`classes.dex`; plain NativeActivity with `hasCode="false"` still works, without them. The activity loads
`lib/arm64-v8a/libmain.so`, which is the app, linked as a shared library (see the example's
[Package.swift](../../Examples/HelloUIKit/Package.swift)). `ANativeActivity_onCreate` in
[ndk.c](../../Sources/CAndroidNDK/ndk.c) calls the app's `main()`, which `@main` on the app delegate generates.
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

</details>

<details>
<summary>Startup</summary>

**Startup.** A cold start of a release build of HelloUIKit on the emulator (Android 16, one CPU) takes 0.25 to 1 s of
main-thread CPU, with how fast the host runs the emulator at the time. About a fifth goes to Android starting the
activity and loading the libraries, over a third to the first Auto Layout pass, a fifth to drawing the layers, and the
rest to launch code, setting up Vulkan and presenting (creating the pipeline takes a few milliseconds, so there's no
pipeline cache). The time on the clock varies more, from 0.3 s to over 2 s on the same build. The first launch after an
install takes about 0.3 s longer than later ones.

</details>

<details>
<summary>Staying responsive</summary>

**Staying responsive.** "App isn't responding" means the main thread didn't handle input for 5 s. Drawing a frame with
Vulkan, or rebuilding its swapchain, gives up after a limit (see [Rendering](rendering.md#rendering)); tearing the renderer down
with its window (`vkDeviceWaitIdle`) and the software renderer (`ANativeWindow_lock`) still wait without one. The text
controls ask for the keyboard's and the spell checker's languages on background queues, as Android's system services
can take seconds to answer while the system is busy, and the edit menu shows without spelling corrections when the
spell checker takes over a second. An app's own calls to `UITextChecker` and `UITextInputMode.activeInputModes` wait
for the answer, as their results are returned directly. Single system calls, such as showing the keyboard or reading
the clipboard's description and the accessibility settings when the window gains focus, are still made on the main
thread.

</details>

## Views and windows

Snapshots, motion effects, hover, appearance proxies, windows and drawing, each as close to iOS as Android allows.

<details>
<summary>More about Views and windows</summary>

- **Snapshots** (`snapshotView(afterScreenUpdates:)`, `resizableSnapshotView(from:…)`,
  `drawHierarchy(in:afterScreenUpdates:)`) render the layer tree through the software compositor, so they
  match what's on screen. **Corners**: `cornerConfiguration` with fixed, capsule and container-concentric
  radii, and `UIShape`s for hover styles and pointer shapes ([UIShape.swift](../../Sources/UIKit/Implemented/Views/UIShape.swift)).
- **Motion effects** ([UIMotionEffect.swift](../../Sources/UIKit/Implemented/Views/UIMotionEffect.swift)) read the
  accelerometer through `ASensorManager` (Reduce Motion turns them off) and offset the layers' presented
  values, so parallax doesn't touch the model. The same sensor detects shakes: the key window's responder
  chain gets `motionBegan`/`motionEnded(.motionShake)`, and with `applicationSupportsShakeToEdit` an undo
  manager with something to undo offers Undo and Redo in an alert. On the emulator, use Extended controls
  > Virtual sensors to tilt or shake it.
- **Hover** ([UIHover.swift](../../Sources/UIKit/Implemented/Views/UIHover.swift)): a mouse or a hovering stylus
  drives `UIHoverGestureRecognizer`, hover styles (highlight and lift), pointer interactions' regions and
  styles, and tool tips (`toolTip`, `UIToolTipInteraction`) after the pointer rests for 0.6 s. The mouse wheel scrolls
  the innermost scroll view under the pointer with room left. A stylus
  touch reports `altitudeAngle` and `azimuthAngle(in:)` from Android's tilt and orientation.
- **Appearance proxies** ([Appearance.swift](../../Sources/UIKit/Implemented/Views/Appearance.swift)): `appearance()`,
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

</details>
