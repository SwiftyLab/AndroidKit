[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# JNI services, system and environment

Documents, printing and notifications, the Android services UIKit reaches through JNI, and what UIKit reports about
the device and its environment.

On this page:

- [Documents, printing and notifications](#documents-printing-and-notifications)
- [Java services through JNI](#java-services-through-jni)
- [System and environment](#system-and-environment)

## Documents, printing and notifications

[DocumentServices.swift](../../Sources/UIKitPlatform/DocumentServices.swift) is the interface; on Android
[Documents.swift](../../Sources/AndroidJNIServices/Documents.swift) drives the Java helpers in `Android/java`, which
start system activities for their results from a headless fragment. Without them (or in tests) each API
fails the way iOS does when the feature is missing: pickers cancel, printing reports `.notAvailable`.
`HelloUIKit`'s `DocumentsDemoViewController` shows each of these.

<details>
<summary>More about Documents, printing and notifications</summary>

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
  `CGContext` draws into a PDF 1.4 file ([PDFWriter.swift](../../Sources/UIKit/Implemented/Printing/PDFWriter.swift)):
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
  `UNUserNotificationCenter` is the UserNotifications module's (see [UserNotifications](../frameworks/usernotifications.md)).
- **Web views.** `UIWebView` places an Android `WebView` in a panel window over its frame, kept in step as it
  moves, and hidden while it's off screen or under a presented view controller. The delegate gets
  `shouldStartLoadWith`, start, finish and failure (as `NSURLError` codes). A touched web view has the key focus,
  and passes Back, the key and the gesture, on to the app rather than going back in the page's history.

The app's manifest needs the helpers' components and permissions, as the example's
[manifest](../../Examples/HelloUIKit/Android/AndroidManifest.xml) has them: the `UIKitFileProvider` provider with
the authority `<package>.uikit.files` and `grantUriPermissions`, the `UIKitNotificationReceiver` receiver,
`POST_NOTIFICATIONS`, and `INTERNET` for web views (and see [UserNotifications](../frameworks/usernotifications.md) for location
triggers and the app's notification settings).

</details>

## Java services through JNI

The services only Android's Java offers (insets, the keyboard, the clipboard and more), called through JNI.

<details>
<summary>More about Java services through JNI</summary>

Some things Android offers only in Java. [AndroidJNIServices](../../Sources/AndroidJNIServices) calls those APIs
through JNI, on the activity object and `JavaVM` from `ANativeActivity`, so they need no Java code of
their own (the bridges and helpers in [Android/java](../../Android/java) are the exceptions). NDKPlatform installs it by default through `NDKPlatform.servicesFactory`, and UIKit
reaches it through the `PlatformServices` protocols in
[Services.swift](../../Sources/UIKitPlatform/Services.swift). It makes the services on first use, which is as
UIKit launches. To run on the NDK alone, set `NDKPlatform.servicesFactory = nil` before then, e.g. in the
app delegate's initializer. Each service then falls back as described below. All calls run on the main
thread (spell checks, and reading the keyboard's and the spell checker's languages, also run on background
threads), cache classes and method IDs as global references, free local references in local frames, and
log and clear every Java exception. Services that hold an activity keep one instance for it in a
[`PerActivityCache`](../../Sources/UIKitPlatform/PerActivityCache.swift), which the activity's destruction empties, as a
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
  the user hid it. A text input asked to become first responder before its view is in a window (in a pushed
  screen's `viewDidLoad()` or `viewWillAppear(_:)`) still is when it gets there, and the keyboard shows, as on
  iOS; unlike iOS, `becomeFirstResponder()` returns true at once rather than false. The back gesture hides a
  showing keyboard instead of going back. Android 13 and later
  ignore `ANativeActivity_showSoftInput` because NativeActivity's view never takes focus, so the service
  focuses a view and calls `InputMethodManager.showSoftInput`: the text input bridge's view (see
  [Text input](text.md#text-input)), or, without the bridge, NativeActivity's view made focusable. Keys from a
  hardware keyboard reach native code through NativeActivity's input queue. Each key event's text comes from
  `KeyEvent.getUnicodeChar` with the sending device's key map, and dead keys combine. Without the service,
  a US layout is assumed (`KeyCodes.basicCharacters`). Keys go to UIKit as `UIPress`es, delivered through
  `pressesBegan` / `pressesEnded` up the responder chain from the first responder. A press that no
  responder handles types into a `UIKeyInput` first responder: text through `insertText`, Delete through
  `deleteBackward()`, Enter as `"\n"`. Soft keyboard keys only type, and unhandled keys (volume) go back to
  the system. [`UITextField`](../../Sources/UIKit/Implemented/Controls/UITextField.swift) and
  [`UITextView`](../../Sources/UIKit/Implemented/Views/UITextView.swift) edit through a shared editor in
  [TextEditing.swift](../../Sources/UIKit/Implemented/Text/TextEditing.swift), with a caret, selection (tap, drag,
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
  ([TextFormattingUndo.swift](../../Sources/UIKit/Implemented/Text/TextFormattingUndo.swift)). The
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
  `concealed` items are copied without Android's sensitive-content flag.
- **Haptics.** The feedback generators call the decor view's `performHapticFeedback`, or the `Vibrator`
  when that's refused (see [Menus and interactions](layout-and-gestures.md#menus-and-interactions)). Without the service they do
  nothing.
- **System.** [System.swift](../../Sources/AndroidJNIServices/System.swift) is the `SystemService` behind
  `UIDevice`, `UIScreen` and `UIApplication` (see [SystemService.swift](../../Sources/UIKitPlatform/SystemService.swift)):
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
  [UIFontMetrics.swift](../../Sources/UIKit/Implemented/Graphics/UIFontMetrics.swift)). Table cells' and
  header-footer views' built-in labels and list content configurations adjust by default, as on iOS.
  `traitCollectionDidChange(_:)` then reaches every view controller and view in the windows (views out of a
  window at the time hear when they come back, so a list behind a pushed screen re-measures its rows), and the change
  posts UIKit's status notifications and `UIContentSizeCategory.didChangeNotification`. The other statuses
  come from the same service ([AccessibilityStatus.swift](../../Sources/AndroidJNIServices/AccessibilityStatus.swift)),
  listed under Accessibility below. A button with an image and no title or label reads its catalog image's name,
  underscores as spaces, as iOS does; iOS's accessibility runtime may rewrite other names (camel case, symbols)
  in ways it doesn't, so give such buttons a label to be sure what both read.

</details>

## System and environment

What UIKit reports about the device, the screen, traits, the app and its scenes, state restoration, and fonts and
images.

<details>
<summary>More about System and environment</summary>

- **Device and screen.** [UIDevice](../../Sources/UIKit/Implemented/App/UIDevice.swift) reports `systemName`
  "Android", the model and version, an `identifierForVendor` kept in the app's files directory, battery
  level and state with their notifications (read once a minute and on resume while monitoring), and an
  `orientation` that follows the display's rotation (there's no sensor reading, so no face up or down).
  [UIScreen](../../Sources/UIKit/Implemented/App/UIScreen.swift) adds `brightness`, `maximumFramesPerSecond`,
  `nativeBounds`, the coordinate spaces, `displayLink` and `snapshotView`.
- **Traits.** [UITraitCollection](../../Sources/UIKit/Implemented/Views/UITraitCollection.swift) holds every
  system trait and custom `UITraitDefinition`s; [UITraits.swift](../../Sources/UIKit/Implemented/Views/UITraits.swift)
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
  [UIKitActivity](../../Android/java/com/soumyamahunt/androidkit/UIKitActivity.java) as the manifest's activity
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
  `registerForRemoteNotifications()` registers with the push service in `RemotePush.provider` (see
  [UserNotifications](../frameworks/usernotifications.md)), and without one reports `didFailToRegisterForRemoteNotificationsWithError`.
- **State restoration.** When the app goes to the background, the scene delegate's
  `stateRestorationActivity(for:)` (a property-list `NSUserActivity`) and, if the app delegate opts in, the
  `encodeRestorableState(with:)` of view controllers with restoration identifiers are saved in the files
  directory, and handed back at the next launch (`session.stateRestorationActivity`,
  `scene(_:restoreInteractionStateWith:)`, `decodeRestorableState(with:)`); see
  [UIStateRestoration.swift](../../Sources/UIKit/Implemented/App/UIStateRestoration.swift). Closing the app with
  back discards them, as swiping it away does on iOS.
- **Fonts and images.** [UIFontDescriptor](../../Sources/UIKit/Implemented/Graphics/UIFontDescriptor.swift)
  matches the system's faces by family, face, traits and design. `UIImage(systemName:)` draws about 100 line
  symbols of UIKit's own ([UIImage+Symbols.swift](../../Sources/UIKit/Implemented/Graphics/UIImage+Symbols.swift),
  not Apple's artwork) at the configuration's size, weight and scale, as template images; other names are
  nil. `pngData()` and `jpegData(compressionQuality:)` use `AndroidBitmap_compress`. Image views draw
  resizable images as nine slices, play animated images, and pick a `UIImageAsset`'s variant (an asset
  catalog's dark appearance) for their traits. `UIDocument` reads and writes one file, with autosave.

</details>
