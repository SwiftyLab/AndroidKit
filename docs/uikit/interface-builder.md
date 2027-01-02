[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Interface Builder files

Android has no Objective-C runtime to decode `.xib` and `.storyboard` files with, so
[IBCodegen](../../Tools/IBCodegen) compiles them to Swift ahead of time. It's a separate package, like the stub generator,
that runs on the Mac or in the container. For each document, it writes a Swift file that builds the objects in
code. The file sets their attributes, adds their constraints, gestures, cell prototypes and bar items, connects
outlets and actions, and registers the document. A registry file, `InterfaceBuilderFiles.registerAll()` (rename
it with `--namespace`), registers them all. The app calls it once at launch, before anything loads a nib: at the top of
`application(_:willFinishLaunchingWithOptions:)`. The main storyboard (`UIMainStoryboardFile`, or a scene
configuration's `UISceneStoryboardFile`) loads just after that, as the delegate's or scene delegate's window:

<details>
<summary>More about Interface Builder files</summary>

```sh
swift run --package-path Tools/IBCodegen ibcodegen generate --output Sources/MyApp/InterfaceBuilder \
    --module MyApp --swift-sources Sources/MyApp Sources/MyApp/Resources
```

Add the output to the app's own target, since it sets the app's outlets and calls its actions. It's wrapped in
`#if !_runtime(_ObjC)`, so an iOS build of the same target ignores it and keeps the real files.
`--swift-sources` points to the app's Swift, where the generator finds each `@IBAction` and `@IBSegueAction` to
know what to call. Selectors it doesn't find there are guessed from their name and reported. By default documents
are registered for any bundle, so every `bundle:` argument finds them. `--bundle <expression>` (`Bundle.module`, for
example) registers them for that bundle only; `bundle: nil` means the main bundle, as on iOS. `--import` adds
imports, and `ibcodegen coverage` reports how much of each document the generator understands.

An app split into modules gives the generator more to check against. `--swift-sources <Module>=<path>` reads another
module's Swift (pass every module's, not only the ones this one imports), and `--framework-sources UIKit=<path>`
reads a framework's, such as AndroidKit's `Sources/UIKit` and `Sources/QuartzCore`. With them, the generator does
at compile time what iOS's nib loader does at run time:

- A custom class that isn't in the module the document names is made as the element's UIKit class, as iOS does
  once it logs "Unknown class". So is a generic class, which iOS can't make from its name either (a storyboard
  `creator` can, but what the document connects to it is left out here). A class's `@objc(Name)` is understood.
- A class the generated code can't name, as it's in a module this one can't import or isn't public, is made by name
  at run time with `IBRuntime.make(className:_:_:)`, typed as its closest superclass that it can name.
- A view connected to an outlet declared as a subclass of the view's class in the document (a plain label in a
  `FancyLabel?` outlet) is made of the outlet's class, with a warning ("outlet detail of Owner: UILabel promoted to
  FancyLabel"). iOS's key-value coding puts the document's object in the outlet anyway and the app goes on; Swift
  can't hold it, so the view gets the subclass's initializer and members as well, which iOS's doesn't.
- A table or collection view cell's content view with a custom class is made of that class, with its runtime
  attributes, and the cell uses it in place of its own (`IBRuntime.contentView(_:of:)`), as iOS decodes it.
- A cell's constraint between the cell and a view in its content view (a legacy document, where the content view is
  a plain `<view>`) is written between the content view and that view, and the content view holds it. The content
  view always has the cell's bounds in a collection view, so the layout is the same, and sizing the content view
  (`contentView.systemLayoutSizeFitting(_:)`) finds the constraints, as on iOS. In a table cell with an accessory,
  the trailing edge is the content view's, not the cell's.
- A runtime attribute that key-value coding can't set on iOS is left out with a warning, as iOS logs "Failed to
  set" and goes on: a key no class in the chain declares, or a Swift property that isn't `@objc`,
  `@IBInspectable`, `@IBOutlet`, `dynamic` or an `override`. The exception is `cornerRadius` on a view whose class
  declares no such property: iOS views take it for their layer's corner radius, so it sets `layer.cornerRadius`.
- A property, outlet, action or runtime attribute whose member is marked `@available(Android, unavailable)` (itself,
  or through its type or extension) is left out with a warning, as code built for Android can't use it.
- A button with a configuration (a style other than Default) shows the configuration's title, as iOS does: the
  states' titles Interface Builder also saves for it (often its placeholder "Button") aren't set.
- A page view controller scene keeps its transition style, navigation orientation and spine location, which
  `UIPageViewController(coder:)` reads from the scene.
