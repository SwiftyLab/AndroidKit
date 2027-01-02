[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Accessibility and keyboard focus

How TalkBack reads UIKit's views, the accessibility settings, and the focus system a hardware keyboard drives.

On this page:

- [Accessibility](#accessibility)
- [Keyboard focus](#keyboard-focus)

## Accessibility

TalkBack, Switch Access and `uiautomator` read an app through `AccessibilityNodeInfo`s, which only a Java
`AccessibilityNodeProvider` can hand out. [AccessibilityBridge.java](../../Android/java/com/soumyamahunt/androidkit/AccessibilityBridge.java)
is that provider and nothing more: each callback is a `native` method that
[AccessibilityBridge.swift](../../Sources/AndroidJNIServices/AccessibilityBridge.swift) registers with
`RegisterNatives`. The manifest needs nothing for it; Swift loads the class through the
activity's class loader and installs it on NativeActivity's content view (its accessibility delegate's
provider, plus a hover listener for touch exploration). If the APK has no dex (`hasCode="false"`), the
class isn't found, the log says so, and accessibility falls back to the settings and announcements above.

<details>
<summary>More about Accessibility</summary>

UIKit's side is in [Accessibility.swift](../../Sources/UIKit/Implemented/App/Accessibility.swift):

- `UIResponder` has the whole `UIAccessibility` informal protocol (labels, values, hints, traits, frames,
  activation points, containers, `accessibilityElements`, custom actions, the `…Block` variants), plus
  `UIAccessibilityElement` and `UIAccessibilityCustomAction`. Defaults follow iOS: labels, controls and text
  input are elements, a label's text or a button's title is its label, and an element with no label reads
  the labels inside it. Unlike iOS, an image view also becomes an element once it has a label. Objects that
  aren't responders get the parts of the protocol apps set on them: bar items, gesture recognizers (which nothing
  reads, as on iOS) and `UIContextualAction`, whose swipe button reads its label (else its title), hint and value.
- While a service is on, `_AccessibilityTree` rebuilds a snapshot after every frame's layout, in reading
  order (top to bottom, then left to right; `accessibilityElements` and `shouldGroupAccessibilityChildren`
  keep their order). Hidden views, `accessibilityElementsHidden` and siblings of an
  `accessibilityViewIsModal` view are left out. Each object keeps its virtual view ID across rebuilds, except
  table and collection view cells, whose IDs belong to their rows: a cell the list reuses for another row
  takes that row's ID, so the screen reader's focus stays on the row, as VoiceOver's does. Touch exploration
  picks the frontmost element under the finger (the smallest, among a container's own elements).
  The snapshot sits behind a lock ([AccessibilityTree.swift](../../Sources/UIKitPlatform/AccessibilityTree.swift)),
  so the Java callbacks never touch views; actions are queued onto the main queue.
- Traits become roles (`Button`, `TextView`, `ImageView`, `EditText`, `SeekBar`, `Switch`, scroll
  views), `.header` becomes a heading, `.notEnabled` disabled. Double tap calls `accessibilityActivate()`,
  then sends a button's `.touchUpInside`, focuses text input, selects a table or collection view cell
  (through the delegate's `shouldHighlight` and `willSelect`/`didSelect`), or taps the activation point.
  Scroll gestures increment or decrement adjustable elements, else page the nearest scroll view and post
  `.pageScrolled`.
- Text fields and editable text views are `EditText`s: the text is the value, the placeholder the hint, secure
  entry a password (read as bullets), and the keyboard focus (`findFocus(FOCUS_INPUT)`) follows the first
  responder. A read-only text view is static text. TalkBack's "set text" edits through the editor (one line
  for a text field), so the delegate can refuse it, and focusing or clearing focus becomes or resigns first
  responder (which shows or hides the keyboard).
- Besides a debounced content change for the window, the bridge sends what an Android view sends about
  itself: `TYPE_VIEW_CLICKED` after a double tap (once the tree shows its effect), `TYPE_VIEW_TEXT_CHANGED`
  with the removed and added text as a field's text changes, a state-description change when a value, the
  selection or a toggle changes, and `TYPE_VIEW_FOCUSED` when a text input takes the keyboard focus.
- A navigation bar's buttons read their bar item's `accessibilityLabel` (and hint, value, traits, language and
  identifier, which `UIBarItem` has here as iOS gives every `NSObject` them), else their title; system items
  with glyph titles read as "Add", "Close", "Refresh" and so on.
- A cell responds to a double tap only when its list would select it (`allowsSelection` and the delegate's
  `shouldHighlight`), and a tap recognizer makes an element clickable when it's on the element or an ancestor
  below the view controller's root view and any scroll view (one on the root, there to dismiss the keyboard,
  doesn't).
- Tables are `ListView`s and collection views `GridView`s, with `CollectionInfo` (rows, and the columns of
  the widest visible line of a vertical flow layout; a horizontal one's lines are columns) and each cell's
  `CollectionItemInfo`. A cell whose content is
  only text reads as one element combining its labels, and is selected when it is selected or shows a
  checkmark; a cell holding controls, text input or a view the app made an element (its content view, say) stays
  a container, and its elements keep their own labels and identifiers. Such a cell is a node of its own, holding
  them, when it has an `accessibilityIdentifier`. A `UIButton` is a `Button` even when the app sets its traits
  without `.button` (`[.selected]` for a selected tab), as VoiceOver and XCUITest still treat it. A list cell's accessories are part of
  it, except the ones that act (delete, insert, reorder, detail and outline disclosure, and any with an
  action), which are labeled buttons ("Delete", "Expand"). Section headers, pinned ones
  included, are headings.
  Back is `accessibilityPerformEscape()`. Custom actions appear in TalkBack's actions menu, along with
  "Show Menu" for an element in a view with a `UIContextMenuInteraction` (or a control with a long-press
  menu), since TalkBack's double-tap-and-hold doesn't reach UIKit as a long press.
- `.screenChanged` (posted by navigation pushes and pops, and by presenting and dismissing) moves focus
  to the new screen's first element or the argument, and TalkBack announces the screen's title (its first
  heading, such as the navigation bar's title, or the top view controller's title), which becomes the
  view's accessibility pane title, as TalkBack ignores window-state events from a view; `.layoutChanged`
  refreshes the tree;
  `.announcement` and `.pageScrolled` speak.
- Android draws no focus highlight over a surface native code owns, so UIKit draws a green ring around
  the focused element.

The rest of `UIAccessibility` is in [UIAccessibility+Status.swift](../../Sources/UIKit/Implemented/App/UIAccessibility+Status.swift):

- **Status.** Each `is…Enabled` / `is…Running` reads an Android setting, re-read (posting the matching
  `…StatusDidChangeNotification`, and the old `UIAccessibilityVoiceOverStatusChanged`) whenever the settings
  are: Switch Control is Switch Access running, AssistiveTouch the Accessibility Menu, Speak Screen and Speak
  Selection Select to Speak, grayscale and differentiate without color the color correction modes
  (grayscale, and the others), invert colors color inversion, darker system colors high-contrast text or the
  activity's high-contrast setting (the traits' `accessibilityContrast` is then `.high`), closed captioning `CaptioningManager`, mono audio the system's mono
  setting, and Guided Access screen pinning (lock task mode). `prefersCrossFadeTransitions` follows reduce
  motion.
- **Guided Access.** `requestGuidedAccessSession(enabled:)` pins or unpins the screen with
  `startLockTask`/`stopLockTask`, and only when a device owner has allowed the app
  (`DevicePolicyManager.isLockTaskPermitted`), as iOS allows it only for supervised apps; otherwise the handler
  gets `false`. `configureForGuidedAccess` fails with `.permissionDenied`, and every restriction is `.allow`.
- **Announcements** finish: while TalkBack runs, `announcementDidFinishNotification` follows after about the
  time TalkBack takes to say the text (15 characters a second, at least 0.6 s), and a newer announcement ends
  the previous one unsuccessfully. Android doesn't say when speech ends, so this is an estimate. Without a
  screen reader nothing finishes, as on iOS.
- **Speech attributes.** An attributed label, value or hint keeps its plain text in step; ranges with
  `.accessibilitySpeechSpellOut` are read letter by letter, and `.accessibilitySpeechLanguage` (or
  `accessibilityLanguage`) is the element's language.
- **Rotors** ([AccessibilityRotors.swift](../../Sources/UIKit/Implemented/App/AccessibilityRotors.swift)). TalkBack has
  no rotor an app can add to, so each of an element's `accessibilityCustomRotors` becomes two custom actions,
  "Next …" and "Previous …" (a system rotor uses its name, such as "Next Headings"). They run the rotor's
  search from the focused element (continuing from a range it last returned there), select a text range it returns, and move TalkBack's focus to the
  result. `UIAccessibilityLocationDescriptor` and `UIAccessibilityCustomRotorItemResult` are complete.
- **Large content viewer** ([LargeContentViewer.swift](../../Sources/UIKit/Implemented/App/LargeContentViewer.swift)).
  At accessibility text sizes (font scale 2.0 and up), a long press on a view with a
  `UILargeContentViewerInteraction` shows the item under the finger (the delegate's, else the deepest view with
  `showsLargeContentViewer`) enlarged in a panel in the middle of the screen; lifting the finger hides it
  and, without a delegate, taps the item if it's a control. Titles and images default to a button's or label's,
  and `enabledStatusDidChangeNotification` follows the text size.
- **Typed notification messages** ([NotificationMessages.swift](../../Sources/UIKit/Implemented/App/NotificationMessages.swift)).
  Every UIKit `…Message` (accessibility, application, scene, screen, device, keyboard, text field and view,
  document, pasteboard, focus and so on) is there, with its identifier for
  `NotificationCenter.addObserver(of:for:using:)`, `makeMessage(_:)` and `makeNotification(_:)`. Android's
  Foundation has the typed API without the classic bridge, so UIKit observes each classic name and posts the
  message built from it, from the first time the app names any message identifier.

</details>

## Keyboard focus

[Interaction/Focus](../../Sources/UIKit/Implemented/Interaction/Focus) has iPadOS's focus system, driven by a
hardware keyboard: Tab and Shift-Tab move between focus groups, the arrows move within the focused group to
the nearest item in their direction, and Enter, Space and the D-pad's center activate the focused item (as
TalkBack's double tap does). Nothing has focus until the first such key, which focuses the screen's preferred
item. Keys a responder takes in `pressesBegan`, or that text being edited uses, don't move focus.

<details>
<summary>More about Keyboard focus</summary>

- Items are views whose `canBecomeFocused` is true (editable text inputs, and cells of lists with
  `allowsFocus`), visible, enabled for interaction and in the key window's frontmost screen. As on an
  iPad, buttons and other controls aren't focusable unless a subclass says so.
- Groups are `focusGroupIdentifier`s (a view controller's is its own), else each scroll view; Tab enters a group
  at its last focused item, else its highest `focusGroupPriority` item, else the first in reading order.
- Every update asks `shouldUpdateFocus(in:)` of both items and their environments (and lists'
  `canFocusRowAt`/`shouldUpdateFocusIn` delegate methods), then calls `didUpdateFocus(in:with:)` with a
  `UIFocusAnimationCoordinator` whose animations run together, posts `UIFocusSystem.didUpdateNotification`
  (or `movementDidFailNotification`), makes a focused text input first responder, scrolls the item into view,
  and, with `selectionFollowsFocus`, selects a focused row. Lists remember the focused index path
  (`remembersLastFocusedIndexPath`) and their `indexPathForPreferredFocusedView`.
- `setNeedsFocusUpdate()` / `updateFocusIfNeeded()` and `UIFocusSystem.requestFocusUpdate(to:)` move focus
  through `preferredFocusEnvironments`, once the keyboard has engaged focus. Focus restores after a
  presentation is dismissed (`restoresFocusAfterTransition`), and an item that's hidden or removed loses it.
- `UIFocusGuide`s take part in arrow moves and send focus on to their `preferredFocusEnvironments`.
- The focused item draws a halo in its tint color: its `focusEffect` (`UIFocusHaloEffect` with a rect,
  rounded rect or path, position and container view; by default the view's bounds and corner radius) on
  top of the windows, clipped to the container or the nearest scroll view. A `nil` effect draws none.
- `UIFocusDebugger` reports `status()`, `checkFocusability(for:)`, `simulateFocusUpdateRequest(from:)`,
  `preferredFocusEnvironments(for:)` and `focusGroups(for:)` as text.

</details>
