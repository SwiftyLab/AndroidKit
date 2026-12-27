# Example apps

The two example apps: HelloUIKit, plain UIKit code with a demo per area, and FrameworksDemo, a smoke test of the other
frameworks on a device.

## What's here

The repo holds the Swift package (`Package.swift`, with the products `UIKit` and `UIKitThemes` and those of the
other frameworks above) and an example app,
[Examples/HelloUIKit](../Examples/HelloUIKit), whose code is plain UIKit and which `make run` installs and
launches on an emulator or device as `com.soumyamahunt.hellouikit`.

<details>
<summary>HelloUIKit's demos and FrameworksDemo's checks</summary>

HelloUIKit's home screen ([HomeViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/HomeViewController.swift))
is a scroll view laid out with Auto Layout. It shows a card you can drag and tap (with a "Move back" custom
action for TalkBack), a "Show details" button that pushes a detail screen, and a "More demos" list that opens
each demo, one view controller per file in [Sources/HelloUIKit](../Examples/HelloUIKit/Sources/HelloUIKit):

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
| Theme | Switches the whole app between iOS's look, Material (also in a few seed colors), the phone makers' presets and the one for this device, with or without the device's own colors, in light and dark, over sample text, colors, buttons and a switch. Android only ([ThemeDemoViewController.swift](../Examples/HelloUIKit/Sources/HelloUIKit/ThemeDemoViewController.swift)). |

The code also compiles on iOS: Android-only bits (closure-based gesture recognizers instead of selectors)
sit behind `#if os(Android)`.

A second example, [Examples/FrameworksDemo](../Examples/FrameworksDemo) (`com.soumyamahunt.frameworksdemo`), is a smoke
test of the other frameworks on a device, written as plain iOS code: a list of checks, each of which logs one line
per step to logcat under the `FrameworksDemo` tag (`[smoke] <check> PASS|FAIL|INFO <detail>`) and shows its last
result in its row. Its [manifest](../Examples/FrameworksDemo/Android/AndroidManifest.xml) declares what those frameworks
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

</details>