- A stack view that the document gives layout margins arranges its subviews inside them
  (`isLayoutMarginsRelativeArrangement`), and one without margins at its edges, whatever its
  `layoutMarginsRelativeArrangement` attribute says, as iOS decodes it.
- A text field or text view doesn't capitalize unless its text input traits say how
  (`autocapitalizationType` is `.none`), as iOS decodes it; one made in code starts at `.sentences`. A search bar
  keeps `.sentences`.
- A map view gets its map type, `showsUserLocation`, what it shows (buildings, compass, points of interest,
  scale, traffic) and which gestures it allows.
- Outlets, actions and runtime attributes of another module's class that aren't public go through key-value coding,
  which is what iOS uses for all of them. `--key-value-documents <path>` gives a module's generation the other
  modules' documents. It then writes `<namespace>KeyValues.swift`, which sets and calls by name what those documents
  connect to this module's classes, and `registerAll()` registers it with `IBRuntime.registerKeyValueCoding`. The
  other modules' generated code calls `IBRuntime.setValue(_:forKey:of:)` and `IBRuntime.perform(_:on:sender:event:)`
  where it can't name the member. A key that no module registered logs.

The generator only decides where it read the class's whole superclass chain; otherwise it writes what the document
says, as before. Each decision is reported as a warning.

Registered documents work through the usual API:

- `UINib(nibName:bundle:)` with `instantiate(withOwner:options:)`, and `Bundle.loadNibNamed(_:owner:options:)`.
  File's Owner is the owner passed in, and outlets and actions to it connect to it. Every object built gets
  `awakeFromNib()` once the document's connections are made. A nib looks up its registration each time it
  instantiates, so a `UINib` made before `registerAll()` (in a `static let`, say) still loads.
- A storyboard scene's top-level objects besides its controller (a custom object made to be a data source, a
  gesture recognizer) live as long as the controller, so a weak outlet to one keeps it, as on iOS. A nib's
  top-level objects are held until the main run loop's turn ends, as iOS autoreleases them: one that only a weak
  outlet holds is still there in `viewDidLoad()`, and gone after the turn unless something keeps it.
- A custom view's `awakeAfter(using:)` is called once its properties, subviews and own constraints are set, before
  its superview gets it. What it returns takes its place: it's the subview, the item of its superview's constraints,
  the outlet and what gets `awakeFromNib()`. iOS declares this method on `NSObject`; here it's on `UIResponder`.
- An embed segue with an identifier asks the source's `shouldPerformSegue(withIdentifier:sender:)` as its view
  loads, as on iOS. When that refuses, `performSegue(withIdentifier:sender:)` embeds it later. The embedded view
  fills the container with autoresizing, or, if `prepare(for:sender:)` turned its
  `translatesAutoresizingMaskIntoConstraints` off, with constraints to the container's edges, as on iOS.
- An optional outlet connected to an object of an unrelated class (a `UIView` in a `MyLabel?` outlet) is left nil,
  with a warning that names the document, the outlet and its owner's class. iOS's key-value coding sets it anyway
  and the app goes on; Swift can't hold it. A non-optional outlet or argument of the wrong class still stops the app.
- A view controller's `loadView()` uses the view from its storyboard scene, or else a nib named by `nibName`, or else
  one named after its class, without "Controller" first and then with it, as on iOS.
  `UITableViewController` and `UICollectionViewController` check the same way before making their default view.
- `UIStoryboard(name:bundle:)` with `instantiateInitialViewController()`, `instantiateViewController(withIdentifier:)`
  and the `creator` versions. Navigation, tab bar and split view relationships set the container's children.
  Container views run their embed segues, with `prepare(for:sender:)`, while the container's view loads. Storyboard
  references load the other storyboard's scene.
- Segues from controls, bar button items, gesture recognizers and `performSegue(withIdentifier:sender:)` run through
  the segues of [App controllers](navigation-and-presentation.md#app-controllers) (show, show detail, present with its presentation and
  transition styles, popover, unwind), with `shouldPerformSegue(withIdentifier:sender:)` and `prepare(for:sender:)`.
- Table and collection view prototypes are registered under their reuse identifiers. `register(_:forCellReuseIdentifier:)`,
  `register(_:forHeaderFooterViewReuseIdentifier:)`, `register(_:forCellWithReuseIdentifier:)`,
  `register(_:forSupplementaryViewOfKind:withReuseIdentifier:)` and the `cellNib:` and `supplementaryNib:`
  registrations take a nib whose one top-level object is the cell or view.
- Text from a document in `Base.lproj` is looked up in the strings table of the same name, with Interface Builder's
  `<object ID>.<property>` keys. Named colors come from the asset catalog, or else the value saved in the document.
  Images come from `UIImage(named:in:compatibleWith:)`, and SF Symbols from `UIImage(systemName:)`.

