[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Limits

Where UIKit on Android behaves differently from iOS, or does less. Each item starts with a short title; expand the
list to read them. The other frameworks list their own limits on their pages.

<details>
<summary>Limits (43 items)</summary>

- **No Objective-C runtime.** There's no `#selector`, `@objc` or `perform(_:)`. Target-action works with
  closures (`UIAction`, `addAction(_:for:)`, `CADisplayLink(handler:)`), or with targets that adopt
  `SelectorPerforming` (see [Selector.swift](../../Sources/UIKitFoundationShims/Selector.swift)), which the
  `ObjectiveC` macros write for you (see [ObjectiveC](../frameworks/objectivec.md)). `canPerformAction(_:withSender:)`
  returns true for any `SelectorPerforming` responder, without asking its `responds(to:)`. Key-value observing works
  only for what announces its changes: in UIKit, `UIScrollView`'s (and so table, collection and text views')
  `contentOffset` and `contentSize`; `responds(to:)` on a UIKit view knows only cells' `contentView` and the scroll
  view's offset, size and inset (see [Key-value coding and observing](../frameworks/objectivec.md#key-value-coding-and-observing)).
- **Unavailable on Android.** API that has no Android counterpart at all, and could only stop the app, is marked
  `@available(Android, unavailable, message:)`, so using it is a compile error for Android that says why (on Linux,
  where the tests run, it still compiles). `UndoManager.prepare(withInvocationTarget:)` is one: its proxy needs
  Objective-C message forwarding, so register undo with a closure (`registerUndo(withTarget:handler:)`) or a
  `SelectorPerforming` target. Interface Builder code generation leaves out connections to such members, with a
  warning. Generated stubs for impossible API get the attribute from the lists in
  [Tools/UIKitStubGen/Unavailable](../../Tools/UIKitStubGen/Unavailable).
- **Overrides of `observeValue(forKeyPath:of:change:context:)` are strictly nonisolated.** On iOS, where it's an
  Objective-C method, a main-actor class's override may use the class's own `@MainActor` members in Swift 5 and gets
  only warnings in Swift 6. Here it's a Swift method, so that's an error: wrap the body in `MainActor.assumeIsolated`.
