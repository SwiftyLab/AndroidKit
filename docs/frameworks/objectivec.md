[AndroidKit](../../README.md) / [Other frameworks](README.md)

# ObjectiveC

Macros that stand in for `#selector`, `@objc` and `#keyPath`, how to migrate Objective-C-style Swift, and key-value
coding and observing without the Objective-C runtime.

On this page:

- [Migrating Objective-C code](#migrating-objective-c-code)
  - [Migrating at build time](#migrating-at-build-time)
- [Key-value coding and observing](#key-value-coding-and-observing)

Android has no Objective-C runtime, so `#selector` doesn't compile and nothing can find a method by its name.
UIKit's target-action APIs take a target that adopts `SelectorPerforming` instead (see
[Selector.swift](../../Sources/UIKitFoundationShims/Selector.swift)). `ObjectiveC`'s macros write that conformance
from the class's methods:

<details>
<summary>More about ObjectiveC</summary>

- `#Selector(...)` stands in for `#selector(...)` and expands to `Selector("...")`, named as the Swift compiler
  names `@objc` members. The reference is type-checked, so a typo is a compile error.
- `@SelectorTarget` on a class writes `perform(_:with:)` and `responds(to:)` from the instance methods and
  properties in its body, and adopts `SelectorPerforming` and `SelectorResponding`.
- `@SelectorName("name:")` replaces `@objc(name:)`. `@objc(name:)` left in code shared with iOS is honoured too,
  also when it's kept for iOS inside `#if _runtime(_ObjC)`.
- `@SelectorName(sameAs: "load(data:)")` gives a method the selector of the method with that Swift name
  ("loadWithData:", and the bare "load"). A method in the class body that calls one declared in an extension
  forwards that one's selector, since `@SelectorTarget` can't see extensions.

Then target-action (`UIControl`, `UIBarButtonItem`, gesture recognizers, key commands, accessibility custom actions,
`CADisplayLink`) reaches the methods, and so do the selector forms of `NotificationCenter.addObserver`, `Timer`,
`Thread.detachNewThreadSelector(_:toTarget:with:)`, `Thread(target:selector:object:)` and
`perform(_:with:afterDelay:)`, which `ObjectiveC` adds, and `responds(to:)` on any `NSObject`. `objc_setAssociatedObject`,
`objc_getAssociatedObject` and `objc_removeAssociatedObjects` are there too. `#KeyPath(\CALayer.opacity)` stands in
for `#keyPath(CALayer.opacity)`, which needs the ObjC runtime, and gives the same string, "opacity".

`UIKit` doesn't re-export `ObjectiveC`, as iOS's UIKit and Foundation re-export Apple's. Its macros need swift-syntax, which would then be built (for the build
machine) by every app and test that imports UIKit, macros or not, and by UIKit's own builds; that costs minutes on a
clean build. A file that uses `#Selector` or `@SelectorTarget` changes anyway (`#selector` and `@objc` don't compile),
so adding `import ObjectiveC` there is part of the same edit. A target can also import it into all its files
for Android with `-import-module` (see [Importing a module into a whole target](README.md#importing-a-module-into-a-whole-target)),
which leaves the files' imports as they are on iOS.

</details>

<details>
<summary>Why the macros have names of their own</summary>

**Why the macros have names of their own.** `#selector`, `#keyPath`, `@objc` and `@IBOutlet` are built into the
compiler, which handles them before it looks for a macro: a macro of the same name, in an imported module or in the
same file, is never used, and without the Objective-C runtime they stay errors ("'#selector' can only be used with
the Objective-C runtime", "Objective-C interoperability is disabled", "'@IBOutlet' property cannot have non-'@objc'
class type"). The frontend's `-enable-objc-interop` doesn't help either: `#selector` then looks for `Selector` in
the `ObjectiveC` module itself (this one has it from UIKitFoundationShims, which the compiler doesn't follow), and
the generated code would need the Objective-C runtime, which Android's Swift runtime is built without; with a
`Selector` declared there, Swift 6.4.3's frontend crashes generating the code. So the macros are `#Selector`,
`#KeyPath` and `@SelectorTarget`, and code shared with iOS keeps the built-in spellings inside `#if _runtime(_ObjC)`.

</details>

<details>
<summary>Why the module is called <code>ObjectiveC</code></summary>

**Why the module is called `ObjectiveC`.** It has Apple's module name, so `import ObjectiveC` (for associated objects,
say) is the same line on iOS and Android, and module-qualified names such as `ObjectiveC.objc_getAssociatedObject`
keep working. The difference from iOS: `canImport(ObjectiveC)` is true on Android too, wherever this module is in
the build (SwiftPM builds every module into one folder, so also in packages that don't depend on it). It no longer
tells whether there's an Objective-C runtime; `_runtime(_ObjC)` does, and is what code shared with iOS should check
(`#if _runtime(_ObjC)` around `@objc`, swizzling and other runtime calls). An `#if canImport(ObjectiveC)` that guards
only `import ObjectiveC` can stay. [ObjCMigrate](#migrating-objective-c-code) rewrites the other `canImport(ObjectiveC)`
conditions.

Some Interface Builder attributes compile without the Objective-C runtime and need no change: `@IBAction` on a
method that takes exactly one argument (`@IBAction func tapped(_ sender: UIButton)`; with none or two Swift reports
"@IBAction methods must have 1 argument"), `@IBInspectable`, `@IBDesignable` and `@IBSegueAction`. `@IBOutlet`
compiles only on a property of type `AnyObject` or `Any` (or an array of them), not on one of a class or protocol
type, which most outlets are.

</details>

<details>
<summary>Migrating</summary>

**Migrating.** Import `ObjectiveC`, put `@SelectorTarget` on the class and drop `@objc`:

```swift
// iOS
class ProfileViewController: UIViewController {
    @objc func close() { dismiss(animated: true) }
    @objc(legacyTap:) func tapped(_ gesture: UITapGestureRecognizer) { /* ... */ }

    override func viewDidLoad() {
        super.viewDidLoad()
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }
}

// Android
import ObjectiveC

@SelectorTarget
class ProfileViewController: UIViewController {
    func close() { dismiss(animated: true) }
    @SelectorName("legacyTap:") func tapped(_ gesture: UITapGestureRecognizer) { /* ... */ }

    override func viewDidLoad() {
        super.viewDidLoad()
        closeButton.addTarget(self, action: #Selector(close), for: .touchUpInside)
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #Selector(tapped(_:))))
    }
}
```

| iOS | Android (`ObjectiveC`) |
| --- | --- |
| `#selector(handleTap(_:))` | `#Selector(handleTap(_:))`, giving `Selector("handleTap:")` |
| `#selector(getter: prop)`, `#selector(getter: MyType.prop)` | `#Selector(getter: prop)`, `#Selector(getter: \MyType.prop)` (a key path for an instance property named through its type) |
| `#selector(setter: title)` | `#Selector(setter: title)`, giving `Selector("setTitle:")` |
| `@objc func close()` | `func close()` in a `@SelectorTarget` class |
| `@objc(legacyTap:) func tapped(_:)` | `@SelectorName("legacyTap:") func tapped(_:)` |
| `#keyPath(CALayer.opacity)`, `#keyPath(UIView.layer.cornerRadius)` | `#KeyPath(\CALayer.opacity)`, `#KeyPath(\UIView.layer.cornerRadius)`, giving the same strings |

Names follow the compiler's rules: the first argument label is capitalised after "With" (`load(data:)` is
`loadWithData:`), except when the label's first word or the base name's last word is a preposition, which leaves
"With" out (`move(to:)` is `moveTo:`, `value(forKey:)` `valueForKey:`, `scrollTo(point:)` `scrollToPoint:`).

A method can be performed when it takes nothing, or takes the sender first and nothing else that needs a value:
later parameters must be optional (they get nil) or have defaults. The sender is cast to the first parameter's type
with `as?`; `Any` and `Any?` take it as it is, optional parameters accept nil, and `Notification` and
`NSNotification` convert either way. Overloads by sender type are tried most specific first. A setter (`setTitle:`)
assigns the cast sender; a getter is only reported by `responds(to:)`, since its value can't be returned. A
subclass marked `@SelectorTarget` overrides its superclass's methods and passes on the selectors it doesn't know.

In the Swift 6 language mode, a main-actor class (any `UIResponder` subclass) declares
`@preconcurrency SelectorResponding` in its inheritance clause, and the macro adds the rest itself:

```swift
@SelectorTarget
class ProfileViewController: UIViewController, @preconcurrency SelectorResponding { /* ... */ }
```

`@SelectorTarget(preconcurrency: true)` does the same without naming the protocol, for code shared with iOS, where
`SelectorResponding` doesn't exist and the attribute sits inside `#if !_runtime(_ObjC)`.

The Swift 5 mode needs nothing extra. In a class that isn't main-actor isolated, a `@MainActor` member is called
through `MainActor.assumeIsolated`, so its selector arriving off the main thread stops the app, the same check that
`@objc` thunks make in the Swift 6 mode on iOS.

`SelectorDispatch.failureHandler` hears of selectors that go wrong: unknown ones (iOS stops with "unrecognized
selector"), a nil or wrong-typed sender for a non-optional parameter, and calls that can't be made. Its default
writes to standard error, which logcat doesn't show, so set your own, e.g. one that writes through `Logger`.

</details>

<details>
<summary>Limits (15 items)</summary>

- **swift-syntax may see AndroidKit's `os`.** swift-syntax's SwiftSyntaxBuilder, which the macros use, imports
  `os` under `#if canImport(os)`, and SwiftPM puts every module of a build in one folder. In a build that also builds
  AndroidKit's `os` for the same machine (a Linux `swift test`, say), whether that check is true depends on which
  module finished first, and SwiftSyntaxBuilder has no build edge to `os`, so an incremental build can fail once and
  pass when run again. The macro library declares every swift-syntax product it loads (SwiftParser included), so
  its own edges are complete; the race is in swift-syntax's. Setting `SWIFT_BUILD_SCRIPT_ENVIRONMENT=1` in the
  environment of the build makes swift-syntax's manifest leave the `os` import out
  (`SWIFTSYNTAX_NO_OSLOG_DEPENDENCY`), at the cost of turning on swift-syntax's internal assertions, which slow the
  macros down; it isn't shown to remove every such failure.
- **Only the class body is read.** `@SelectorTarget` doesn't see methods declared in extensions and can't be put on
  an extension: move `@objc` methods from extensions into the class. Its conformances go in an extension at file
  scope, so a marked class nested in another type can't be `private` (make it `fileprivate`), and neither can a type
  it's nested in. A subclass of a hand-written
  `SelectorPerforming` class whose `perform` is in an extension can't be marked, as that `perform` can't be
  overridden.
- **What's left out.** Generic, `async`, throwing, static and unavailable methods, ones whose first parameter is
  variadic, `inout` or `some`, ones with a later parameter that's neither optional nor defaulted (such as a
  non-optional `UIEvent`), properties without a type annotation, and `get async` or `get throws` getters. They warn
  only when they have `@SelectorName` or `@objc(...)`; otherwise their selector is reported as unrecognized when it
  arrives.
- **A wrong sender isn't passed.** iOS would call the method anyway; here it isn't called, and the failure handler
  hears of it.
- **Names.** A bare `#Selector(name)` gives only the base name. Generated tables accept it when one method has that
  base name, but write the labels when comparing selectors (`removeTarget`, `canPerformAction`). Names never get
  "AndReturnError:" or "error:" for throwing methods. Overrides of UIKit methods declared in Objective-C answer to
  the Swift spelling (`touchesBegan:with:`, not `touchesBegan:withEvent:`); add `@SelectorName` with the iOS name
  where it has to match.
- **`perform(_:)` and `perform(_:with:)` return nothing**, where iOS returns `Unmanaged<AnyObject>!`. The result can't
  come back through `perform(_:with:)`, and an `Unmanaged` that's always nil would compile and then crash in
  `takeUnretainedValue()`. `_ = target.perform(selector)` compiles either way; code that uses the result doesn't
  compile, which shows where it needs changing. They exist only on selector targets, not on every `NSObject`.
- **`responds(to:)` and `perform` on `AnyObject`.** iOS lets code call any `@objc` method on an `AnyObject`
  (`target.responds(to: action)` with `target` typed `AnyObject`); Swift without the ObjC runtime doesn't. Cast first: `(target as? NSObjectProtocol)?.responds(to:)` or `selectorTarget(_:responds:)`. Class
  methods (`SomeClass.responds(to:)`, `instancesRespond(to:)`) aren't provided.
- **Responder chain.** In `sendAction(_:to: nil, ...)`, UIKit gives the action to the first responder that adopts
  `SelectorPerforming`, whether or not it handles it. Override `canPerformAction(_:withSender:)` with
  `responds(to:)` where a responder shouldn't take actions it doesn't handle.
- **`NotificationCenter`.** `addObserver(_:selector:name:object:)` needs a `SelectorPerforming` observer; others are
  reported and not registered. The observer isn't retained, and is dropped once it's gone. Remove it with the new
  `removeObserver(_: AnyObject)` and `removeObserver(_: AnyObject, name:object:)` overloads: an observer typed `Any`
  reaches Foundation's own, which only knows block tokens, and leaves the registration in place. Cast it to
  `AnyObject` or call `removeSelectorObservers(_:)`.
- **`Timer`.** The target gets the timer and is retained until a one-shot timer fires or a timer run from the main
  queue is invalidated. On the main thread, `scheduledTimer` runs from the main dispatch queue (Android's main thread
  runs Android's looper, not a `RunLoop`) and checks `isValid` and `fireDate` at least every 0.25 s, so invalidating,
  or moving `fireDate` to pause and resume, takes effect within that time. On Android, so does a timer made with an
  initializer on the main thread, from the moment it's made: `RunLoop.current.add(timer, forMode:)` afterwards, as iOS
  code does, changes nothing (Foundation's `add` can't be replaced), so the mode is ignored, a timer that's never added
  fires anyway, and one made on the main thread and added to another thread's run loop fires on both. If something
  runs the main `RunLoop` too, it and the queue don't fire the same fire date twice. Elsewhere (Linux), such timers wait
  for a run loop, as on iOS. A repeating timer made with an initializer off the main thread and invalidated while its
  target holds it keeps the target alive until the timer is released. `userInfo` stays nil (Foundation's is
  read-only): read `selectorUserInfo`.
- **Threads.** `detachNewThreadSelector(_:toTarget:with:)` and `Thread(target:selector:object:)` need a
  `SelectorPerforming` target; others are reported to the failure handler, and the thread does nothing.
- **Delayed perform.** `perform(_:with:afterDelay:)` uses the main queue on the main thread and the current run loop
  elsewhere; run-loop modes are ignored. `cancelPreviousPerformRequests` matches arguments with `==` for hashable
  values and by identity for objects. `performSelector(onMainThread:...)` works, and `perform(_:on:...)` for the
  main and current threads; another thread is reported and the call runs on a background queue.
- **Associated objects** are kept in a locked table keyed by the object's identity, with a weak reference to the
  owner, so a new object at a reused address never sees a dead one's values. Values are released when the table
  next notices the owner is gone, not at its `deinit` (they can still be read and cleared there), and each entry
  holds its owner's memory, not the object, until then. `OBJC_ASSOCIATION_ASSIGN` holds objects weakly, so they read
  as nil once deallocated, where iOS leaves a dangling pointer. `COPY` uses `NSCopying` when the value adopts it.
  Value-type owners are ignored.
- **`#KeyPath`** takes a key path with its root type (`\CALayer.opacity`), where `#keyPath` took a dotted name. In
  `\Module.Type.property`, the capitalised names before the last are taken for the module and type and left out, as
  the macro can't tell them from properties. The string joins the Swift names, so a property ObjC declares with
  `getter=` gives its Swift name: `#KeyPath(\CALayer.isHidden)` is `"isHidden"`, where `#keyPath(CALayer.isHidden)`
  is `"hidden"` on iOS. QuartzCore's animation keys take both, but code comparing the string with an observed key
  path or passing it to `value(forKey:)` on its own objects should use the ObjC name.
- **Not provided:** method swizzling (`method_exchangeImplementations`, `class_addMethod`), and the runtime's
  introspection (`class_copyPropertyList`, `class_copyMethodList`). Key-value coding and observing are in
  [Key-value coding and observing](#key-value-coding-and-observing).

</details>

## Migrating Objective-C code

[ObjCMigrate](../../Tools/ObjCMigrate) rewrites an app's Swift so that it compiles without Objective-C interop, against
[ObjectiveC](#objectivec). It's a separate package built on swift-syntax, like the stub generator, and runs
on the Mac or in the container. It reads every file it's given before changing any, since a `#selector` in one file
can make a class in another a selector target. To port a whole app with a coding agent, see
[Porting an app with an agent](../porting-an-app.md), whose skill runs it at build time:

<details>
<summary>More about Migrating Objective-C code</summary>

```sh
make objc-migrate SOURCES=Sources/MyApp ARGS=--dry-run       # print the change as a diff
swift run -c release --package-path Tools/ObjCMigrate objc-migrate Sources/MyApp   # rewrite in place
```

`--output <dir>` keeps a migrated copy of the files there instead (see
[Migrating at build time](#migrating-at-build-time)), `--check` exits with 1 if anything would change, and
`--report <file>` writes the counts and findings as JSON. `--no-imports` adds no `import ObjectiveC` to the
files, for a target that imports it with `-import-module` (see
[Importing a module into a whole target](README.md#importing-a-module-into-a-whole-target)); by default each file that needs
the module gets the import. It prints what it couldn't migrate, by file and line,
then a summary, on standard error, so the `--dry-run` diff on standard output applies with `git apply` or `patch`.
Running it again changes nothing, and reports the same findings.

By default (`--mode shared`) the files keep building for iOS: what only iOS needs stays inside
`#if _runtime(_ObjC)`, and what only Android needs goes inside `#if !_runtime(_ObjC)` (`import ObjectiveC`
needs no `#if`, as iOS has a module of that name too). First, each `canImport(ObjectiveC)` in an `#if` condition
becomes `_runtime(_ObjC)`, except in an `#if` that only imports `ObjectiveC`, since `canImport(ObjectiveC)` is true
on Android here (see [ObjectiveC](#objectivec)). `--mode android` writes a
copy that only the Android build uses, without either. Each `#if` clause is weighed for Android (where
`os(Android)` is true and `os(Linux)`, `_runtime(_ObjC)`, `targetEnvironment(simulator)` and the Apple
platforms are false) and for the Apple platforms (where `_runtime(_ObjC)` is true, and which of them it is
isn't known). Code that only the Apple platforms compile (`#if os(iOS)`, `#if _runtime(_ObjC)`), or none
(`#if os(Linux)`), is left as it is; code that only Android compiles (`#if os(Android)`,
`#if !_runtime(_ObjC)`) gets the Android forms; and code both may compile (`#if !os(macOS)`,
`#if !targetEnvironment(macCatalyst)`, `#if !os(Linux)`, the `#else` of `#if os(iOS)`, `#if DEBUG`) is treated as
shared.

| iOS | Shared (the default) | `--mode android` |
| --- | --- | --- |
| `@objc`, `@objc(name:)`, `@objcMembers`, `@nonobjc` | Kept inside `#if _runtime(_ObjC)` (nested in an `#if` among the attributes, as in `#if DEBUG @objc #endif`). | Removed. `@objc(name:)` on a selector target's method becomes `@SelectorName("name:")`. |
| `#selector(...)`, `#keyPath(Type.path)` | The statement or member that holds it is written twice: with `#selector` under `#if _runtime(_ObjC)`, with `#Selector` (or `#KeyPath(\Type.path)`) under `#else`. A method with a name of its own (`@objc(refreshNow:)`) is named by it, `Selector("refreshNow:")`, as `#selector` names it on iOS. | `#Selector`, `#KeyPath`, `Selector("refreshNow:")`. |
| A class whose method a `#selector` names, `@objc` or made so by satisfying an `@objc` protocol's requirement | `@SelectorTarget` inside `#if !_runtime(_ObjC)`, with `preconcurrency: true` on main-actor classes. A `private` class nested in another type becomes `fileprivate` (directly in a `private` or `fileprivate` extension, it loses its `private`, as `fileprivate` there would be redundant), in one form for both platforms: the macro's extension is at file scope, where a `private` nested type can't be named. | `@SelectorTarget`; a nested `private` class becomes `fileprivate` the same way. |
| That method declared in an extension | A private forwarder in the class body, with `@SelectorName(sameAs:)` (or the method's own `@SelectorName("name:")`), inside `#if !_runtime(_ObjC)`. | The forwarder. |
| `@objc protocol` | `@objc` kept inside `#if _runtime(_ObjC)`, with `AnyObject` added when nothing else makes it class-bound. | A plain protocol, made `AnyObject` the same way. |
| An `@objc protocol` with `optional` requirements | Written twice: as it was under `#if _runtime(_ObjC)`, and under `#else` as a plain protocol whose optional requirements get defaults in an extension. | The plain protocol and its defaults. |
| `delegate?.method?(x)`, `delegate!.method!(x)` | The statement is written twice: as it was for iOS, and `delegate?.method(x)` (for a requirement that returns a value, `(try? delegate?.method(x))`) for Android. | `delegate?.method(x)`, `(try? delegate?.method(x))`. |
| `@IBOutlet`, and `@IBAction` on methods without exactly one argument | Kept inside `#if _runtime(_ObjC)`; private outlets, `@IBInspectable` properties and actions become internal, as `ibcodegen strip-outlets` makes them (those in a private extension move to one without the modifier). | Removed, as `ibcodegen strip-outlets` does. |
| `@IBAction` on a method with one argument, `@IBInspectable`, `@IBDesignable`, `@IBSegueAction` | Left as they are, as Android compiles them; a `private` method or property among them becomes internal, for the code IBCodegen generates. Such a method stays one that `#selector` names, so its class still becomes a selector target. | The same. |
| An app or scene delegate's `required init?(coder:)`, when the delegate declares its own `init()` | Kept inside `#if _runtime(_ObjC)`; under `#else`, `required convenience init?(coder:) { self.init() }`, as Android's UIKit makes delegates with `init(coder:)` where iOS uses `init()`. | The convenience initializer. |
| `@objc dynamic var` | A `didSet` that announces the change with `KeyValueObservers.didChange`, on Android only. | The same, without `#if`. |
| `Timer`, `NotificationCenter` and `Thread` with selectors, `perform(_:with:afterDelay:)`, `cancelPreviousPerformRequests`, associated objects | `import ObjectiveC`, which has them (none with `--no-imports`). | The same. |

Swift has no `#if` inside an expression, so a statement with a `#selector`, or with a call of an optional
requirement, is written twice; attributes and members can be wrapped by themselves. On iOS the protocols stay
`@objc`, so outlets typed by them, `NSHashTable`, `#selector(Protocol.method)` and Objective-C callers keep working.

An optional requirement that returns nothing gets an empty default. One that returns a value is declared `throws`,
which an implementation that doesn't throw still satisfies; its default throws `CocoaError(.featureUnsupported)`,
and calls through the protocol become `try?`, nil when the conformer lacks it, as the optional call was. An optional
property of an optional type defaults to nil; one of another type becomes `{ get throws }`.

</details>

<details>
<summary>Limits (8 items)</summary>

- **Targets are found by name.** A `#selector(name)` written in a class is looked for in that class and its
  superclasses among the files given, and one written outside a class in every class with an `@objc` method of that
  name (or one that satisfies a requirement of an `@objc` protocol the class adopts). One that names no method of
  the app's is reported, unless the app has a method of that name without `@objc` (an override of a framework
  method, which AndroidKit's class answers to). Selectors made from strings (`Selector("name:")`) don't make a class
  a target: add `@SelectorTarget` by hand.
- **Optional calls are told from closure properties by the receiver's declared type.** When a closure property
  of the app's has the name of an optional requirement, `x?.name?(a)` is only rewritten when `x` is a property of
  the enclosing class (or a superclass) typed by the protocol; with another receiver it's reported.
  Methods of a framework class's extension (`extension UIViewController`) are forwarded from the class that uses the
  selector on `self`; with another target they're reported.
- **Forwarders** are reported instead of written for `private` methods declared in another file, and for `async`,
  throwing, generic and variadic ones, which `@SelectorTarget` can't call.
- **Overriding extension methods.** Without Objective-C, a method declared in an extension can't be overridden. Such
  overrides are reported, not moved: move the method into the class body.
- **Optional requirements behave differently** in three cases, each reported: a superclass that adopts the protocol
  without a requirement makes calls through the protocol reach the default, not a subclass's implementation; a check
  with `responds(to:)` or `!= nil` no longer tells whether the conformer implements it; and an optional settable property of a type that isn't
  optional becomes required. Reading a `{ get throws }` property through the protocol needs `try?` by hand.
- **Edits to shared code** that holds a selector have to be made in both copies. The closure APIs (`UIAction`,
  `addAction(_:for:)`) avoid the copies.
- **Reported, not migrated:** method swizzling (`method_exchangeImplementations` and the rest), the runtime's
  introspection (`class_copyPropertyList`, `NSClassFromString`, `object_getClass`), `@convention(block)`,
  `@NSManaged`, uses of `perform(_:)`'s result, `#keyPath` without a type, and computed or `lazy` `dynamic`
  properties, whose changes key-value observing on Android only hears of when announced (see
  [Key-value coding and observing](#key-value-coding-and-observing)).
- **Main-actor classes** are recognized by their superclass (UIKit's views, controllers, bar items, gesture
  recognizers) or `@MainActor`. `--no-preconcurrency` writes plain `@SelectorTarget`, which is enough in the Swift 5
  language mode.

</details>

### Migrating at build time

An app that keeps building for iOS from the same sources has two ways to use the tool. Shared mode, in place,
changes the iOS sources themselves: every outlet, `@objc` and `#selector` gets an `#if`, which is most of the change
an app's history then shows. The other way, recommended when the iOS sources should stay as they are, leaves them
alone and migrates a copy for the Android build only, each time it builds:

<details>
<summary>More about Migrating at build time</summary>

```sh
objc-migrate --mode android --no-imports --output .build/objc --base . Sources/App Sources/AppKit
make objc-migrate MODE=android OUTPUT=.build/objc BASE=. SOURCES="Sources/App Sources/AppKit" ARGS=--no-imports
```

The Android targets then compile the copy (`.build/objc/Sources/App`, …), and the iOS project the sources, which
keep only the changes a person made for Android: code iOS doesn't compile goes in `#if os(Android)`, and iOS-only
code in `#if !os(Android)` (the tool leaves code that only one platform compiles as that platform needs it).

- **The copy** holds every Swift file under `--output`, at its path relative to the folder it was found in, or to
  `--base` when there are several (two files that would land on one path are refused). Each is what an in-place
  `--mode android` run leaves, migrated or not. Nothing else is copied: point the target's resources and other
  files at the sources.
- **Runs are incremental.** `<dir>/.objc-migrate.json` records each source's and copy's hash, the options and the
  tool. When none of them changed, a run does nothing but print the last run's findings and summary, in about a
  second for a few thousand files. Otherwise every file is migrated again (a change in one file can change
  another's migration), but only the copies whose text changed are written, so the build's own checks see the
  others as unchanged. Copies the last run wrote whose sources have gone are removed, with the folders they leave
  empty; files the manifest doesn't list are left alone. A copy edited by hand is written again.
- **Keep the copy out of the sources** (`--output` inside a folder given, or one where the copies would overwrite
  the sources, is refused) and out of version control. A
  build step before the Swift build runs it: in a Makefile, a rule the build target depends on; with SwiftPM, a
  symbolic link from the target's folder to the copy, or `path:` set to it.
- **Give [IBCodegen](../uikit/interface-builder.md) the copy** (`--swift-sources <Module>=<copy>`), not the sources: it generates
  the same code from it as from sources migrated in place, as the copy's outlets and actions are internal. From the
  sources, a private outlet that another module's document connects is left out, with a warning.

</details>

## Key-value coding and observing

On iOS every `NSObject` has these through the ObjC runtime. Here [KeyValueCoding.swift](../../Sources/UIKitFoundationShims/KeyValueCoding.swift)
and [KeyValueObserving.swift](../../Sources/UIKitFoundationShims/KeyValueObserving.swift) provide them from what Swift can
see. They're in UIKitFoundationShims, which `UIKit` and `ObjectiveC` both re-export, so either import brings
them, with iOS's names and signatures:

<details>
<summary>More about Key-value coding and observing</summary>

- `responds(to:)` on any `NSObject` (and `NSObjectProtocol` value). Selector targets answer from their table; other
  `SelectorPerforming` objects answer true; UIKit's views know a few getters (cells' `contentView`); and every object
  answers to `NSObject`'s own selectors and to `encode(with:)`, `copy(with:)` and `mutableCopy(with:)` when it adopts
  `NSCoding`, `NSCopying` or `NSMutableCopying`. The `responds(to:)` `@SelectorTarget` writes falls back to the same
  checks, so the answer doesn't depend on the receiver's static type.
- `value(forKey:)`, `value(forKeyPath:)`, `setValue(_:forKey:)` and `setValue(_:forKeyPath:)`. Reading finds stored
  properties by reflection, in the class and its superclasses, private ones too (and `_name` for `name`), and goes
  through structures in a key path. Setting goes through a selector target's setter (`@SelectorTarget` writes
  `setTitle:` for each `var` with a type annotation). `KeyValueCodingUndefinedKeys` stands in for overriding
  `value(forUndefinedKey:)` and `setValue(_:forUndefinedKey:)`. Foundation's containers use their own key-value
  coding, as on iOS: `UserDefaults` reads and sets (or, for nil, removes) the default, `NSDictionary` reads and
  `NSMutableDictionary` sets the entry, and `NSArray` reads each element's value into an array and sets the key on
  every element.
- `observe(\.keyPath, options:changeHandler:)`, returning an `NSKeyValueObservation` that ends the observation when
  it's invalidated or released, and `addObserver(_:forKeyPath:options:context:)` with
  `observeValue(forKeyPath:of:change:context:)`, which `UIResponder` declares so view and view controller subclasses
  override it as on iOS. `NSKeyValueObservingOptions`, `NSKeyValueChangeKey` and `NSKeyValueObservedChange` are iOS's.
- An object announces a change with `KeyValueObservers.didChange(_:key:from:to:)`, or `didChangeValue(forKey:)`, which
  reads the new value with `value(forKey:)`. UIKit announces `UIScrollView`'s `contentOffset` and `contentSize`.

</details>

<details>
<summary>Limits (6 items)</summary>

- **Only announced changes are observed.** iOS observes any `@objc dynamic` property by changing the object's class
  at run time; here an object has to announce its changes, and UIKit announces only the scroll view's offset and
  content size. Observing anything else compiles but never hears of a change. Other frameworks' objects (players,
  operation queues) announce nothing.
- **Key paths are re-read.** `observe(\.x)` can't tell which key a Swift key path names, so on every announcement for
  the object it reads its key path again, and calls the handler when the value differs from the last one it saw
  (any announcement, for values that aren't `Equatable`). `addObserver(_:forKeyPath:...)` matches the announced key
  exactly: a dotted key path isn't followed.
- **Notifications** come on the thread that announced, after the change. `willChangeValue(forKey:)` sends the
  `.prior` notifications of `addObserver(_:forKeyPath:...)` observers and reads the old value
  `didChangeValue(forKey:)` then sends; `observe(\.x)` handlers get no prior notification, as their key isn't known.
  In an
  `Operation` subclass the pair is Foundation's own (Android's Foundation declares it on `Operation`), which tells
  these observers nothing. Collection
  mutations (`indexes`, `mutableArrayValue(forKey:)`) aren't observed. The change dictionary holds values as their own
  type (`CGSize`), where iOS boxes them in `NSValue`; `as? CGSize` works on both.
- **Observers** of `addObserver(_:forKeyPath:...)` need `observeValue(forKeyPath:of:change:context:)` to be reachable:
  responders override it; any other class adopts `KeyValueObserving` (an `NSObject` subclass can't `override` it, as
  `NSObject` here has no such method). Observers aren't retained, and removing one that isn't registered does nothing
  (iOS raises an exception).
- **Key-value coding** reads stored properties only: computed ones, and setting anything on an object that isn't a
  selector target, go to `KeyValueCodingUndefinedKeys` or `KeyValueCoding.undefinedKeyHandler` (where iOS raises
  `NSUnknownKeyException`), and read as nil. Private keys of UIKit's classes that iOS code sometimes sets aren't
  known. A lazy property reads as nil until it's first used, and a property-wrapper property (`@Published var
  name`) reads as its wrapper (`Published<String>`), not its value. Foundation classes other than `UserDefaults`,
  `NSDictionary` and `NSArray` are read by reflection like any other object, which rarely finds what iOS would.
  There are no collection operators (`@count`, `@sum`), no `@`-prefixed dictionary keys, and no class-object KVC
  (`SomeClass.value(forKey:)`).
- **Declared on `NSObjectProtocol`**, not as overridable `NSObject` methods, so a class can declare its own
  `responds(to:)` or `value(forKey:)` (as `@SelectorTarget` does) without `override`; code that writes `override`
  for them doesn't compile. A class that adopts `SelectorResponding` must write `responds(to:)` itself.

</details>
