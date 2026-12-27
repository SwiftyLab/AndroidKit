[AndroidKit](../../README.md) / [Other frameworks](README.md)

# OSLog and os

`Logger`, `OSLogMessage` with its privacy and formatting options, the `OSLog` handle, `os_log` with printf-style
formats, `os_log_type_enabled`, signposts (`OSSignposter`, `OSSignpostID`, `os_signpost`), `OSLogStore` for reading
back what the process logged, and `OSAllocatedUnfairLock`. The `os` module re-exports `OSLog`, so `import os` and
`import OSLog` both see all of it, as on iOS. Like Apple's, `os` also re-exports the C library and has
`os_unfair_lock` (`os_unfair_lock_lock`, `_trylock`, `_unlock`, `_assert_owner`, `_assert_not_owner`), which
packages that build for Apple's platforms and Linux pick with `#if canImport(os)`.

<details>
<summary>More about OSLog and os</summary>

Each message becomes a logcat entry, through `__android_log_write` (off Android, a `tag: message` line on standard
error). The tag is the logger's subsystem, or `OSLog` when it's empty (`OSLog.default` and `Logger()`), and each
entry reads `[category] message`, without the prefix when the category is empty. `make logs` doesn't show these
tags; run `adb logcat -s <subsystem>`. Levels map to logcat priorities:

| Level | Logcat priority |
| --- | --- |
| `debug`, `trace` | DEBUG (3) |
| `info`, `notice`, `log`, `default` | INFO (4) |
| `warning`, `error` | ERROR (6) |
| `critical`, `fault` | FATAL (7), which doesn't end the process |

`OSLogType.androidPriority` gives the priority of a level. Messages longer than logcat's entry limit (about
4000 bytes, tag included) are split into several entries, each with the category prefix. A split falls after the
last line break that fits, otherwise between characters (grapheme clusters), and only between Unicode scalars when
a single character is too long. A category longer than half the limit is cut to that.

Values that are hidden are written as `<private>`, or with `mask: .hash` as `<mask.hash: '...'>`, a base64
FNV-1a hash. With the default privacy (`.auto`), strings, descriptions, errors and type names are hidden and
integers, floating-point numbers and Booleans are shown, as on iOS; in `os_log` formats `%s`, `%S` and `%@` are
hidden and numbers shown, and `{public}`, `{private}`, `{sensitive}` and `{mask.hash}` override that.

</details>

<details>
<summary>Signposts</summary>

**Signposts** go to Android's system trace through the NDK's ATrace calls: an interval (`beginInterval`/`endInterval`,
`withIntervalSignpost`, `os_signpost(.begin/.end)`) is an async section named `category:name`, which may end on
another thread and pairs up by its signpost ID, and an event is an empty section. Perfetto and Android Studio's
profiler show them while a trace records (`ATrace_isEnabled`); otherwise ATrace drops them at almost no cost.
`makeSignpostID()` gives IDs unique in the process, `makeSignpostID(from:)` and `OSSignpostID(log:object:)` the
object's address, and `OSSignpostIntervalState` is `Codable`, so an interval can end where its state is decoded.
Ending an interval twice records nothing the second time. `signpostsEnabled` and `isEnabled` are false only for the
disabled log and signposter.

</details>

<details>
<summary>The log store</summary>

**The log store.** `OSLogStore(scope: .currentProcessIdentifier)` reads back what this module wrote in the process:
each message of `Logger` and `os_log` that was written (not those of a disabled log or below `minimumType`) and each
signpost is also kept in memory, the newest `OSLogSettings.storeCapacity` of them (5000 by default; 0 keeps none).
`getEntries(with:at:matching:)` returns them oldest first (newest first with `.reverse`), from a position
(`position(date:)`, `position(timeIntervalSinceEnd:)`, `position(timeIntervalSinceLatestBoot:)`), filtered by an
`NSPredicate`. Messages are `OSLogEntryLog` (level, subsystem, category, thread, process), signposts
`OSLogEntrySignpost` (type, name, ID), and both carry the message as written (`composedMessage`, hidden values as
written), a format string with placeholders (`"Synced %lld items for %{private}s"`, or `os_log`'s own) and its
`components`, one per placeholder with the literal text before it and the argument's value (`.undefined` for a hidden
one).

`OSLogSettings` is AndroidKit's own, since iOS leaves these to the logging system:

- `OSLogSettings.revealsPrivateValues` writes hidden values as they are. It's on by default in debug builds of the
  `OSLog` module and off in release builds.
- `OSLogSettings.minimumType` drops messages below a level (`.debug`, so nothing, by default).
- `OSLogSettings.storeCapacity` is how many entries `OSLogStore` keeps (5000 by default).

Both can be changed from any thread.

</details>

<details>
<summary>Limits (15 items)</summary>

