# API that can't work on Android

`<Module>.tsv` lists the iOS API of a module (`UIKit.tsv`, `GLKit.tsv`, `CoreLocation.tsv`, …) that has no Android
counterpart at all, so it could only ever trap: ModelIO meshes, reading the system-wide log store, hardware and
services only Apple's devices have. The stub generator (`make stubs`) writes the matching generated declarations
with

```swift
@available(Android, unavailable, message: "Not available on Android: <reason>")
```

so code that uses them stops compiling for Android, with the reason, rather than stopping at run time. Linux builds
ignore the attribute.

## Format

One entry per line, a tab between the path and the reason:

```
<iOS path>	<reason>
```

- The path is the symbol graph's path components joined with `/`, as `make coverage`'s missing lists spell it:
  `GLKMesh`, `CLLocationManager/startMonitoringVisits()`, `NWEndpoint/Host/name`. Members keep their argument
  labels.
- A type's path covers its members and nested types, so its members need no lines of their own (the report lists
  those that have one).
- A type of another framework that the module's API names, and Android doesn't have (Metal's `MTLTexture`, which
  Core Image's Metal API takes), can be listed too: the module declares it as an empty type with the attribute (a
  class, protocol or struct, as in the SDK, with the nested types the API names), unless a module it depends on
  declares it already, and the declarations that name it are generated unavailable instead of being skipped.
- The reason finishes the sentence "Not available on Android: …". Without one, it reads "no Android counterpart".
- Lines starting with `#` are comments; blank lines are ignored.

## What to list

Only API Android can't do at all. API that Android could support but nobody has written yet stays a trapping stub;
API that works in part is implemented, with its limits in the docs ([UIKit's](../../../docs/uikit/limits.md), and
the other frameworks' on [their pages](../../../docs/frameworks/README.md)).

The file only affects generated declarations. Hand-written API carries the attribute on its declaration instead.
Swift doesn't allow the attribute on a member that satisfies a protocol requirement, or on an override: those stay
trapping, and `build/stubgen-report.txt` lists them under the module's notes. A generated declaration that names an
unavailable type is marked unavailable too, with that type's reason, so AndroidKit itself never uses one; so is
an extension whose `where` clause names one.

Unavailable API never runs, so where a stub's `Never` can't stand in for an opaque result (`some VisualEffect`),
the generated body returns `self` or a parameter of the right type instead, and an unavailable overload is kept
beside a hand-written one it would otherwise make calls ambiguous with: Swift prefers the available one.

`build/stubgen-report.txt` lists, under each module, the entries that matched no declaration the generator wrote:
a misspelled path, API written by hand (which needs the attribute on its declaration), or API skipped because it
names a type Android doesn't have (list that type too, as above).