- **App and scene delegates are made with `init(coder:)`.** iOS makes them with `init()` through the Objective-C
  runtime, but a Swift class value can only call a `required` initializer, so a delegate's own `init()` doesn't run
  by itself. A delegate that declares `init()` has to declare the required `init(coder:)` too, and
  [ObjCMigrate](../frameworks/objectivec.md#migrating-objective-c-code) makes Android's copy of it a convenience
  initializer that calls `init()`. Without the migration, have `init(coder:)` call `self.init()` in the same way.
- **No storyboard or nib files.** Storyboards and nibs are compiled to Swift by [IBCodegen](interface-builder.md)
  and registered in code (see [App controllers](navigation-and-presentation.md#app-controllers)), not read from
  compiled files at run time. As on iOS, a missing storyboard, scene, segue or nib stops the app:
  `UINib.instantiate(withOwner:options:)` and `Bundle.loadNibNamed(_:owner:options:)` with a name that isn't
  registered included. The main storyboard (`UIMainStoryboardFile`) loads just after
  `application(_:willFinishLaunchingWithOptions:)`, not before it as on iOS, so the app can register its compiled
  storyboards there.
- **Accessibility gaps.** `accessibilityLanguage` isn't passed on, there's no `RangeInfo` (sliders read a
  percentage), a grid's column count comes from its visible cells, rotors are only custom actions, there's no text
  navigation by character or word, `accessibilityTextualContext`, `accessibilityContainerType` or
  `accessibilityUserInputLabels`, and all assistive services share one focus (so `focusedElement(using:)` is the
  screen reader's for any of them). Android has no setting for reduce transparency, shake to undo, on/off switch
  labels, button shapes or hearing devices, so they're reported off (video autoplay on);
  `accessibilityIgnoresInvertColors` is stored but Android inverts everything. Some status settings are hidden on
  some devices and read as off. Settings are re-read when the app comes back, regains window focus, its
  configuration changes or an accessibility service starts or stops, not the moment they change. Pausing and
  resuming assistive technology does nothing. `accessibilityDragSourceDescriptors` and
  `accessibilityDropPointDescriptors` are kept but not offered to TalkBack. `adb shell input` events skip
  TalkBack's touch exploration; drive it with `adb emu event mouse` instead.
- **Typed notification messages.** A message posted in typed form (`post(_:subject:)`) reaches only typed
  observers, not classic ones. Android's Foundation traps when it delivers a typed message to a catch-all classic
  observer (`addObserver(forName: nil, ...)`), so don't combine the two; and an observer registered by message type
  alone (`for: X.self`) hears UIKit's notifications only once the app has named some message identifier
  (`.keyboardWillShow`), which starts the bridge.
- **Keyboard focus gaps.** Only views and focus guides are traversed (a custom `UIFocusItem` that isn't a view can
  be focused programmatically but arrows don't find it), a path halo uses the path's bounds, `UIFocusMovementHint`s
  are never sent (no touch surface moves focus), and there's no focus sound.
- **Text input gaps.** The input method gets no cursor anchor info (`requestCursorUpdates`), so floating and
  handwriting keyboards don't know where the caret is; extracted-text monitoring and `takeSnapshot` aren't
  supported; rich content (images, stickers) from the keyboard isn't accepted; and `enablesReturnKeyAutomatically`,
  `keyboardAppearance`, `smartQuotesType` and the other traits Android has no counterpart for are ignored.
  `numbersAndPunctuation` and `webSearch` keyboards are the ordinary text keyboard (`webSearch` as a URL). Android
  has no digits-only keyboard: Gboard's number pad also has a minus, comma, period and space key, and UIKit doesn't
  filter what they type. Without the Java bridge (`hasCode="false"`) the input method sends key events only, and
  text committed without key codes is read from private framework fields, which a later Android release may change
  or block. An edit whose range splits an emoji's cluster (between an emoji and its skin-tone modifier) removes the
  whole cluster, as Foundation's attributed strings do on Linux and Android.
- **TextKit 2 gaps.** Layout is synchronous (`layoutQueue` is nil) and horizontal, left to right; the container's
  exclusion paths and line limit are ignored. `usesHyphenation`, `usesFontLeading`,
  `resolvesNaturalAlignmentWithBaseWritingDirection`, `limitsLayoutForSuspiciousContents` and
  `rotatesCoordinateSystemForLayoutOrientation` are stored without effect, `confined` changes nothing with one
  container, and the delegate isn't asked `shouldBreakLineBefore`. A custom `NSTextContentManager` subclass's
  `location(_:offsetBy:)` and `offset(from:to:)` can't be reached (Swift calls the protocol's default through the
  base class), so location math works with `NSTextContentStorage` and its subclasses only. Foundation on Android
  marks `.byWords` and `.bySentences` unavailable: pass `NSString.EnumerationOptions(rawValue: 3)` or `(rawValue:
  4)` to `enumerateSubstrings(from:options:using:)`. A text view on TextKit 2 lays out all its text after an edit
  (its scrollable height needs every line), and tables and text blocks aren't laid out. TextKit 2 objects don't
  decode from archives (`init(coder:)` returns nil).
- **Text services gaps.** Android has no grammar checker (`requestGrammarChecking` finds nothing) or completion
  dictionary (`completions` are learned words and the spell checker's suggestions). Writing Tools
  (`UIWritingToolsCoordinator.isWritingToolsAvailable` is false), Scribble (it never begins), keyboard extensions,
  dictation phrases, the shortcuts bar (`inputAssistantItem` is kept but not shown), password rules, and the system
  dictionary (`dictionaryHasDefinition` is false) aren't available. Formatting lists are typed as text and
  indentation as tabs, formatting styles show their key, as `LocalizedStringResource` has no text here, and the
  font picker ignores language filters.
- **Text view and field gaps.** There are no text replacement suggestions in the edit menu, a non-editable `UITextView` can't be selected, the edit menu doesn't
  follow text that scrolls (it's placed again after the keyboard moves), layout jumps rather than animating with
  the keyboard, and text is laid out left to right only. `textFieldDidEndEditing(_:reason:)` and
  `textFieldDidEndEditing(_:)` are both called.
- **TextKit 1 gaps.** `UITextView()` is on TextKit 1 (`textLayoutManager` is nil) unless you ask for TextKit 2,
  with one selection (`selectedRanges` holds one range). Layout is always contiguous and redone in full after a
  change; there's no hyphenation (`hyphenationFactor` is kept) and no vertical text. Text blocks nest one level
  deep, tables split their width evenly unless columns have widths, and collapsed borders aren't merged.
  `NSTextList.includesTextListMarkers` is false: markers are drawn in the indent, not part of the text. View
  provider classes registered with `registerViewProviderClass(_:forFileType:)` can't be made without the
  Objective-C runtime, so `viewProvider(for:location:textContainer:)` returns nil (with a warning) unless a
  subclass overrides it, and an attachment used more than once hosts its view at its first use. Data detectors find
  web links, email addresses and phone numbers only. A delegate's `primaryActionFor` returning nil can't be told
  apart from not implementing it, so the default action (or `shouldInteractWith`) follows. `fileWrapper(from:)`
  throws (RTFD needs file wrappers) and `data(from:)` writes plain text, HTML and RTF. `init(data:options:documentAttributes:)`
  (and `init(url:...)`) read plain text and HTML, the HTML the way `UIMarkupTextPrintFormatter` does (block and
  inline formatting, lists and entities, in the system font; no CSS, images, tables or link targets), and throw
  `CocoaError(.featureUnsupported)` for RTF and RTFD.
- **The clipboard holds text and URLs.** Images and other data stay in the app. `localOnly` has no effect, and
  `setItemProviders` keeps only what a provider gives right away (registered objects, and data its loaders hand
  back before returning), not representations that load later. Android lets only the focused app read the
  clipboard, and from Android 12 shows a toast when an app reads another app's copy.
- **Control gaps.** The color picker has no eyedropper and no extended-range colors (`supportsEyedropper` and
  `maximumLinearExposure` are kept). The glass button styles are drawn as plain capsules in the iOS theme, a slider's tick titles
  aren't drawn (ticks are dots on the track), and `UIProgressView.observedProgress` is polled every 0.1 s instead
  of observed. `UIRefreshControl` draws its own spinner rather than a `UIActivityIndicatorView`.
- **Few system symbols.** `UIImage(systemName:)` knows the symbols in
  [UIImage+Symbols.swift](../../Sources/UIKit/Implemented/Graphics/UIImage+Symbols.swift), drawn in one color
  (hierarchical, palette and multicolor configurations are kept but not drawn), without variable values; an image
  view's symbol effects move the whole image (see [Symbols](../frameworks/coretext.md#symbols)); other names return nil and log a warning, so menus and bars show only the images they find.
  The layout-direction names (`chevron.forward`, `chevron.backward`) are drawn as in a left-to-right layout,
  without mirroring in a right-to-left one.
- **Interaction gaps.** Menus have no blur, only a solid panel. Pointer styles and accessories are kept but the
  pointer's icon isn't changed (Android's pointer icons need Java), and the pointer is never locked
  (`UIPointerLockState.isLocked` is false). Presses don't reach gesture recognizers (so a recognizer's
  `ignore(_:for:)` for a press does nothing), and there's no main menu bar
  (its key commands work and are listed while Ctrl is held). 3D Touch peeks (`registerForPreviewing`) show as
  context menus on a long press, and `UIPreviewInteraction` never begins. Context menu previews don't support drag
  and drop. A bar button item's menu actions get the item's button as their sender.
- **System gaps.** A URL or shortcut reaches a running app only when the manifest's activity is `UIKitActivity`
  with `launchMode="singleTask"` (plain NativeActivity drops `onNewIntent`, and the default launch mode starts a
  second activity instead). Remote notifications need a push service (`RemotePush.provider`). Alternate icons, extra scenes and HEIF encoding aren't supported,
  the badge number and shortcut icons aren't shown, symbol effects animate only on image views, and battery and orientation
  changes are polled rather than pushed. `canOpenURL` sees only what the manifest's `<queries>` names.
- **Dark mode reaches what resolves dynamic colors.** Views re-resolve their background color and redraw when the
  appearance changes; a color already turned into a `CGColor` (a layer's border, a bar's fixed background, a list
  content image's stroke, an alert button's highlight) stays as it was until the view sets it again in
  `traitCollectionDidChange(_:)`.
- **`Timer` and `RunLoop` don't run.** The main thread runs Android's looper, not a `RunLoop`, so a closure timer
  (`Timer.scheduledTimer(withTimeInterval:repeats:block:)`, or one added to `RunLoop.main`) never fires there. Use
  `DispatchQueue` / `DispatchSourceTimer` or `CADisplayLink` instead. Target-selector timers made on the main thread
  with `ObjectiveC` do fire (see [ObjectiveC](../frameworks/objectivec.md)).
- **Drag and drop gaps.** Drags stay in the app: nothing goes to or comes from other apps, so
  `isRestrictedToDraggingApplication` changes nothing. A move the source doesn't allow becomes a copy. Text lifts
  after 0.3 s, `UIDragInteraction.isEnabledByDefault` is true, as on an iPad (an iPhone starts disabled), so lists'
  `dragInteractionEnabled` starts on. Band selection only follows a mouse (or other indirect pointer), as on iOS.
- **Scroll view gaps.** There's no status-bar tap to scroll to top, `keyboardDismissMode` is stored but unused, and
  `delaysTouchesEnded` isn't implemented yet. Scroll edge effects are drawn only for an edge that has a
  `UIScrollEdgeElementContainerInteraction` (a fade, or a band for `.hard`), as there are no system bars that draw
  their own. `contentAlignmentPoint` and the `transfers…ScrollingToParent` flags are stored but don't change
  scrolling, and `directionalPressGestureRecognizer` never fires.
- **List gaps.** Table row animations other than a fade (`.left`, `.top` and the rest fade too, while other rows
  slide), compositional layouts in right-to-left languages and constraints to a list cell's `separatorLayoutGuide`
  aren't implemented. Nib registrations register the class (there are no nibs), starting a second interactive
  layout transition cancels the first rather than throwing, and the reference data sources trap on identifiers that
  aren't `Hashable`. `contentHuggingElements` is stored but doesn't change the layout. The section index doesn't
  magnify or show a search glyph. A row swiped in an
  inset-grouped list is kept inside its section by covering the margins in the list's background color (lists with
  a background view or a see-through background show the row crossing them), and an inset-grouped table's first
  separator is drawn by its second row. With `separatorInsetReference = .fromAutomaticInsets`, the automatic
  insets are the content view's layout margins (16 pt on each side), not the readable width that
  `cellLayoutMarginsFollowReadableWidth` asks for on wide screens, and the built-in labels don't move with a
  larger `separatorInset` as they do on iOS. A collection view laid out before it had a size (Android lays views
  out at zero size before their real one) invalidates its layout once it has one, even if
  `shouldInvalidateLayout(forBoundsChange:)` says no, so a caching layout doesn't keep zero-size elements; iOS
  doesn't. Cell, header-footer and reusable-view subclasses must override every
  designated initializer of their superclass (`init(style:reuseIdentifier:)` or `init(reuseIdentifier:)`, or
  `init(frame:)`, plus `init(coder:)`) or declare none, so they inherit the `required` initializer registration
  uses. A subclass with only its own designated initializers doesn't compile.
- **Picker and search gaps.** Picker wheels approximate the cylinder with scaling (no 3D perspective) and give no
  haptics. A compact date picker's pop-up is an overlay card in the window, not a real popover, and the inline
  date-and-time picker's time has no keyboard entry. Built-in strings ("Today" in the date-and-time wheels and for
  TalkBack, "Time", "Cancel", "Search", "hours", "min", the wheels' TalkBack names) are English. The search bar and
  a compact date picker's buttons aren't mirrored for right-to-left layouts. Search tokens aren't characters in the
  text: text positions ignore them, `positionOfTokenAtIndex` gives the start of the text, and `textualRange` is all
  of the text. `searchSuggestions` show as a card under the field rather than a menu.
- **Navigation gaps.** A content view's safe area makes room for the fully expanded bar, so it doesn't shrink as a
  large title collapses. Symbol effects (bar button items keep them without animating), `navigationBarMinimization` (stored) and a search controller's scope bar aren't implemented.
  The search controller isn't presented modally, only shown in place, and setting its search bar's `text` in code
  doesn't call the results updater. The edge swipe starts within 44 points of the edge rather than at it, since
  Android's gesture navigation takes the outer edge. Right to left only mirrors the bars: screens still slide in
  from the right, and the edge swipe still starts at the left edge. `init(navigationBarClass:toolbarClass:)` makes
  the custom bars with `init(coder:)` (the only initializer a class value can call), so a subclass whose
  `init(coder:)` traps can't be used there.
- **Container gaps.** Bar backgrounds use a translucent color instead of a blur. `.pageCurl` page view controllers
  slide rather than curl. The More list can't be edited (`customizableViewControllers` is ignored), there's no
  sidebar (`UITabBarController.Sidebar.isAvailable` is false) or tab bar minimizing, and `UITab` view controller
  providers run as soon as the tabs are set rather than when each tab first shows. Split view controllers have no
  interactive column resizing, and `isDoubleSided` is ignored.
- **Appearance proxy gaps.** Recording a setter takes a call in the setter, as there's no Objective-C runtime to
  forward it, so a proxy ignores the appearance properties an app declares in its own subclasses (inherited UIKit
  properties work there), changes made in place to an object read from a proxy, and, apart from `tintColor`, text
  field and text view `font`, `textColor` and `keyboardAppearance`, and `sectionHeaderTopPadding`, properties
  UIKit doesn't mark. A subclass's proxy is made by running its `init(frame:)` (for a bar item, `init(coder:)`),
  so that initializer's side effects happen once more, and a subclass that has neither it nor an inherited one
  stops with Swift's "unimplemented initializer" message. That initializer can use its own class's proxies after
  `super.init`, but not from a `static let` it reads, which would wait for itself. When the light style comes back,
  a view whose dark proxy applied takes the general proxy's value at once; iOS leaves the dark one until the view
  enters a window again. Values are applied when a view enters a window, not when
  it moves between containers within one. Views inside UIKit's own controls keep the colors the control gives them.
  Bar items' vertical background adjustments are stored but not drawn.
- **Presentation gaps.** Sheets, alerts and popovers have no blur (`backgroundEffect` is stored), there's no live
  `UIViewPropertyAnimator` interruption (`interruptibleAnimator(using:)` isn't asked for), no partial curl (it
  covers vertically), flip horizontal is a flat squeeze rather than a 3D turn, and zoom transitions
  (`preferredTransition = .zoom`) apply to presentations, not navigation pushes. Interactive transitions scrub
  `UIView` animations only, not ones added straight to layers. `transitionCoordinator` is nil during the built-in
  navigation slide and in `viewWillAppear(_:)` of a custom navigation transition. The status bar's content color
  follows the top controller's `preferredStatusBarStyle` (through `childForStatusBarStyle`, updated by
  `setNeedsStatusBarAppearanceUpdate()`), its interface style by default, and turns light under a full-height
  sheet; `preferredStatusBarUpdateAnimation` is Android's own. Hiding the status bar can leave the safe area's top
  in place (the display cutout keeps it), and immersive mode shrinks the bottom safe area.
  `viewRespectsSystemMinimumLayoutMargins` is stored but doesn't widen `layoutMargins`.
- **View and window gaps.** `UIPencilInteraction` and its squeeze, tap and hover pose never fire
  (`prefersPencilOnlyDrawing` is false and the preferred actions `.ignore`), and `UIHingeInteraction` never fires:
  as on an iPhone without a Pencil or a hinge. `reservedRegions` is empty. `UIAction.captureTextFromCamera` is a
  disabled action and `canPerformAction` declines it. A pattern color fills with its image's average color. HDR
  colors (`init(…linearExposure:)`, `applyingContentHeadroom`) and `withProminence` keep their values but draw as
  SDR. `UIBackgroundExtensionView` extends its content's background color, not a mirrored, blurred copy.
  `CIImage(image:)` and `CIColor(color:)` keep only their source (there's no Core Image to filter them).
  `UIGraphicsImageRenderer.jpegData` is empty where no JPEG encoder is available (`pngData` always works).
  Motion effects and shakes read the accelerometer only while
  the app is active and a view in a window has a motion effect or a window is key. `UIColor.tintColor` resolves to
  the system blue rather than the view's (possibly dimmed) tint.
- **Services iOS has and Android doesn't.** These behave as on an iOS device without the feature:
  `UICloudSharingController` tells its delegate `failedToSaveShareWithError` (CloudKit's not-authenticated error)
  and dismisses; `UIVideoEditorController.canEditVideo(atPath:)` is false and a presented editor fails with
  `NSFeatureUnsupportedError`; scene activation requests fail with `multipleScenesNotSupported`, scene accessories
  and activation interactions are never available, and `UIEventAttribution`, conversation contexts and window scene
  placements are kept but go nowhere. `UIDevice.playInputClick()` plays Android's click.
- **Android's share sheet doesn't say what was picked.** After "More...", `completed` reports whether the share
  sheet was shown and the activity type is nil. `excludedActivityTypes` applies to the built-in activities only.
- **Documents and media gaps.** Picked and opened documents are copies, so writes don't reach the original. Exporting
  reports the saved file's `content://` URL, the only handle Android gives, whose last path component needn't be the
  file's name. The
  document browser works on the app's Documents folder. `UIManagedDocument` can't open (there's no Core Data; it
  fails with `CocoaError.featureUnsupported`). The image picker has no editing UI (`editedImage` is the original),
  and `takePicture()` and video capture controls do nothing, since the camera app runs the capture.
- **Printing gaps.** There's no printer picker or direct printing: `UIPrinterPickerController` doesn't present,
  `UIPrinter.contactPrinter` reports false and `print(to:)` fails with `.notAvailable`; `UIPrintServiceExtension`
  offers no printers. With several `printingItems` only the first PDF prints (images print one per page). PDFs have no shadows, a gradient's alpha is dropped, and clear blending
  is skipped.
- **Notification and web view gaps.** `UILocalNotification`'s actions, categories' buttons, badges, region triggers
  and custom sounds aren't shown (the default sound plays for any `soundName`); `UNUserNotificationCenter` shows
  categories' actions (see [UserNotifications](../frameworks/usernotifications.md)). `UIScene.ConnectionOptions.notificationResponse`
  is always nil: the response that launched the app goes to the notification center's delegate. A web view always draws above UIKit's views,
  and `stringByEvaluatingJavaScript(from:)` returns nil (the script runs asynchronously).
- **SVG color glyphs aren't supported.** COLR and bitmap (CBDT, sbix) color fonts are.
- **State restoration is UIKit's own.** It's saved when the app goes to the background, not in the activity's saved
  instance state, and view controllers aren't re-created from restoration classes: the app builds them as usual and
  they decode their state.
- **The keyboard comes back after a rotation, a return from the background and an activity recreation** while a
  text input is first responder, even if the user had hidden it with the back gesture or the input method's own
  button, since native code isn't told why it went away.
- **Drawing gaps.** Layers and contexts draw 8-bit RGBA: `CALayer.contentsFormat` is kept but doesn't change the
  backing store. A `CGLayer` takes its scale from the reference context's current transform (at least 1) when it's
  made, rather than from the device, and ignores `auxiliaryInfo`, as iOS does.
- **Animation gaps.** Curl transitions are drawn as flips. Vibrancy only fades the content view, and the blur is an
  approximation (without blit support on the surface, Vulkan shows a frosted tint instead). UIKit Dynamics
  collisions are approximate (contacts along normals, little torque), and there's no collection-view dynamic
  animator. `UIDynamicAnimator` is `@MainActor`. The `.layoutSubviews` animation option lays out every window.
  Stopping a property animator at `.start` restores layer values, not UIView-only state. Touches hit animating
  views where their model puts them, not where they're drawn (`isManualHitTestingEnabled` is stored but unused),
  and `UIUpdateLink` ignores `requiresContinuousUpdates`. `UIGlassEffect` has no refraction, and its rim is an even
  hairline rather than a highlight that moves with the light; glass views in a `UIGlassContainerEffect` don't merge,
  and layers draw circular corners whatever their `cornerCurve`. Shape layers with animated paths or strokes and gradients
  with animated colors are drawn again on the CPU every frame. A layer's `duration`, `repeatCount` and
  `autoreverses` are ignored (its `beginTime`, `speed` and `timeOffset` work).
- **Appearance callbacks come at once.** `viewDidAppear(_:)`, `viewDidDisappear(_:)` and a container's
  `didMove(toParent:)` come during the change that causes them (adding a child, a push or pop without animation,
  `setViewControllers`). iOS calls them at the end of the run-loop turn, so code that reads state right after
  `pushViewController(_:animated:)` sees the new controller appeared here and not yet on iOS.
- **Fitting sizes of views without constraints.** `systemLayoutSizeFitting(_:)` of a view that no constraint
  involves gives its intrinsic content size. iOS gives such a view's bounds unless UIKit's own class takes part in
  Auto Layout (labels, buttons, text fields, image views and activity indicators give their intrinsic size there
  too), and `UISwitch` gives its bounds.
  Views with constraints, such as a cell's content view, are solved the same way on both.
- **Layout details.** A `.fillProportionally` stack view divides the room left after spacing exactly in
  proportion to its views' natural sizes, where iOS's shares can differ by a point or two. A compositional
  section's `visibleItemsInvalidationHandler` gets the items on screen; iOS also passes items just outside the
  visible part of an orthogonally scrolling section.
- **Custom `NSObject` attribute values.** Foundation on Linux and Android keeps attributed-string attributes in
  CoreFoundation dictionaries, and `CFEqual` can halt on a Swift `NSObject` subclass whose first stored word has
  bits 8–17 clear. UIKit's value classes start with `private let _cfHeader = _cfSwiftObjectHeader` for this.
  App-defined `NSObject` subclasses used as attribute values need the same (see `_cfSwiftObjectHeader` in
  [Unimplemented.swift](../../Sources/UIKit/Implemented/Unimplemented.swift)).

</details>