- **`os.log` is the only submodule.** `import os.log` works: `Sources/OSSubmodules` holds a module map of a C module
  `os` whose submodule `log` is an empty header, and the Swift `os` module is its overlay, so the import brings
  everything `import os` does. Plain `import os` and `canImport(os)` still find the Swift module first. Apple's other
  submodules (`os.signpost`, `os.activity`, `os.lock`) don't exist; write `import os`.
- **`import os` brings Foundation**, through OSLog, which re-exports it as on iOS; Apple's `os` doesn't.
  `import OSLog` doesn't bring FoundationNetworking (see [Imports and re-exports](README.md#imports-and-re-exports)).
- **`os_unfair_lock` is a pthread mutex** (`pthread_mutex_t`). It doesn't record its owner, so
  `os_unfair_lock_assert_owner` checks only that some thread holds it, and `os_unfair_lock_assert_not_owner` checks
  nothing. A recursive lock deadlocks rather than crashing as on iOS.
- **Messages are built at run time.** iOS checks and packs them when compiling. Interpolated values are evaluated
  only when a message is written: not for `OSLog.disabled` or levels below `minimumType`. When it is written,
  hidden values are evaluated too.
- **Interpolation accepts more than on iOS:** any `Error` (iOS takes errors as `NSError`), and any other value,
  optionals included, written with `String(describing:)`. Code that compiles on iOS compiles here, but not always
  the other way round.
- **Hashes and privacy.** A `mask.hash` value is the same across runs and devices, unlike iOS's. `.sensitive` is
  treated like `.private`, and `revealsPrivateValues` reveals both.
- **Formatting.** The default float format is `%f`, six decimal places (`2.500000`). `os_log` formats take `%d`
  `%i` `%u` `%o` `%x` `%X` `%c` `%C`, `%f` `%F` `%e` `%E` `%g` `%G` `%a` `%A`, `%s` `%S` `%@`, `%p` `%P`, `%n`
  and `%%`, with flags, widths and precisions (including `*`). Of the length modifiers, `hh` and `h` truncate
  integers to 8 and 16 bits; the others, and none, leave the full 64-bit value (a 64-bit `Int` isn't cut to 32 bits
  for `%d`). `{bool}` writes `true`/`false` and `{BOOL}` `YES`/`NO`; other brace keywords are ignored. A conversion
  without an argument is written as `<missing>`. As in printf, `% o` is a conversion. `%@` and `%s` take a `String`,
  a C string pointer or any value's description; a `String` argument needs Foundation's `CVarArg` conformance, which
  `import OSLog` and `import os` bring. `dso` is ignored.
- **Extended formats are approximations** of what Apple's log viewers show. `darwinErrno` and `darwinSignal` use the
  running platform's numbers and descriptions, `machErrno` is written in hex, `timeval`, `timespec` and `sockaddr`
  pointer formats as hex bytes, and IPv6 addresses without `::` shortening.
- **Accepted but ignored:** the `attributes:` parameter of interpolations and `OSAllocatedUnfairLockFlags`
  (`.adaptiveSpin`). `OSLog.Category` (`.pointsOfInterest` and the others) is an ordinary category, so messages
  read `[PointsOfInterest] ...`. Animation intervals (`beginAnimationInterval`, `os_signpost(.animationBegin, ...)`)
  are ordinary intervals. The `os` constants (`OS_LOG_TARGET_HAS_10_1x_FEATURES`, `OS_TRACE_TYPE_*`,
  `maxOSLogArgumentCount`) have iOS's values and change nothing.
- **The store holds only this module's entries,** in memory: not the app's Java or NDK logcat lines, not earlier
  runs, and not other processes (iOS's store has the process's whole log). Entries are never `OSLogEntryActivity` or
  `OSLogEntryBoundary` (AndroidKit has no activities, and their identifiers are 0), and `storeCategory` is always
  `.shortTerm`. `NSPredicate(block:)` filters; a format predicate (`NSPredicate(format:)`) needs Android's
  Foundation to support it. The entries aren't `NSSecureCoding`.
- **Signposts need a trace to be seen.** ATrace's async-section cookie is 32 bits, so signpost IDs are folded to 32
  bits there (two IDs that fold alike could pair up wrongly in a trace, not in the store). Signpost metadata is in the
  store but not in the trace, which takes only names.
- **Formatting arguments are read when the message is written:** `minDigits:`, `precision:` and `columns:` are
  autoclosures, as on iOS, so `.right()` without `columns:` doesn't compile, as on iOS.
- **`OSAllocatedUnfairLock` is a pthread mutex**, not an unfair lock. It isn't recursive, as on iOS.
- **Unavailable on Android** (a compile error there): `OSLogStore(url:)` and `OSLogStore(URL:)`, as there are no
  `.logarchive` files; `WorkGroup` and `WorkGroupParallel` (os_workgroup, which joins threads through Mach ports);
  and `os_trace_payload_object_t` (XPC).
- **`NSObject` values** are written through their description (when they're `CustomStringConvertible`) or
  `String(describing:)`; there's no `NSObject` overload. `os_log` with `%@` and an `NSObject` argument works only if
  it's `CVarArg` in Android's Foundation.

</details>
