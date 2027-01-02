[AndroidKit](../../README.md) / [Other frameworks](README.md)

# SwiftUI

SwiftUI drawn with UIKit, and `#Preview`.

A SwiftUI that draws with UIKit, so screens written in SwiftUI run on Android, inside `UIHostingController`s or
next to UIKit views. It re-exports `UIKit`, `Combine` and `Observation`. It has:

<details>
<summary>More about SwiftUI</summary>

- **Views and builders.** `View`, `@ViewBuilder` (`if`, `if let`, `switch`, `for` loops), `ForEach`, `Group`,
  `AnyView`, `EmptyView`, `TupleView`, `ViewModifier` and `ModifiedContent`, `Text` (localized keys and
  interpolation, `AttributedString` with Markdown's inline intents (bold, italic, code, strikethrough), links and
  background colors, concatenation, images in text with `Text(Image)`), `Image` (asset names,
  SF Symbols names through Symbols, `UIImage`), `Label`, `Button` and button styles (`.plain`, `.borderless`,
  `.bordered`, `.borderedProminent`, `.glass`, `.glassProminent` and your own), `Toggle`, `TextField`, `SecureField`, `TextEditor`, `Picker`,
  `Menu`, `Stepper`, `Slider`, `ColorPicker` (a `UIColorWell`), `ProgressView`, `Link`, `Divider`, `Color` (with
  `mix(with:by:in:)`), gradients, shapes (not isolated to the main actor, as on iOS) with `fill`, `stroke`
  and `strokeBorder` (also chained, as in `Circle().fill(.red).stroke(.blue)`) and as `.rect`, `.circle` and the
  like, `Canvas`, `TimelineView`, `AsyncImage`, `DisclosureGroup`, `ContentUnavailableView`, and `ImageRenderer`,
  which draws a view into a `CGImage` or `UIImage` at a scale (or into a Core Graphics context) the way a UIKit
  snapshot does.
- **More controls and containers.** `GroupBox`, `LabeledContent` (also with a value and a format),
  `ControlGroup`, `Gauge` (the linear, capacity and circular accessory styles), `DatePicker` (a `UIDatePicker`
  in its compact, inline or wheel style) and `MultiDatePicker` (a month calendar), `ProgressView` with labels,
  `Progress` objects and timer intervals, `Slider` with value labels, enabled bounds and ticks it snaps to,
  `OutlineGroup` and `List` over trees, `Section(isExpanded:)`, `EditButton` with `onDelete`, `onMove` and
  `ForEach(_:editActions:)`, the style protocols and configurations of these (`GaugeStyle`, `FormStyle`,
  `DisclosureGroupStyle` and the rest), the initializers that take sources, formatters and formats, and custom
  containers with `ForEach(subviews:)`, `ForEach(sections:)`, `Group(subviews:)`, `Group(sections:)` and
  `ContainerValues`.
- **State.** `@State`, `@Binding`, `@Environment` with `EnvironmentValues` keys of your own and `@Entry`,
  `@Observable` models read through `@Environment`, `@Bindable` and plain properties (bodies update for the
  properties they read), `@StateObject`, `@ObservedObject`, `@EnvironmentObject`, `@FocusState`, `@ScaledMetric`
  and `@Namespace`, and `@Animatable` (with `@AnimatableIgnored`), which makes `animatableData` from a type's stored
  properties.
- **Layout.** Proposal-based layout as SwiftUI does it: `VStack`, `HStack`, `ZStack`, `Spacer`, `padding`,
  `frame` (fixed and flexible), `fixedSize`, `layoutPriority`, alignment guides, `aspectRatio`, `offset`,
  `position`, `containerRelativeFrame`, `scenePadding`, `GeometryReader`, the `Layout` protocol, `ViewThatFits`, `Grid`, `LazyVGrid` and `LazyHGrid`, `ScrollView` with
  `ScrollViewReader` and `defaultScrollAnchor`, `List` and `Form` with `Section`s (and `listRowInsets`, also edge by
  edge), `ignoresSafeArea`,
  `safeAreaInset` and `safeAreaBar`.
