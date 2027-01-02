# Fixing build errors

Build one module at a time, lowest first, with `make build TARGET=<Module>`. When a module fails with hundreds of
errors, fix the first few kinds of error and build again: one missing import or product can cause most of them.

Every edit to a shared source keeps iOS as it was. Android-only code goes in `#if os(Android)`, and code that only
iOS compiles in `#if !os(Android)`. Make the edit in the iOS source, never in `.generated/`.

## Build setup

| Error | Cause | Fix |
| --- | --- | --- |
| `no such module 'X'` for an Apple framework | The target lacks AndroidKit's product | Add `.product(name: "X", package: "AndroidKit", condition: .when(platforms: [.android]))`. Some modules come with another product: `os` with `OSLog`, `CoreText`, `CoreData` and `LinkPresentation` with `UIKit`. |
| `no such module 'X'` for an app module | Missing target dependency, or the module isn't in `Package.swift` yet | Add it, in dependency order. |
| `cannot find 'URLSession'` (or `URLRequest`, `HTTPURLResponse`) | On Linux and Android these are in `FoundationNetworking` | Add `FoundationNetworking` to `importedModules` in `Package.swift`. |
| `cannot find '#Selector'` or `@SelectorTarget` | `ObjectiveC` isn't imported | Add the `ObjectiveC` product and its `-import-module`, or leave out `--no-imports`. |
| Errors in a file that shouldn't build on Android at all (a widget, an extension, a test helper) | The target's folder holds files of another Xcode target | Add the file to `exclude:`. Better, split the folders as the Xcode targets do. |
| Errors in `.generated/objc/...` that point at `#selector` or `@objc` | `migrate.sh` didn't run, or its folders list misses the module | Run `make migrate` and read `.generated/objc-migrate.log`. |
| `unsafe build flags` | AndroidKit or the app package is a versioned dependency | Use a path or branch dependency for AndroidKit, and keep the flags in the root package. |
| `signal 9` or `Killed` | Out of memory in the container | Lower `J`, or `colima stop && colima start --memory 24` or more. |

## API that Android can't support

`'x' is unavailable in Android: Not available on Android: <reason>`

The reason says what's missing: no such hardware, or no Android equivalent. Choose one:

- **Use the Android way**, in an `#if os(Android)` branch. For example, the share sheet instead of an iOS-only
  activity type, or an intent through `UIApplication.shared.open` instead of an App Store API.
- **Leave the feature out on Android.** Hide its entry point (a button or a row) in `#if os(Android)`, so users
  can't reach a dead end.

Never call the API through a cast or `perform` to get past the error. It would fail at run time.

## API AndroidKit lacks

`type 'X' has no member 'y'`, or `cannot find 'Z' in scope`, where `X` and `Z` are Apple's.

1. Search AndroidKit's sources for the name. Some API is spelled differently because Swift without the Objective-C
   runtime can't express iOS's form: key-value coding, `perform(_:)`'s result, `responds(to:)` on `AnyObject`. The
   framework's page in `docs/` says so under "Limits".
2. If it's there under another spelling, use that spelling, in `#if os(Android)` when iOS can't compile it.
3. If it's missing, put the use in `#if !os(Android)` with the closest fallback, and add it to the list of AndroidKit
   gaps for the user: the symbol, the file and line, and what the app uses it for.

Some members build but stop the app when called: generated stubs, which stop the app with "<Framework>: <symbol> is not implemented on Android". When a
crash log shows one, treat it as a missing API. Find the call, add an Android fallback, and note the gap.

## Objective-C runtime

objc-migrate migrates `@objc`, `#selector`, `#keyPath`, `@objc` protocols with optional requirements, outlets and
`@objc dynamic`. What it reports instead:

| Finding | Fix |
| --- | --- |
| A selector made from a string (`Selector("name:")`, `NSSelectorFromString`) | Use a closure API (`UIAction`, `addAction(_:for:)`, a block-based observer). Or put `@SelectorTarget` on the class by hand, in `#if os(Android)`. |
| A method declared in an extension that's overridden, or that `#selector` names from another file and is `private` | Move the method into the class body. |
| Method swizzling, `class_copyPropertyList`, `NSClassFromString`, `object_getClass` | Replace with explicit code in `#if os(Android)`: a subclass, a protocol, a registry of types by name. |
| KVO on a property AndroidKit doesn't announce | Observe through Combine (`@Published`), a delegate, a closure or a notification. Only announced changes reach observers on Android. |
| `@NSManaged` | Core Data entities need hand-written accessors on Android: see AndroidKit's CoreData page. |
| `perform(_:)`'s result used | Call the method directly. |
| `@convention(block)` | Use a Swift closure type. |

## Swift on Linux and Android

- **`NSString` bridging.** `as NSString` and bridging casts work, but `NSString` methods that take `Any` or
  `CVarArg` differ. Prefer `String`'s methods.
- **`String(format:)` with `%@`** takes the argument as `CVarArg`. Pass `String`s, or `NSString` values, not
  arbitrary objects.
- **`Thread.isMainThread` and `RunLoop.main`.** Android's main thread runs Android's looper, not a `RunLoop`.
  `DispatchQueue.main`, `@MainActor` and timers on the main thread work. Code that spins `RunLoop.main.run(until:)`
  waiting for something doesn't: use async/await or a completion handler.
- **`#if targetEnvironment(simulator)` and `#if os(iOS)`** are false on Android. Check what each such branch guards.
  A `#if os(iOS)` around UIKit code may need to become `#if os(iOS) || os(Android)`.
- **`ProcessInfo.processInfo.environment`, `Bundle.main.bundlePath`, the file system:** the app's files live in
  Android's app sandbox. `FileManager`'s `urls(for: .documentDirectory, ...)` and the caches folder work.
  Hard-coded paths don't.
