[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Auto Layout, scrolling and gestures

Auto Layout's solver, scroll views and gesture recognizers, and menus and interactions.

On this page:

- [Auto Layout](#auto-layout)
- [Scrolling and gestures](#scrolling-and-gestures)
- [Menus and interactions](#menus-and-interactions)

## Auto Layout

A Cassowary solver written in Swift lays out constraints, with priorities and the layout passes as on iOS.

<details>
<summary>More about Auto Layout</summary>

[Implemented/Layout](../../Sources/UIKit/Implemented/Layout) holds a Cassowary solver written in Swift
(`Cassowary.swift`) and the engine that feeds it (`LayoutEngine.swift`). The root of each view tree owns
one engine. When a pass runs, the engine adds or removes only the constraints that changed, solves,
and `UIView.layoutSubviews()` applies the frames. A `layoutSubviews()` override must call `super` for
constraint-based frames to apply. 1000 means required. Optional constraints are satisfied in priority
order, as on iOS: the solver's objective is lexicographic, so a constraint at priority 253 wins over any
number at 252 or below (an image view's hugging keeps its size beside a stretching button and labels). When required constraints conflict, the engine logs "Unable to simultaneously satisfy
constraints" once and breaks one of them. `UIStackView` builds its layout from constraints too. Changing
only constants (a header that follows the scroll offset, say) replaces just those constraints in the solver,
without going through the tree. So does a change to what the engine makes from one view alone, as iOS's engine
changes just those: its intrinsic content size (a label's text, a hosting view's content), its hugging or
compression resistance, or the frame of a view that translates its autoresizing mask. A stack view that arranges
again keeps the constraints that stay the same, so hiding an arranged view changes only its own. Adding or
removing constraints or views still solves the tree's constraints again (only those that changed go in and out of
the solver, but every view is visited).

Layout margins follow iOS 27: views start with none, a view controller's root view has at least
`systemMinimumLayoutMargins` at the sides (16 points in compact widths, 20 in regular ones) unless
`viewRespectsSystemMinimumLayoutMargins` is off, margins are measured from the safe area
(`insetsLayoutMarginsFromSafeArea`), and a view that `preservesSuperviewLayoutMargins` gets at least as much
as its superview's margins reach into it. As on iOS, a hidden stack view arrangement collapses just short of
required (an app's required size on it wins, without a conflict) and takes no room or spacing (between visible
views it sits half a spacing after the one before; at the end, against it), and a required
hugging or compression resistance gives way to the app's required constraints. A stack view that doesn't stretch
its views across its axis wraps them just above `fittingSizeLevel`, as iOS's does, so a self-sizing cell measured
at a large estimate still hugs them. Auto Layout sets a view's `bounds` each time it lays the view out, even at the
same size, and its `center` when it moves, as on iOS (assigning `frame` goes through neither), so a `bounds`
override that rounds a view's corners runs.

Approximations and gaps:

- Baselines come from the font's ascender and descender, and other views use their bottom edge.
- `readableContentGuide` is at most 672 pt wide, centred in the layout margins.
- `isBaselineRelativeArrangement` is ignored. `alignmentRectInsets` moves a view's own frame off its
  alignment rect, but its subviews are still placed from its frame.
- Constraints between a scroll view's own edges (or edge margins) and a view inside it are to its content area,
  as on iOS: they place the view in the content and size the content, as the content guide's would. Its size and
  centre are still its frame's. Its `contentLayoutGuide`
  sets `contentSize` from the constraints on the guide's size (with none, it keeps the size set in code),
  and its `frameLayoutGuide` follows the visible area. A constraint between a view inside a scroll view and
  one outside it (or the frame guide) takes the content offset into account, so such a view floats over the
  content as on iOS; the tree solves again whenever the offset of a scroll view such a constraint crosses
  changes.
- `keyboardLayoutGuide` covers the part of the view under the keyboard, or the bottom safe area while the
  keyboard is hidden (`usesBottomSafeArea`). It doesn't follow an undocked or floating keyboard.
- `NSLayoutConstraint.constraints(withVisualFormat:options:metrics:views:)` parses the whole visual format
  language ([VisualFormat.swift](../../Sources/UIKit/Implemented/Layout/VisualFormat.swift)): `-` is 8 points between
  views and the layout margin to the superview, and the options align views, space by baselines and pick
  left/right edges. A format it can't parse is logged ("Unable to parse constraint format") and gives no
  constraints, where iOS raises an exception.
- `hasAmbiguousLayout` is always false.
- Activating a constraint between views with no common ancestor logs an error instead of throwing.
- In a `.fill` stack view whose views have equal priorities, the first view stretches and the last shrinks.
- An arranged view with nothing sizing it along the stack's axis (an empty container view) is zero long there,
  never less, however the stack is sized (unless required constraints need it shorter).
- `directionalLayoutMargins` maps leading to left and trailing to right whatever the layout direction, and the
  system minimum margins come from the view controller's own size class.
- A view's safe area or layout margins changing solves the tree again only if the last solve read them
  (through a guide or a margin attribute), so a first layout pass doesn't solve once per view.

</details>

## Scrolling and gestures

Gesture recognizers see touches before views, as on iOS (`_TouchRouter` in
[UITouch.swift](../../Sources/UIKit/Implemented/Events/UITouch.swift)): they handle `require(toFail:)`,
simultaneous recognition, `cancelsTouchesInView` and `delaysTouchesBegan`. As on iOS, a one-finger
single-tap recognizer on an ancestor doesn't begin when the tap lands on an enabled `UIButton`: the button's
action gets it (`gestureRecognizerShouldBegin` in [UIControl.swift](../../Sources/UIKit/Implemented/Controls/UIControl.swift)).

<details>
<summary>More about Scrolling and gestures</summary>

The same recognizer doesn't begin when the tap lands on an enabled `UITextField` or an editable `UITextView`, which
begins editing instead, though, as on iOS, their `gestureRecognizerShouldBegin` still returns true
([UIGestureRecognizer.swift](../../Sources/UIKit/Implemented/Events/UIGestureRecognizer.swift)).
[UIScrollView](../../Sources/UIKit/Implemented/Views/UIScrollView.swift) scrolls with its public
`panGestureRecognizer`, zooms with a `UIPinchGestureRecognizer`, and moves its content by changing
`bounds.origin`. A `CADisplayLink` drives the deceleration (iOS's exponential `decelerationRate`),
rubber-banding, spring-back, paging and indicator fades, using frame timestamps so the motion doesn't
depend on the frame rate. The content follows the finger less the 10 points it takes to recognize a drag,
even when the drag begins late (after a slow frame, or once a recognizer it waits for fails), and a scroll
view shows an indicator only for an axis whose content is larger than its bounds. As on iOS, the content
doesn't see the edges of the safe area that `adjustedContentInset` already covers, so margins built on the
safe area don't grow as content scrolls under a bar. Content touches are delayed for 150 ms and cancelled when a drag starts, as on
iOS; a control that already has the touch keeps it unless `touchesShouldCancel(in:)` is overridden. A drag
that starts on an editing text field and turns into a scroll undoes the selection the field began. A text field or text view that becomes first responder, or
whose keyboard comes up, scrolls itself into view in the scroll views around it, as on iOS.
`HelloUIKit`'s `ScrollViewDemoViewController` shows scrolling, paging, a button and a text field inside a scroll view.

Besides tap, pan, pinch and long press (with `numberOfTapsRequired` taps before the press), there are
`UISwipeGestureRecognizer` (50 pt within 0.5 s along `direction`), `UIRotationGestureRecognizer` (which
recognizes with a pinch when the delegate allows it) and `UIScreenEdgePanGestureRecognizer` (touches that
start within 20 pt of the top or bottom of `edges`, or 44 pt of the left or right, since Android's back
gesture takes the outer edge of those sides), in [Events](../../Sources/UIKit/Implemented/Events). The delegate's
`shouldReceive` for touches and events, `allowedTouchTypes` (a mouse is `.indirectPointer`) and
`requiresExclusiveTouchType` decide which touches a recognizer gets. `UIHoverGestureRecognizer` follows a
mouse or a hovering stylus (see [Views and windows](architecture.md#views-and-windows)).

</details>

## Menus and interactions

[Interaction](../../Sources/UIKit/Implemented/Interaction) draws iOS's menus itself:

<details>
<summary>More about Menus and interactions</summary>

- **Menus.** `UIMenu` (inline sections, `.singleSelection` checkmarks, `.destructive`, `.displayAsPalette`,
  small and medium element sizes), `UIAction`, `UICommand`, `UIKeyCommand` and `UIDeferredMenuElement`
  (cached, `uncached`, and `usingFocus` through `provider(for:)`) show in a rounded panel with
  separators, expanding submenus and red destructive items; rows mirror in right-to-left layouts
  ([MenuView.swift](../../Sources/UIKit/Implemented/Interaction/MenuView.swift)).
- **Context menus.** `UIContextMenuInteraction` opens on a 0.5 s press with a medium impact haptic. It lifts
  the delegate's targeted preview, the `previewProvider`'s view controller, or a live copy of the view
  (a layer portal) over a dimmed window, and calls `willDisplay`, `willEnd` and
  `willPerformPreviewAction`. A tap outside or the back gesture closes it. Tables and collection views
  ask their delegates' `contextMenuConfiguration…` methods
  ([ListContextMenus.swift](../../Sources/UIKit/Implemented/Interaction/ListContextMenus.swift)).
- **Button menus.** `UIButton.menu` opens on a long press, or on touch down with
  `showsMenuAsPrimaryAction`, where the finger can slide onto an item. `changesSelectionAsPrimaryAction`
  makes a pop-up button that shows its selected item, with the `chevron.up.chevron.down` indicator after
  its title when it has a configuration (`indicator` `.automatic` or `.popup`). `UIBarButtonItem.menu` works the same way. The control
  sends `.menuActionTriggered` as its menu opens, and a TalkBack activation opens a primary-action menu.
- **Edit menu and text selection.** `UIEditMenuInteraction` shows the horizontal edit menu (pages of
  commands with chevrons, submenus in place) with the standard edit actions the responder chain can
  perform as `suggestedActions`. Text fields and text views select a word on a double tap or a press,
  show the selection's grab handles, which drag either end, and show Cut, Copy, Paste, Select and Select All
  (or the delegate's `editMenuForCharactersIn` / `editMenuForTextIn` menu); a tap on the caret toggles the
  menu ([TextSelectionUI.swift](../../Sources/UIKit/Implemented/Interaction/TextSelectionUI.swift)).
  `cut(_:)`, `copy(_:)`, `paste(_:)`, `select(_:)`, `selectAll(_:)` and `delete(_:)` are overridable
  `UIResponder` methods; a responder offers them by overriding `canPerformAction(_:withSender:)`, and
  `sendAction` reaches them, as it does the formatting actions (`toggleBoldface(_:)`, `alignCenter(_:)`...) ([EditActions.swift](../../Sources/UIKit/Implemented/Interaction/EditActions.swift)).
- **Haptics.** `UIImpactFeedbackGenerator`, `UISelectionFeedbackGenerator` and
  `UINotificationFeedbackGenerator` call `View.performHapticFeedback` with the closest
  `HapticFeedbackConstants` (lower intensities use `VibrationEffect` compositions), falling back to the
  `Vibrator`'s predefined effects ([Haptics.swift](../../Sources/AndroidJNIServices/Haptics.swift)). They follow
  the system's touch feedback setting; the app needs the `VIBRATE` permission for the fallback.
- **Keyboard shortcuts.** `keyCommands` (and `UIViewController.addKeyCommand`) are matched up the responder
  chain from the first responder (or, with none, from the key window's frontmost view controller, such as a
  navigation controller's top one) before the press is delivered. Ctrl stands in for Command, since Android
  keyboards have none. A text input keeps its own keys (typing, arrows, Delete, Return, Tab and
  Ctrl+A/C/V/X/Z, and the formatting keys where text can be formatted) unless the command sets `wantsPriorityOverSystemBehavior`; Escape and function-key
  commands still run. A held shortcut repeats unless its `repeatBehavior` is `.nonRepeatable`. Tab and
  Shift+Tab in a text field go to the next field of its focus group in reading order, then to the next group,
  and wrap around
  ([KeyCommands.swift](../../Sources/UIKit/Implemented/Interaction/KeyCommands.swift)).

`HelloUIKit`'s `InteractionDemoViewController` shows the gestures with a live readout, a context menu,
button and bar button menus, the edit menu and haptics.

</details>