- **Effects and events.** `background`, `overlay`, `opacity`, `cornerRadius`, `clipShape`, `mask`, `shadow`,
  `hidden`, `disabled`, `onAppear`, `onDisappear`, `task`, `onChange`, `onReceive`, `onTapGesture`,
  `onLongPressGesture` and gestures (taps, spatial taps, long presses, drags, magnify, rotate and raw spatial events,
  composed with `simultaneously`, `sequenced` and `exclusively`, with `@GestureState`; `simultaneousGesture`'s
  recognize along with the views' own, such as a map's pan), `flipsForRightToLeftLayoutDirection`, `onGeometryChange`,
  `onScrollGeometryChange`, `visualEffect`, the color filters and blur, `compositingGroup` and `drawingGroup`,
  `scrollTransition`, `onScrollVisibilityChange`, `onScrollTargetVisibilityChange`, `glassEffect`, preferences, and the
  accessibility modifiers (labels, hints, values, identifiers, traits, hidden, `accessibilityElement(children:)`,
  actions, `accessibilityActions` made from buttons, custom content, and the older `accessibility(label:)` family),
  which make a UIKit accessibility element TalkBack reads.
- **Navigation and presentation.** `NavigationStack` (with a `NavigationPath`, whose `codable` form saves its
  `Codable` elements as type names and JSON, or an array path), `NavigationLink`,
  `navigationDestination`, `navigationTitle`, `navigationSubtitle` and `toolbar` items on a `UINavigationController`; `TabView` on a
  `UITabBarController` (with `tabItem` views or the `Tab` and `TabSection` content of iOS 18), or a paging scroll view
  in the page style; `Table` (columns in a regular width, its first column as a list in a compact width); `ShareLink`
  presenting a `UIActivityViewController`; `sheet`, `fullScreenCover` and `popover`
  presenting hosting controllers, with `presentationDetents`; `alert` and `confirmationDialog` as
  `UIAlertController`s; `dismiss`.
- **UIKit interop.** `UIHostingController` (with `sizingOptions` and `safeAreaRegions`), `UIHostingConfiguration`
  for cells, `UIViewRepresentable` and `UIViewControllerRepresentable` with coordinators.

Each shown view has a node that keeps its state. When state changes, the nodes that read it are marked and updated
together before the next layout, outermost first; writing a value equal to the one there changes nothing. A view is
compared with its last description and isn't updated again when it's equal (for `Equatable` views and views of
plain values) and its environment is unchanged. An environment modifier that sets the values already there passes
the same environment on, so views below `.font`, `.foregroundStyle`, `.buttonStyle` and the like can skip too.
When a sheet, cover or popover is dismissed, a pushed screen is popped or a hosting controller is released, its
views are removed: `onDisappear` runs, tasks are cancelled and representables are dismantled. Nodes
create UIKit views only where something is drawn or handles touches: text is a `UILabel`, a color or shape a view
with a shape layer, and stacks, padding and frames only position their children.

</details>

<details>
<summary>Limits (54 items)</summary>

- **Animation is UIKit's.** `withAnimation`, `withTransaction` and `animation(_:value:)` animate the update they
  cause with a UIKit view animation: views move, resize and change opacity along the animation's curve (timing
  curves as UIKit's ease curves, Bézier and circular ones as ease-in-out, springs as UIKit springs with the same
  damping), and views that appear fade in, whatever their `transition`; views that disappear go at once, and custom
  `CustomAnimation`s run for their duration on an ease-in-out curve. `animation(_:value:)` animates the whole
  update its value changes in, not only its own subtree, and colors, fonts and text change at once.
  `animation(_:body:)` applies its modifiers at once, and `matchedGeometryEffect` and `contentTransition` do
  nothing. Pushes, presentations and their dismissal animate as UIKit's do. What can drive its own frames does move: `KeyframeAnimator` and `keyframeAnimator` re-render
  their content on an animation timeline with `KeyframeTimeline`'s values (linear, cubic, spring and move keyframes),
  and `PhaseAnimator` steps through its phases for each phase's animation's duration, switching rather than
  interpolating. `Animation`'s curves, springs and `CustomAnimation`s compute their values (`animate(value:time:context:)`),
  as do `UnitCurve` and `Spring` (`value(…)`, `velocity(…)`, `update(value:velocity:target:deltaTime:)`), so a
  `TimelineView(.animation)` that samples them moves. A `Transition`'s `apply(content:phase:)` renders any phase;
  inserted and removed views only ever show the identity phase. `GeometryEffect`s apply their affine part.
- **Fields are one line.** `TextField`'s `axis: .vertical` initializers compile, and the field stays one line.
- **`Button(role:action:)`** (iOS 26) is labelled with its role's name, Cancel, Close, Done or Delete, where iOS may
  show a symbol.
