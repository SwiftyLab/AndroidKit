[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Navigation, containers and presentation

Navigation controllers, the container view controllers, presenting view controllers and the app-wide controllers
(status bar, storyboards, keyboard shortcuts).

On this page:

- [Navigation](#navigation)
- [Container view controllers](#container-view-controllers)
- [Presenting view controllers](#presenting-view-controllers)
- [App controllers](#app-controllers)

## Navigation

`UINavigationController`, its bars and `UISearchController` follow iOS 15–18, with large titles, the back button and
swipe, and Android's back.

<details>
<summary>More about Navigation</summary>

[UINavigationController](../../Sources/UIKit/Implemented/ViewControllers/UINavigationController.swift) and the bars in
[Implemented/Bars](../../Sources/UIKit/Implemented/Bars) follow iOS 15–18: bars are transparent at the scroll edge
and translucent (a tinted color, no blur) once content scrolls under them, with `standardAppearance`,
`scrollEdgeAppearance` and the compact ones taken from the top item or the bar, and the legacy properties
(`barTintColor`, `isTranslucent`, `setBackgroundImage`, `shadowImage`, title attributes) written into the
standard appearance. Assigned appearances are copied; as on iOS, changing the bar's or item's own copy in
place (`bar.standardAppearance.backgroundColor = ...`) restyles the bar at its next layout. Large titles (`prefersLargeTitles`,
`largeTitleDisplayMode`) collapse and stretch with the
tracked scroll view (`contentScrollView(for:)`, else the view or a full-width scroll view at its top), snapping
open or closed when a drag would leave them half collapsed, and a navigation item's search bar collapses before
the title. Content runs under translucent bars, and the bars'
heights go into its safe area along with `additionalSafeAreaInsets`. System bar button items are drawn as
vector glyphs. The back button shows the previous item's `backButtonTitle`, title, "Back" or only the chevron,
whichever fits (`backButtonTitle` and `backButtonDisplayMode` are read from the item it returns to, as on
iOS); an edge swipe within 44 points of the leading edge pops interactively (through the delegate's
animation controller when it gives one, as the back button does; a drag that heads up or down first is left
to the content, so it scrolls), and Android's back acts on the
frontmost controller: it closes an open menu or date picker popover, then cancels an active search (as its
Cancel button does: the search bar's delegate hears it and the text clears) and pops the visible stack,
inside the topmost presented controller first, then dismisses that controller (unless `isModalInPresentation`
or its delegate refuses), and with nothing left moves the app's task to the back, as Android 12 does for a
launcher's root activity, so the app keeps its state. The delegate's `willShow` and `didShow` are also called for
the top controller each time the stack itself appears, as on iOS. A bar whose `semanticContentAttribute` forces
right to left mirrors its items, back button and titles.
`hidesBottomBarWhenPushed` slides a tab bar controller's bar away (through `_BottomBarHosting`), and the
delegate's animation and interaction controllers run custom pushes and pops (see
[Presenting view controllers](#presenting-view-controllers)). [UISearchController](../../Sources/UIKit/Implemented/ViewControllers/UISearchController.swift)
activates when its field is tapped: the bar's title row slides away, Cancel shows, and the content dims or
shows the results controller (TalkBack skips the content they cover). It ends the search from the bar's Cancel button, which it finds among the bar's
subviews by its title. Its bar is the full [UISearchBar](../../Sources/UIKit/Implemented/Pickers/UISearchBar.swift).

</details>

## Container view controllers

Tab bar, page view and split view controllers, built on view controller containment.

<details>
<summary>More about Container view controllers</summary>

[UITabBarController](../../Sources/UIKit/Implemented/ViewControllers/UITabBarController.swift),
[UIPageViewController](../../Sources/UIKit/Implemented/ViewControllers/UIPageViewController.swift) and
[UISplitViewController](../../Sources/UIKit/Implemented/ViewControllers/UISplitViewController.swift) are built on
[containment](../../Sources/UIKit/Implemented/ViewControllers/UIViewController+Containment.swift): appearance
calls go to children in iOS's order (or by hand with `shouldAutomaticallyForwardAppearanceMethods`), a
container's bars and `additionalSafeAreaInsets` shrink its children's safe area, `setOverrideTraitCollection`
reaches a child's views, and `show` / `showDetailViewController` find their target with
`targetViewController(forAction:sender:)`. The [tab bar](../../Sources/UIKit/Implemented/Views/UITabBar.swift)
draws iOS's items, badges and system items, follows `UITabBarAppearance` (transparent at a scroll view's
bottom edge), moves extra tabs into a More list, and slides away for `hidesBottomBarWhenPushed`. Appearances
are copied when set, as on iOS, so change the bar's copy (`tabBar.standardAppearance.backgroundColor`) rather
than the object you assigned. `UITab` and `UITabGroup` build the same bar. Page view controllers page a scroll
view holding the current page and its neighbours, with the delegate's transition calls and page dots (tap
them to turn a page). One from a storyboard keeps the scene's transition style, navigation orientation and spine
location (IBCodegen passes them to `init(coder:)`), so a scrolling one has no page-curl edge-tap recognizer to
take taps from its pages. Split view controllers tile their columns when the window is wide and collapse onto
the primary column's navigation stack when it's compact, asking the delegate as iOS does: as there, one that
starts out collapsed shows its secondary column unless the delegate's
`splitViewController(_:topColumnForCollapsingToProposedTopColumn:)` returns `.primary`. In a right-to-left
layout the tab bar's items, the pages and the split view's columns run from the right.
`ContainersDemoViewController` in HelloUIKit shows them.

</details>

## Presenting view controllers

Sheets with detents, full-screen and custom presentations, popovers, alerts and transitions, through presentation
controllers as on iOS.

<details>
<summary>More about Presenting view controllers</summary>

`present(_:animated:completion:)` and `dismiss(animated:completion:)` run through presentation controllers
([Implemented/ViewControllers/Presentation](../../Sources/UIKit/Implemented/ViewControllers/Presentation)), as on
iOS. `.automatic` is a page sheet: a card below the status bar with rounded top corners over the dimmed presenter
(sheets presented over sheets stack, the one behind receding), dismissed by a swipe down. In the iOS theme, as on
iOS 26, the screen behind a full-height sheet keeps its size and a sheet below full height floats inside the screen's
edges, its content laid out as at the edges (full width, the bottom safe area kept, the layout's bottom the screen's) and
drawn scaled down; in
`UITheme.iOSCompatible`, as before iOS 26, the presenter shrinks back over black, and over that black the status bar's
clock and icons turn light (`StatusBarService` in
[StatusBar.swift](../../Sources/UIKitPlatform/StatusBar.swift), through
[AndroidJNIServices/StatusBar.swift](../../Sources/AndroidJNIServices/StatusBar.swift)). In regular widths
(600 pt and up) page and form sheets are centred cards. `UISheetPresentationController` has medium, large and
custom detents, `selectedDetentIdentifier`, `largestUndimmedDetentIdentifier` (touches reach the presenter
below it), the grabber, corner radius, edge attachment in compact heights and `animateChanges`. A drag on the
sheet moves it between detents and rubber-bands past the largest; a scroll view inside hands the drag over at
its top. `.fullScreen`, `.overFullScreen`, `.currentContext` and `.overCurrentContext` (with
`definesPresentationContext` and `providesPresentationContextTransitionStyle`) cover the screen or the
context's frame; full-screen styles take the presenter's view out of the window until the dismissal.
Dismissing a controller that presents others dismisses them all, and only the topmost one animates out.
`.popover` points an arrow at `sourceView`/`sourceRect`, `barButtonItem` or `sourceItem` and adapts to a sheet
in compact widths unless the delegate's `adaptivePresentationStyle(for:traitCollection:)` says `.none`. `.custom`
uses the transitioning delegate's `UIPresentationController` subclass. The transition styles are cover
vertical, cross dissolve and flip horizontal; partial curl covers vertically.

`isModalInPresentation` and `UIAdaptivePresentationControllerDelegate` (should, will, did dismiss and did
attempt) decide whether a swipe, a tap outside a popover or Android's back gesture dismisses: back dismisses
the topmost presented controller (one over a child's presentation context too), after popping a navigation
stack inside it. Custom transitions use
`UIViewControllerTransitioningDelegate` animators and interaction controllers;
[TransitionContext.swift](../../Sources/UIKit/Implemented/ViewControllers/Presentation/TransitionContext.swift) is
both the transition context and the `transitionCoordinator` (alongside animations, interaction
notifications), and `UIPercentDrivenInteractiveTransition` scrubs the animator's `UIView` animations. A
navigation controller delegate's animation and interaction controllers drive pushes and pops
([NavigationTransitions.swift](../../Sources/UIKit/Implemented/ViewControllers/Presentation/NavigationTransitions.swift)).
A rotation calls `viewWillTransition(to:with:)` (and `willTransition(to:with:)` when the size classes change) on
the window's controllers and the presentation controllers.

[UIAlertController](../../Sources/UIKit/Implemented/ViewControllers/Alerts/UIAlertController.swift) draws iOS's
alert (two short actions side by side, cancel on the left; more stacked; text fields, above the keyboard,
Return triggering `preferredAction`) and action sheet (from the bottom, cancel in its own group, a tap
outside cancelling; a popover without the cancel row in regular widths). Handlers run after the dismissal;
back and TalkBack's escape run the cancel action. `UIActivityViewController` opens Android's share sheet
(`Intent.createChooser` over `ACTION_SEND`, through `SharingService` in
[Sharing.swift](../../Sources/UIKitPlatform/Sharing.swift) and
[AndroidJNIServices/Sharing.swift](../../Sources/AndroidJNIServices/Sharing.swift)) and calls its completion handlers
when the app comes back. The deprecated `UIAlertView` and `UIActionSheet`
([UIAlertView.swift](../../Sources/UIKit/Implemented/ViewControllers/Alerts/UIAlertView.swift)) show through
`UIAlertController`, their buttons numbered as on iOS and their delegates told once the alert has gone.
`HelloUIKit`'s `PresentationDemoViewController` shows each of these.

</details>

## App controllers

The status bar and system bars, storyboards registered in code, the color picker, and the other app-wide controllers.

<details>
<summary>More about App controllers</summary>

View controller preferences reach Android's system bars every frame
([SystemBarPreferences.swift](../../Sources/UIKit/Implemented/ViewControllers/SystemBarPreferences.swift), through
`SystemBarsService` in [SystemBars.swift](../../Sources/UIKitPlatform/SystemBars.swift) and
[AndroidJNIServices/SystemBars.swift](../../Sources/AndroidJNIServices/SystemBars.swift)), read from the controller
that owns the status bar (the root, or a full-screen or status-bar-capturing presentation, then down the
`childFor…` chain; a navigation controller defers to its top controller): `prefersStatusBarHidden` hides the
status bar, `prefersHomeIndicatorAutoHidden` hides the navigation bar in immersive mode (a swipe from the
edge shows it for a moment), and `preferredScreenEdgesDeferringSystemGestures` keeps the back gesture off the
left and right edges. All three are applied again in a recreated activity. Storyboards are registered in code
([UIStoryboard.swift](../../Sources/UIKit/Implemented/ViewControllers/UIStoryboard.swift), Android-only
`UIStoryboard.register(name:bundle:initialViewControllerIdentifier:_:)`): scenes are view controller factories
by identifier, and segues (show, show detail, present, popover, custom, unwind) run as on iOS through
`performSegue(withIdentifier:sender:)`, `prepare(for:sender:)` and the unwind search, which finds controllers
that adopt `SelectorPerforming`. `registerSegue(withIdentifier:kind:destination:)` adds a segue to one controller.
[Interface Builder files](interface-builder.md) compiles `.storyboard` and `.xib` files to this API.
`UIColorPickerViewController` is a sheet with a grid, a spectrum, RGB sliders and opacity, and a color well
presents it. `UIPopoverController` presents through the popover presentation controller, and
`UIPopoverBackgroundView` subclasses draw a popover's background and arrow. Bar button items draw badges, and
`UIBarItem.appearance()` proxies give tint and title attributes (see [Views and windows](architecture.md#views-and-windows) for views' proxies). `UIArrangementViewController` lays out its
primary and secondary controllers side by side (`.split`, hiding the lower-priority one when both don't fit)
or overlaid at an edge (`.overlay`). The main menu ([MenuSystem.swift](../../Sources/UIKit/Implemented/Interaction/MenuSystem.swift))
is built as on iPadOS through `buildMenu(with:)` and `UIMainMenuSystem.setBuildConfiguration(_:buildHandler:)`;
its key commands work from a hardware keyboard, and holding Ctrl or Meta lists the shortcuts available, as
holding Command does on iPadOS. Each is validated first, so one that `canPerformAction`, `validate(_:)` or its
`.disabled` attribute turns off doesn't run; the attributes and state `validate(_:)` sets last for that use only. `UISearchDisplayController` dims the content and shows its results table while
searching. HelloUIKit's `AppControllersDemoViewController` shows these.

</details>
