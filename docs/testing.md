[AndroidKit](../README.md) / [Contributing](../CONTRIBUTING.md)

# Testing

Besides the unit tests (`make test`), the device tests (`make api-tests`) and the emulator journeys (`make e2e`,
see [Emulator tests](examples.md#emulator-tests)), these checks look for what those don't: values that differ
from iOS, mistakes an app makes, leaks, races, slow paths, parsers that crash on odd input, and API changes that
break apps. [Writing tests](../AGENTS.md#writing-tests) has the rules every test follows.

## Comparing with iOS

[Tests/UIKitTests/Parity](../Tests/UIKitTests/Parity) holds scenarios in plain UIKit: compositional and flow
layouts, stack views, Auto Layout, scroll view insets, geometry, timing curves, diffable snapshots, table geometry,
right-to-left layout and the order of appearance callbacks. Each records what UIKit gives back as `key value` lines.
[Scripts/record-ios-parity.sh](../Scripts/record-ios-parity.sh) compiles the same file for the iOS simulator,
runs it, and writes the lines iOS gives to `IOSParityValues.swift`; `IOSParityTests` runs the scenarios here and
compares, numbers within 0.4 points.

- `make ios-parity` (macOS with Xcode and a booted simulator) checks that the recorded values are still what iOS
  gives. `make ios-parity RECORD=1` records them again, after adding a scenario or for a new iOS.
- A difference that can't be fixed goes in `IOSParityTests.knownDifferences`, with the limit that documents it
  (see [Limits](uikit/limits.md)). The test then expects that line to still differ, so a fix shows up as a failure
  that says to remove the entry.
- Keep the scenarios to what an app can observe through public API, in whole points, with no text or fonts.

## Mistakes an app makes

[MisuseMatchesIOSTests](../Tests/UIKitTests/MisuseMatchesIOSTests.swift) has the mistakes measured on iOS: a
duplicate snapshot identifier, an unregistered cell, an update that doesn't match the data source, pushing a
controller twice, a constraint without a common ancestor, an index out of range. Those iOS ends the app for end it
here (exit tests, `FatalMisuseTests`, not run on Android, where Swift Testing has no exit tests); those it
tolerates return or ignore what iOS does (`ToleratedMisuseTests`).

## Leaks

[ReleasedAfterUseTests](../Tests/UIKitTests/ReleasedAfterUseTests.swift) keeps weak references to what an app lets
go of (dismissed, popped and removed controllers, a navigation stack with its window, tables, collection views
and their cells, recognizers, animators) and waits for them to clear. Controls and gesture recognizers don't keep
their targets, and a display link keeps its own until it's invalidated, as on iOS.

## Seeded random input

- [DiffableSnapshotModelTests](../Tests/UIKitTests/DiffableSnapshotModelTests.swift) makes hundreds of random
  edits to a snapshot and checks each against a plain model, then applies random snapshots to a table and a
  collection view, which must show exactly their items.
- [SeededNetworkInputTests](../Tests/SystemFrameworksTests/SeededNetworkInputTests.swift) splits a framed stream at
  random (a framer must deliver the same messages), and feeds random text and bytes to the address and TXT record
  parsers.

Each names the seed that fails, so the failure reproduces.

## Fuzzing

[Fuzz](../Fuzz) has libFuzzer targets for Interface Builder documents (IBCodegen's reader and generator), string
tables (BundlePacker's `.strings` and `.stringsdict` readers) and Network's address and TXT record parsers, with
starting inputs in `Fuzz/Corpus`. `make fuzz` builds them with the fuzzer and address sanitizers in the build
container and runs each for `FUZZ_SECONDS` (60 by default); crashes go to `build/fuzz/crashes`. TLS isn't fuzzed
here: it's Android's, reached through Java.

When a fuzzer finds a crash, fix it with a test in the owning package, and copy the input into `Fuzz/Corpus` so every
later run tries it first. Leaks aren't reported, as Foundation on Linux leaks the errors it makes for XML and
property lists that don't parse. If the fuzzers find nothing new for a long while, check that each prints
`Loaded 1 modules (… inline 8-bit counters)` when it starts: without that line the Swift code isn't
instrumented, and the fuzzer can't tell one input from another (see the comment in
[run-fuzzers.sh](../Scripts/run-fuzzers.sh)).

## Sanitizers

`make test SANITIZE=thread` runs the Linux tests under the thread sanitizer, and `SANITIZE=address` under the
address sanitizer, each in a scratch folder of its own (a full build). The nightly workflow runs both.

## Benchmarks

[ListAndLayoutBenchmarks](../Tests/UIKitTests/ListAndLayoutBenchmarks.swift) times diffable updates of 10,000
items, snapshot edits, scrolling a long table, wrapping text and a tall stack view, in a release build. `make bench`
compares each median with [Tests/Benchmarks/baselines.json](../Tests/Benchmarks/baselines.json) and reports any
more than 20% over; with `ANDROIDKIT_BENCHMARKS_STRICT=1` that fails the run. `make bench RECORD=1` writes the
baselines: record them on the machine that compares them. They don't run in `make test`. The nightly workflow
keeps each run's `build/benchmarks.json`.

## API breaking changes

`make api-breakage` lists public API that changed since `API_BASE` (`origin/main` by default) in a way that breaks
an app: a removed or renamed declaration, a changed signature. CI reports it for each pull request.

## Emulator environments

`make e2e-environments` runs the test app on an API 36 emulator three more times: in Arabic (right to left), in dark
mode and at the largest font scale, switched through adb. The app checks layout direction, leading constraints,
stack order, interface style, resolved colors and Dynamic Type, and the runner keeps a screenshot of each in
`build/emulator-tests`. `make e2e-run NO_SNAPSHOTS=1` runs the whole journey without comparing screens, for an
emulator that renders differently from the baselines' API 36 (the nightly workflow runs it at API 30, the oldest
the APKs support). Every `make e2e` run also ends the app's process while it's in the background and checks that
state restoration brings back what was chosen.

## The all-frameworks release build

FrameworksDemo links every framework. `make apk EXAMPLE=FrameworksDemo CONFIG=release` then `make smoke-run`
installs the release APK, launches it, and checks that it reports every framework linked and keeps running. CI runs
it for each change.