- **Lazy stacks and grids aren't lazy.** `LazyVStack`, `LazyHStack`, `LazyVGrid`, `LazyHGrid` and `List` make all
  their rows at once, so very long lists cost memory and time. `List` draws rows, separators and section headers in
  a scroll view, not a `UITableView`. Rows swipe to reveal their `swipeActions` with UIKit's swipe controller (the
  first button nearest the edge, destructive ones red and others gray or their `tint`, a full swipe running the
  first), rows of `onDelete` swipe to a Delete unless `deleteDisabled`, and `refreshable` pulls to refresh. A button's
  label in a swipe action shows its icon alone when it has one. `listRowSpacing`, `listSectionSpacing`,
  `listRowSeparatorTint` and `headerProminence` are drawn; `listSectionSeparator` and `listSectionSeparatorTint`
  are accepted, as sections have no separator lines of their own. In edit mode (from an
  `EditButton` in the list) rows with `onDelete` get a delete button and rows with `onMove` up and down buttons,
  where iOS has a drag handle.
- **`onAppear` runs when the view is first shown**, including views in a scroll view that aren't scrolled into view
  yet; `onDisappear` when it's removed. A hosting controller that's dismissed or popped and then shown again starts
  its content over, with new state, where iOS keeps it. Tab switches and covering a screen don't run
  `onDisappear`.
- **What counts as unchanged.** State writes and environment values are compared when they're `Equatable`, plain
  values, the same object, or the same copy; other values (closures, most structs holding objects or existentials)
  count as changed, so their views update. `onReceive` keeps its subscription while it's given the same publisher
  (by `Equatable` or bit for bit, such as `model.$value`), and subscribes again when it's given another one.
- **`task` takes a `@Sendable` action** that runs on the actor it's written on (the main actor in a `body`),
  rather than iOS's `sending`, `@isolated(any)` one, and has no `name:`, `file:` or `line:` parameters. Actions
  that capture non-`Sendable` values from outside the main actor don't compile.
- **`ForEach` with repeated ids** matches the repeated elements to the old views in order rather than warning.
- **Layout details.** Stacks use a spacing of 8 between any two views rather than spacing per pair of view kinds.
  A modifier on a group of several views applies to the group as one view. `safeAreaInset` stacks its content
  next to the view instead of insetting the view's safe area, and `ignoresSafeArea` grows a view into the host's
  safe area only on edges where it touches it. `GeometryReader` and `onGeometryChange` update on layout passes, not
  while a scroll view scrolls; `visualEffect`, `scrollTransition` and the scroll visibility callbacks update on
  layout and as the scroll view they're in scrolls. `containerRelativeFrame` sizes from the nearest scroll view, or
  else the hosting view's safe area, without the scroll view's content margins. `scenePadding` is 16 points.