Swift without Objective-C rejects `@IBOutlet` on a class type, and `@IBAction` on a method that doesn't take exactly
one argument. The generated code also needs to reach private outlets. `ibcodegen strip-outlets <paths>` rewrites
the app's Swift in place so that it compiles on Android. It removes `@IBOutlet` and `@IBOutletCollection`, leaving
the `weak var` or `var` as it was. It also removes `private` and `fileprivate` from outlets, `@IBInspectable`
properties (`private(set)` too, as the generated code sets them where iOS uses key-value coding), actions and segue
actions, making them internal, and removes `@IBAction` from methods with no argument or more than one. Those
declared in a `private extension` or `fileprivate extension` move to an extension of the same type without the
modifier, written just after it (or the extension loses its `private` when they're all it has), as `internal` on
them would conflict with the extension's access: Swift warns, and a build that treats warnings as errors fails. One
inside an `#if` of the extension, or on a line with other code, gets `internal` instead. It leaves comments and strings alone. The rewritten files still compile for iOS, but iOS's nib loader can't connect to them,
so rewrite a copy that only the Android build uses. `--check` reports what it would change without writing, and
exits with 1 if anything would change. [objc-migrate](../frameworks/objectivec.md#migrating-objective-c-code) makes the same changes, and in
code shared with iOS keeps `@IBOutlet` and the `@IBAction`s it would remove inside `#if _runtime(_ObjC)`, so
iOS's nib loader still connects them.

</details>

<details>
<summary>Limits (11 items)</summary>

- **Generated ahead of time.** A changed document needs `ibcodegen generate` again. A nib that isn't registered logs
  and returns nothing (`instantiate` returns `[]`, `loadNibNamed` returns nil) where iOS raises an exception. An
  unknown storyboard stops with a message, as on iOS.
- **Outlets need the rewrite above,** and the classes that hold them must be visible to the generated code: a
  `private` or `fileprivate` class can't be a custom class in a document. Another module's internal classes and
  members are reached through key-value coding (see above), except members of a generic class, which can't be
  named without its arguments. Actions in a private extension move out of it (see above); one that can't move
  compiles with a warning.
- **Names.** Documents are registered by name, and by bundle only when generated with `--bundle`. Two documents of a
  kind with the same name in different folders get Swift types of their own (`Name_xib`, `Name_xib_2`), but at run
  time the one registered last replaces the other, as the generator and the registration warn. iOS tells them apart
  by the bundle they're in. On Android, give each module's documents a `--bundle` expression that names a different
  bundle at run time (check its `bundlePath`: modules linked into one Android library can share a bundle), or
  rename one.
- **Actions** are called directly through a target that the control, bar item or gesture recognizer keeps, not
  through the owner, which is held weakly. An action that takes an event (`tapped(_:forEvent:)`) gets the touch event
  being delivered; when the app sends the control's actions itself, it gets an empty `UIEvent`. `allTargets` shows that target, and
  `removeTarget(owner, ...)` doesn't remove a connection that a document made. An action with no target goes up the
  responder chain to a `SelectorPerforming` responder, as with code.
- **User-defined runtime attributes** become assignments to the property of the same name. A key path that isn't a
  Swift property, or KVC-only keys such as `layer.borderUIColor`, doesn't compile, unless the Swift sources read
  show that iOS can't set it either (see above), when it's left out; `layer.` colors are given as `CGColor`.
- **Size classes.** Only the values for any width and height are used. Variations, and constraints or views
  installed only for some size classes, are left out. The documents are laid out for a phone held upright.
- **Not built:** static table view cells, SwiftUI hosting controllers without a custom class, page view controller
  options from the document, and storyboard references to another bundle. The generator reports each one and leaves
  it out. Map and web views are made with their classes and only their view attributes are set, and they import
  MapKit and WebKit, which AndroidKit doesn't have.
- **`awakeAfter(using:)`** is asked of views with a custom class only, not of controllers, gesture recognizers or
  other objects. Outlets the view itself has to its subviews are set on its replacement, and a nil result keeps the
  view.
- **Segues.** A custom segue class runs its `perform()`, but `prepare(for:sender:)` gets a `UIStoryboardSegue`
  rather than an instance of that class. Segues from table and collection view cells aren't triggered by selecting
  the cell: call `performSegue(withIdentifier:sender:)` in `didSelectRowAt`. An unwind dismisses the way the
  app controllers' unwind does.
- **Colors** are read as sRGB, whatever color space the document saved them in.
- **Design-time content** (placeholder constraints, `IBDesignable` previews, simulated metrics and the canvas) is
  ignored, as on iOS.

</details>