- **Visual effects.** `visualEffect` and `scrollTransition` apply offset, scale, rotation, opacity and
  `transformEffect` (split into a rotation, a scale and a rotation; a projection's perspective row is dropped, and
  `rotation3DEffect` is flattened as the view modifier's is), and the color filters and blur, in order but all before
  the transforms; `blendMode` does nothing. Interactive scroll transitions blend the identity and
  edge phases' effects as the view crosses the threshold, and `.centered` counts as half visible.
- **Scroll targets.** `scrollTargetBehavior(.paging)` pages as UIKit does; other behaviors, `.viewAligned` and your
  own, get `updateTarget(_:context:)` called when a drag ends, with the proposed resting place. View alignment lines
  up with the frames of the scroll view's laid-out views (the level with the most of them), not only those under
  `scrollTargetLayout()`.
- **Scroll visibility.** `onScrollTargetVisibilityChange` reports the ids of `ForEach` elements in the scroll view
  inside, not views with `.id(_:)` or `scrollTargetLayout()`.
- **Liquid Glass.** `glassEffect` draws a translucent fill of the system background (or the tint) in the shape,
  without blur, refraction or morphing; `GlassEffectContainer`, `glassEffectID` and `glassEffectUnion` lay out
  their content as it is. `.glass` and `.glassProminent` buttons look like `.bordered` and `.borderedProminent`.
  `scrollEdgeEffectStyle` and `scrollEdgeEffectHidden` draw no edge effect.
- **Representables are sized from `sizeThatFits(_:uiView:context:)`** when given, otherwise from the UIKit view's
  intrinsic content size, filling the offer where it has none.
- **Custom accessibility content** has no rotor on Android: content of `.high` importance is read after the value,
  and the rest after the hint, as "label: value". Action categories are ignored; `accessibilityActions` takes its
  actions from the buttons in its content and ignores other views.
- **Rendering images.** `ImageRenderer` lays its content out in a hosting view of its own each time it renders, so
  the content's `onAppear` and `onDisappear` run once per render. `render(rasterizationScale:renderer:)` draws a
  bitmap, not vector commands; `colorMode` is always sRGB and `isObservationEnabled` doesn't make it re-render.
- **Color pickers** show AndroidKit's own `UIColorPickerViewController` (Android has none), and the `CGColor`
  binding gets sRGB colors. `Color.mix`'s `.perceptual` space is Oklab; gradients interpolate their sRGB
  components whatever `Gradient.colorSpace(_:)` says.
- **Sizing and regions.** `presentationSizing` does nothing: Android's sheets span a phone's width as compact-width
  sheets do on iOS, and AndroidKit's span tablets too, with their height from `presentationDetents`.
  `GeometryProxy.reservedRegions(kind:)` is always empty, as Android tells native code of no hinge (it's only in
  Jetpack WindowManager), matching UIKit's `reservedRegions(kind:)`. `GeometryProxy.safeAreaInsets` is zero.
  `defaultScrollAnchor` places the initial offset once, on the scroll view's first layout, and its `.sizeChanges`
  anchor moves the offset by the anchor's share of each change of the content size, wherever the user scrolled.
  `safeAreaBar` is laid out as `safeAreaInset` is, with no edge effect; `labelIconToTitleSpacing` and
  `labelReservedIconWidth` apply to the default label style. `sharedBackgroundVisibility` does nothing, as toolbar
  items have no shared background.
- **Private API.** Of the underscored environment values and modifiers that apps reach for on iOS, only
  `EnvironmentValues._lineHeightMultiple` is there: `Text` applies it, and `lineSpacing`, through a paragraph style
  that keeps the text's alignment. The others aren't; use a UIKit label instead.
- **Text.** Markdown in localized strings isn't parsed; `AttributedString(markdown:)` is, for inline syntax only
  (see [Text](../uikit/text.md#text)). `TextField` is a single-line `UITextField`, also with
  `axis: .vertical`. `Text(Image)` is a text attachment; symbols take the font's size and the text color, and sit
  on the baseline rather than centered on the capital height.
- **Pickers** read each option's value from a `.tag(_:)` on the option itself, not one inside it or from
  `ForEach` ids.
- **Shapes and `Canvas`.** `Path.trimmedPath(from:to:)` trims a flattened copy of the path, so curves come back as
  lines. Shapes compose (`offset`, `scale`, `rotation`, `transform`, `size`), and `fill`, `stroke` and `strokeBorder`
  return `FillShapeView`, `StrokeShapeView` and `StrokeBorderShapeView`; boolean operations (`union`, `intersection`
  and the like) aren't there. `Path.strokedPath(_:)` and `CGPath.copy(strokingWithWidth:…)` outline the stroke as polygons filled with the
  nonzero rule, flattening curves, rather than as iOS's curves. `@Animatable` takes the type of
  each property from its annotation, or from a floating-point literal or `CGFloat(…)` initializer, and leaves out
  (with a warning) any other property without one, and properties with attributes such as property wrappers.
  `Canvas`'s `GraphicsContext` is a value with its own transform, opacity, blend mode, clips (also inverse, and
  `clipToLayer` masks) and filters: while a filter or mask is on, each drawing operation is drawn offscreen, filtered
  pixel by pixel (color matrices, brightness, contrast, saturation, hue rotation, inversion, luminance to alpha,
  alpha threshold, box-approximated blur, shadows, projection transforms' affine part) and composited. It draws
  paths, text (`resolve(_:)`, `draw(_:at:anchor:)`), images (template images in their shading), `drawLayer` groups
  and the views in `Canvas(symbols:)` tagged for `resolveSymbol(id:)`. Shadings are colors, styles, linear, radial
  and conic gradients and tiled images; gradient options are ignored, `.backdrop` draws nothing, and Metal shaders
  (`Shader`, `ShaderLibrary`, the shader filters and `colorEffect`-style effects) are unavailable on Android.
- **`AsyncImage`** loads each time the view appears, with no cache beyond `URLSession`'s; `_AsyncImageLoader.load`
  (and `_AsyncImageLoader.loadRequest`, for `AsyncImage(request:)` with headers or another method) can be replaced
  to load images another way.
- **Tabs.** `Tab`s in a `TabSection` go in the tab bar after the tabs before them, without the section's header, as a
  phone's tab bar has no sections or sidebar; the search role's tab is an ordinary tab with a magnifying glass. Tab
  customization (`TabViewCustomization`, a codable value that keeps what you write into it, `customizationID`, `customizationBehavior`, `defaultVisibility` for the
  sidebar), `tabPlacement`, `help`, `contextMenu`, `swipeActions`, drag and drop, and `sectionActions` on tabs are
  accepted and do nothing; `hidden`, `disabled`, `badge` and the accessibility label, hint, value and identifier
  reach the tab bar item.
- **Bottom accessory, section actions, find and text selection.** `tabViewBottomAccessory` shows its content in a
  capsule above the tab bar, and the pages' safe area ends above it; the tab bar never minimizes, so
  `tabViewBottomAccessoryPlacement` is always `.expanded` inside it (and nil in the pages and in a paged tab view,
  which shows no accessory). `sectionActions` puts its content at the trailing end of the section's header line,
  in the tint color with the borderless button style; a section without a header gets a header of just the
  actions. A `TextEditor` has UIKit's find navigator: `findNavigator(isPresented:)` shows and closes it,
  `findDisabled` removes it and `replaceDisabled` leaves out its replace row. The `selection:` forms of
  `TextField` and `TextEditor` keep the binding on the selection and move the selection when it's set; of a
  multi-range selection only the first range is used, and the field or editor reports selection changes only while
  it's being edited.
- **Tables.** A `Table` in a compact width (a phone, unless the environment's `horizontalSizeClass` says regular)
  shows its first column as a list, as iOS does on iPhone; in a regular width it shows every column under a header
  row, in a plain list. Tapping a sortable column's header sorts by it, the second tap reversing the order. Column
  customization and `TableColumnCustomization` are kept and not used, and columns can't be resized or reordered.
  `TableColumn`'s string columns compare with `String.StandardComparator.lexical` by default, where iOS uses
  `.localizedStandard`, which Foundation on Android doesn't have. Columns of optional values sort rows without a
  value first, and Boolean columns sort false first. A row's `contextMenu` is kept and, like a view's,
  not shown yet; row `draggable`, `dropDestination`, `itemProvider` and `onInsert` do nothing.
- **`ShareLink`** shares `String`s, `URL`s and `AttributedString`s as themselves and exports other `Transferable`
  items to files in the temporary directory first, named by `suggestedFileName` or else the `SharePreview`'s title;
  a `message` is shared as text before the items and a `subject` is the subject for the activities that take one.
  The preview's title is the title Android's sharesheet shows over what's shared (`EXTRA_TITLE`, and the files'
  clip label); its image and icon aren't shown.
- **Touches.** A tap gesture's area is the view's whole frame, whatever its shape, and the content it draws outside
  that frame (an `offset` view), as on iOS.
- **Tint and gestures.** As on iOS, `Button`s, `Color.accentColor` and `tint` with no style follow the tint color the hosting
  view inherits from UIKit, and change when it does. A gesture in progress keeps its recognizer while the view
  updates; `DragGesture`'s `minimumDistance` is the distance a pan moves before it begins (10 points by default
  here).
- **Materials are flat** translucent colors, and `blendMode` draws the view normally.
- **Color filters and blur.** `blur`, `brightness`, `contrast`, `saturation`, `grayscale`, `hueRotation`,
  `colorInvert`, `colorMultiply` and `luminanceToAlpha` draw the view into an image and filter it, with the values
  iOS gives (the matrices on straight sRGB values, a blur's standard deviation its radius). The image is in device
  pixels, so a blur inside a rotation is blurred after the turn, and an opaque blur of a rotated view keeps to its
  bounding box. An opaque blur always blurs the flattened view: iOS leaves a view made of several layers unblurred
  there unless it's in a `drawingGroup`. Blurs wider than 6 pixels run on a smaller copy, within a few levels of the
  exact Gaussian. A material or `UIVisualEffectView` inside a filtered view blurs only what's in the filtered view
  in the software renderer, and is a frosted tint with Vulkan. `drawingGroup`'s `opaque` and `colorMode` don't
  change the drawing.
- **Keyboard shortcuts, commands and menus.** `keyboardShortcut` makes the button's shortcut a key command of the
  hosting controller it's in, with Ctrl (or Meta) standing in for Command, and holding Ctrl lists the shortcuts, as
  iPadOS does with Command. A scene's `commands` (`CommandMenu`, `CommandGroup`) put their buttons in UIKit's main
  menu, whose shortcuts work the same way; Android has no menu bar to show the menus in, and `CommandGroup(replacing:)`
  adds its buttons to the group's menu rather than replacing the system's, which Android doesn't have.
  `contextMenu` shows its items (and preview) in UIKit's context menu on a long press. `textSelection(.enabled)`
  offers Copy, for the whole text, from a long press, rather than selecting a range.
- **Navigation.** A pushed or presented screen gets the environment of the view that showed it, and updates when
  that view does. `NavigationSplitView` shows its columns side by side in a regular width (the sidebar 320 points
  wide unless `navigationSplitViewColumnWidth` says otherwise) and as one stack in a compact width, starting at
  `preferredCompactColumn`. `toolbar` items go in the navigation bar or the bottom toolbar; keyboard toolbars
  aren't shown, and `toolbarTitleMenu` and `toolbarOverflowMenu` are menus in the bar. Toolbar customization,
  minimization and vertical toolbars are accepted and do nothing. Menu-style pickers show a `UIMenu`; the wheel and
  inline styles show one too.
- **Apps and scenes.** `@main struct MyApp: App` starts the app through UIKit's application and scene delegates
  and shows the first `WindowGroup`; Android shows one window, so `openWindow` and `dismissWindow` do nothing,
  other window groups and the scene modifiers about window size and placement are kept and not used, and
  `Commands` are built and never shown. `scenePhase` follows the app's state. `onOpenURL` and
  `onContinueUserActivity` get the URLs and activities the scene delegate receives. `statusBarHidden`,
  `persistentSystemOverlays` (immersive mode) and `defersSystemGestures` reach the hosting controller.
- **Core Data.** `@FetchRequest` and `@SectionedFetchRequest` fetch from the environment's `managedObjectContext`
  (a context with no store, which finds nothing, until one is set) and fetch again when the context reports changed
  objects or the request's predicate, sort descriptors or section key path change. Changes aren't animated, whatever
  `animation` or `transaction` says. When a parent makes the view again, its initializer's request replaces changes
  made through `$property` or the results only if it differs from the one it gave before; format predicates and
  key-based sort descriptors made the same way count as the same, and ones made from closures only if they're the
  same objects. `sortDescriptors` reads back only `SortDescriptor`s that were set as such: Android's Foundation has
  no key-value coding to turn an `NSSortDescriptor` into one. As on iOS, a section is a run of neighbouring objects
  with the same identifier, so sort by it first.
- **Storage.** `@AppStorage` reads and writes `UserDefaults` (the `defaultAppStorage` store, or `.standard`) and
  updates the view when the value changes, in this view or elsewhere. `@SceneStorage` keeps its values for the
  life of the process only, as Android restores no scene state.
- **Search.** `searchable` puts a `UISearchController` in the navigation item inside a `NavigationStack`, and a
  search bar above the content elsewhere. Tokens, scopes, suggestions (shown as a menu), `isSearching`,
  `dismissSearch`, `searchFocused` and `searchSelection` work, the selection reported while the field edits, and
  `searchPresentationToolbarBehavior(.avoidHidingContent)` keeps the navigation bar while searching; the search
  toolbar and tab activation behaviors are accepted and do nothing.
- **Dialogs.** `alert` and `confirmationDialog` for an item or an error show a `UIAlertController`, as the other
  forms do; dialog icons, severities and suppression toggles aren't shown. `inspector` is a sheet.
  `dismissalConfirmationDialog` asks before a sheet is swiped or backed away.
- **Focused values** are published while the view publishing them is on screen (there is no keyboard focus to
  follow), the latest publisher winning.
- **Drag and drop and files.** `onDrag`, `draggable`, `onDrop` and `dropDestination` use UIKit's in-app drag and
  drop. `fileImporter`, `fileExporter` (for `Transferable` items) and `fileMover` show the document picker. The
  file dialog options are macOS options and do nothing. `Transferable` and `TransferRepresentation` are there, with
  `DataRepresentation`, `FileRepresentation` (exported files keep their names), `CodableRepresentation` and
  `ProxyRepresentation`;
  document-based apps (`DocumentGroup`, `FileDocument`) aren't.
- **Not shown yet:** `onScrollPhaseChange` and `symbolEffect` are accepted and do nothing. Gesture `inputKinds` matter only when they leave out direct touches, the only kind Android reports, and
  then the gesture never runs. Images' `variableValue` isn't drawn. `#Preview` and `@Previewable` expand to nothing, as previews
  don't run on Android (see [Previews](#previews)).
- **Menus and control groups.** `menuStyle(_:)` takes your own `MenuStyle`s, whose `makeBody(configuration:)` can
  show `Menu(configuration)`; the built-in styles show the platform's menu button. `ControlGroup`'s `.menu` and
  `.compactMenu` styles put the controls in a menu opened from the group's label, one per row (Android's menus can't
  put them side by side), and `.navigation` shows them side by side as borderless icons.
- **Date formats.** `.timer(countingDownIn:)`, `.timer(countingUpIn:)` and `.stopwatch(startingAt:)` write a clock
  (`4:59`, `1:04:59`, `0:05.32`), with hours only from an hour on (minutes go past 59 when `showsHours` is false).
  `.offset(to:)` writes months and years as weeks and days, as Android's Foundation can't name them in a length of
  time, and `.reference(to:)` names one field (the largest that isn't zero) and doesn't use `thresholdField`.
  `Text(timerInterval:)` shows the time when the view updates rather than counting by itself.
- **Controls.** `Stepper` sends editing callbacks around each button activation. Holding a button does
  not repeat the step. `MultiDatePicker` and the graphical date picker style draw a plain month grid. `TextField`'s
  `selection:` initializers don't report the selection, and formatter initializers read text back only with
  number and date formatters. A collapsed `Section` hides its rows behind its header, which toggles it. Gauges, date
  pickers, group boxes, forms and the other styled controls read their style from the environment, where the style
  modifiers (`gaugeStyle(_:)` and the like) put it.
- **Not on Android:** Assistive Access, the camera capture and external accessory scenes, and Apple Pencil's
  preferred actions.
- **Rotors.** TalkBack has no rotors, so the `accessibilityRotor` modifiers (with entries, entry models, text
  ranges or a system rotor) and `accessibilityRotorEntry(id:in:)` return the view unchanged and never call the
  entries closure. `AccessibilityRotorEntry`, `AccessibilityRotorContent`, `AccessibilityRotorContentBuilder` (with
  `ForEach`, `Group`, `if`, `switch` and `for`) and `AccessibilitySystemRotor` are there, so views that add rotors
  compile and draw as on iOS. UIKit's custom rotors do reach TalkBack, as actions (see
  [Accessibility](../uikit/accessibility.md#accessibility)).
- **Anchors.** `anchorPreference` and `transformAnchorPreference` give anchors in window coordinates, and `Anchor`
  values are rectangles and points as they were made, not converted to the reading view's space.
- **Transforms.** `transformEffect` and `projectionEffect` transform the view's drawing about its top-leading
  corner; a projection's perspective row is dropped. `rotation3DEffect` draws the rotated view flattened onto the
  screen, without perspective, so a turn about x or y only narrows the view along the other axis.
- **Feedback and hints.** `sensoryFeedback` plays Android haptics through UIKit's feedback generators (success,
  warning and error as notifications, the impacts as impacts and the rest as a selection change or an impact)
  when its trigger changes and its
  condition, if any, holds. `help` becomes the view's accessibility hint, as there is no pointer to hover with.
  `onContinuousHover` follows a mouse or stylus that hovers (`UIHoverGestureRecognizer`).
- **Settings kept in the environment.** `badgeProminence`, `buttonSizing`, `lineHeight`, `materialActiveAppearance`,
  `springLoadingBehavior`, `symbolColorRenderingMode`, `symbolVariableValueMode`, `textSelectionAffinity`,
  `toolbarTitleAlignment`, `allowedDynamicRange`, `writingToolsBehavior`, `listItemTint`, `containerShape`, the
  text alignment and writing direction strategies and `typesettingLanguage` set their environment values, which
  AndroidKit's own views don't read yet; the `Image` and `Text` forms return the view as it is.
  `typeSelectEquivalent`, `interactionActivityTrackingTag`, `backgroundExtensionEffect`, the text
  input border and formatting controls, `sliderThumbVisibility`, `scrollGestureAxisLock`, `scrollInputBehavior`,
  `copyable`, `cuttable`, `pasteDestination`, the tab view sidebar's header,
  footer and bottom bar, `searchDictationBehavior`, `paletteSelectionEffect` and the selection form of
  `contextMenu` are accepted and do nothing. `environment(\.undoManager)` is one `UndoManager` for the app.
- **Navigation transitions and tab bar behavior.** `navigationTransition` (`.automatic`, `.zoom`, `.crossFade`),
  `matchedTransitionSource`, `glassEffectTransition`, the symbol transitions, `tabBarMinimizeBehavior` and the tab
  bar placements are accepted; pushes and presentations use the standard transitions and the tab bar stays at the
  bottom.
- **`ConcentricRectangle`.** AndroidKit's containers have square corners, so a concentric corner takes its minimum
  radius, or none, and a fixed corner its radius.
- **Hover, split arrangements and other platforms' input.** `hoverEffect`, `hoverEffectDisabled` and
  `defaultHoverEffect` draw nothing (`HoverEffect` is a plain value), and the split arrangement and overlay arrangement modifiers and
  `containerCornerOffset` are accepted and do nothing. `textScale(.secondary)` draws
  text at the smaller sizes measured on iOS, in the same line height; between the measured sizes it interpolates,
  so a glyph run can be a fraction of a point wider or narrower than on iOS.
  TalkBack has no direct touch areas, drag and drop points, labeled pairs, linked groups or default focus, so
  those accessibility modifiers are accepted and do nothing too. `environment(\.rename)` is the action
  `renameAction(_:)` set.
- **Date ranges** (`Text(_:)` with a `ClosedRange<Date>` or `DateInterval`, and the same in a string
  interpolation) are written when the text is made, in the device's locale and time zone, not the environment's.

</details>

## Previews

Xcode previews compile and are left out of the app: Android has no canvas to show them on. As on iOS, the preview
types are DeveloperToolsSupport's ([Previews.swift](../../Sources/DeveloperToolsSupport/Previews.swift)), which UIKit and
WidgetKit re-export (and SwiftUI through UIKit), and each framework declares the `#Preview` forms for its own
content:

<details>
<summary>More about Previews</summary>

- **UIKit** ([Previews.swift](../../Sources/UIKit/Implemented/App/Previews.swift)): a `UIView` or a `UIViewController`,
  optionally named, with traits, and with `arguments:`. A file that imports only UIKit can declare them.
- **SwiftUI** ([Macros.swift](../../Sources/SwiftUI/Core/Macros.swift)): a view, its body a `@ViewBuilder` (several views,
  `@Previewable` state), with traits (`.modifier` of a `PreviewModifier` too) and `arguments:`. `PreviewProvider`
  and the `preview*` view modifiers are there too.
- **WidgetKit** ([Previews.swift](../../Sources/WidgetKit/Previews.swift)): a widget `as:` a family (`.systemSmall`, …,
  `.accessoryInline`), with a `timeline:` of entries (`PreviewTimelineBuilder`) or a `timelineProvider:`.

Traits are `.defaultLayout`, `.sizeThatFitsLayout`, `.fixedLayout(width:height:)` (and with `depth:`), the four
orientations and `.assistiveAccess`.

DeveloperToolsSupport also has Xcode's library items ([Library.swift](../../Sources/DeveloperToolsSupport/Library.swift)):
`LibraryItem` with its categories, `LibraryContentBuilder` and `LibraryContentProvider`, whose `views` and
`modifiers(base:)` are empty unless the provider lists items. They're plain values, as Xcode reads them from the
source: a provider gives back what it lists, and an item's snippet is never run. `PreviewArguments` is there for
`#Preview(arguments:)` (not `Sendable`, as on iOS), and `ColorResource` and `ImageResource` compare and hash by name
and bundle.

</details>

<details>
<summary>Limits (2 items)</summary>

- **Previews never run.** `#Preview` expands to nothing: its arguments and body are type-checked, so a preview that
  doesn't compile on iOS doesn't here either, but none of it is in the app. `@Previewable` does nothing. Traits
  carry no value, and `PreviewRegistry` types are never looked for (the deprecated `preview` they have by
  default is an empty `Preview`). As on iOS, a widget preview's `timeline:` must list at least one entry.
- **Not provided:** `Preview`'s initializers (which the macro expansions call on iOS; WidgetKit's widget forms are
  there, kept by type only), `PreviewCamera`, the `__designTime*` functions Xcode's preview builds use, and the widget
  previews that need relevance or Live Activities, which WidgetKit doesn't have here.

</details>
