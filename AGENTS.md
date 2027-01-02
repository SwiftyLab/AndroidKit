# Working on AndroidKit

Notes for coding agents (and people) picking up work in this repository. Read this first. Then read
[CONTRIBUTING.md](CONTRIBUTING.md), which is the source of truth for conventions, and the page in [docs/](docs) for
the area you're changing.

AndroidKit is iOS's frameworks for Swift on Android: UIKit (with the parts of Core Animation and Core Graphics it
needs, drawn with Vulkan), SwiftUI on top of it, and about forty other frameworks as products of their own. Ordinary
iOS code should compile unchanged and run as an Android app. API that exists on iOS should exist here with the same
names, signatures and constant values.

## Rules

- **This is a public, MPL-2.0 repository.** Never copy Apple's code, documentation, comments or artwork (SF Symbols
  included). Write implementations and doc comments from scratch. Never put code, names or details from a private
  app into the repo: tests, fixtures, examples, docs and commit messages use small, made-up snippets.
- **Never edit a `Generated` folder** (`Sources/UIKit/Generated`, `Sources/<Module>/Generated`). Implement the member
  in hand-written code, then regenerate with `make stubs` (`make stubs MODULES=<Module>` for one framework). This
  needs macOS with Xcode, and the symbol graphs from `make symbols`. If you can't regenerate, say so in your summary
  instead of editing the generated code.
- **API Android can't support** gets `@available(Android, unavailable, message: "Not available on Android: <reason>")`.
  Don't leave it as a stub that traps. For generated API, list it in `Tools/UIKitStubGen/Unavailable/<Module>.tsv`.
  The attribute isn't allowed on a member that satisfies a protocol requirement. Linux builds ignore it, so
  `make test` doesn't catch misuse: `make build-android` does.
- **Document every difference from iOS.** For UIKit, put it in [docs/uikit/limits.md](docs/uikit/limits.md). For the
  other frameworks, put it in the "Limits (N items)" block on the module's page in [docs/frameworks/](docs/frameworks).
  Update N when you add an item.
- **Keep the README short.** Details go in `docs/`, with long parts in `<details>` blocks: a blank line after
  `<summary>…</summary>` and before `</details>`, and no nesting. Run `python3 Scripts/check-docs.py` after any doc
  change.
- **Commits are [Conventional Commits](https://www.conventionalcommits.org):** `feat(uikit): …`, `fix(swiftui): …`,
  `docs: …`, `build: …`, `test: …`. Don't commit, push or open pull requests unless asked.
- **Don't commit the `Package.resolved` files** of the root package and the examples, which are untracked. Those of
  `Tools/UIKitStubGen` and `Tools/ObjCMigrate` are tracked.

## Where things are

| Path | What |
| --- | --- |
| `Sources/UIKit/Implemented` | Hand-written UIKit, by area (`Views`, `Lists`, `Text`, `ViewControllers`, …). |
| `Sources/UIKit/Generated`, `Sources/*/Generated` | API stubs written by `Tools/UIKitStubGen`. Don't edit. |
| `Sources/UIKitPlatform`, `Sources/NDKPlatform` | The app lifecycle, input, the main bundle, and the NDK glue (`ndk.c`). |
| `Sources/Rasterizer`, `Compositor`, `VulkanRenderer`, `TextEngine` | Drawing: CPU rasterizer, layer compositing, Vulkan, text shaping (HarfBuzz and FreeType). |
| `Sources/UIKitFoundationShims` | Foundation additions shared by every framework: `Selector`, key-value coding and observing, the `String` formatting overloads. |
| `Sources/AndroidJNIServices`, `Android/java` | Java services called through JNI, and the Java side (bridges, activity, providers). |
| `Sources/<Framework>` | One module per Apple framework (`MapKit`, `SwiftUI`, `ObjectiveC`, …). Macro targets end in `Macros` and `MacrosCore`. |
| `Sources/UIKitThemes` | Optional themes. Material is the default look. |
| `Tests/<Module>Tests` | Swift Testing suites. `Tests/ReexportTests` checks what each module re-exports. |
| `Tools/UIKitStubGen` | The stub generator: Config.swift, the `Unavailable/*.tsv` lists, and the iOS and Android symbol graphs. |
| `Tools/ObjCMigrate`, `Tools/IBCodegen`, `Tools/BundlePacker` | The app migration tools: Objective-C interop, storyboards and xibs to Swift, and iOS resources to `Bundle.main`. Each is a package of its own. |
| `Tools/AppSetup`, `Scripts/setup-app.sh` | The one-command setup: it writes an app's `Android/` folder from its Xcode project, and installs the porting skill. |
| `Tools/ObjCMigrate/skills/port-ios-app-to-android` | An agent skill for porting an app (see [docs/porting-an-app.md](docs/porting-an-app.md)). |
| `Examples/HelloUIKit`, `Examples/FrameworksDemo` | The demo app (one demo per area, and a Frameworks screen) and a smoke test of the other frameworks. |
| `Scripts/` | Packaging (`package-apk.sh`, `package-gradle.sh`, `collect-libs.sh`), `check-docs.py`, `check-jni.py`. |
| `Docker/` | The build images. `Docker/cache/` holds downloads and is git-ignored. |

[docs/project-layout.md](docs/project-layout.md) has the full map.

## Building and testing

Everything builds in Docker. The package builds only for Linux and Android, and doesn't build on macOS, because
its CoreGraphics and QuartzCore modules clash with Apple's. Set up once as
[Getting started](docs/getting-started.md#toolchain-setup-macos) says: colima, the Android SDK and NDK r30, then
`make builder` (and `make gradle-builder` for Gradle packaging). `make` lists every task.

Pick the checks for what you changed. Each row of the table in [CONTRIBUTING.md](CONTRIBUTING.md#setting-up) says
when to run it. The common ones:

| Changed | Run |
| --- | --- |
| Any Swift in `Sources/` | `make test FILTER=<Suite>` for the suites you touched, then `make build-android` |
| Anything public, or `@available(Android, …)` | `make build-android` (Linux ignores Android availability) |
| Drawing, input, layout or anything through Java | `make run` and look at HelloUIKit on the emulator (`make screenshot`, `make logs`) |
| `Android/java`, or a JNI lookup | `make check-jni` (needs a JDK and the Android SDK) |
| `Android/java-play`, or a call to a Play library bridge | `make check-play-bridges`, then `make apk PACKAGING=gradle DEPENDENCIES=Android/java-play/dependencies.txt` |
| A framework that goes through Java | `make run EXAMPLE=FrameworksDemo`, then `adb -s emulator-5554 logcat -s FrameworksDemo` |
| Gradle packaging, `Bundle.main`, BundlePacker | `make test-tools`, then `make apk PACKAGING=gradle` |
| `Tools/ObjCMigrate`, the ObjectiveC macros, `OutletStripper` | `swift test --package-path Tools/ObjCMigrate` |
| `Tools/IBCodegen` | `swift test --package-path Tools/IBCodegen` (also checks `make ib-fixtures` is up to date) |
| `Tools/AppSetup`, `Scripts/setup-app.sh` | `swift test --package-path Tools/AppSetup`, and ShellCheck |
| `Tools/UIKitStubGen` | `swift test --package-path Tools/UIKitStubGen` (macOS) |
| Docs, README, CONTRIBUTING | `python3 Scripts/check-docs.py` |
| Any test | `make lint-tests` |
| `.github/workflows`, `Scripts/*.sh` | actionlint and ShellCheck (CI's checks job runs both) |

The tool packages build and test on the Mac directly. Everything else goes through `make`, which runs the container.
`make dock CMD="…"` runs any command there.

## Things that will bite you

- **Builds are long and memory-hungry.** A clean `make test` or `make build-android` takes tens of minutes. Give
  colima 16 GB or more (`colima start --cpu 8 --memory 16`). An out-of-memory kill shows as `signal 9` or `Killed`.
  Run long builds in the background with a generous timeout, and avoid two builds sharing a scratch folder at once.
  Builds use `--build-system native`.
- **Tests that touch UIKit's global state** (the app, windows, the keyboard) go inside `extension SharedStateTests`
  (SwiftUI: `extension SwiftUISharedStateTests`). A suite in another target that drives UIKit takes
  `_SharedStateLock` with the `.sharedState` trait. Without that, tests fail at random when suites run in parallel.
- **Timing-dependent tests** (animations, UIKit Dynamics, timers) must step a fake clock or compare with a
  tolerance. Wall-clock assertions flake in CI.
- **Module names that match Apple's** (`os`, `CryptoKit`, `ObjectiveC`, …) are visible to every dependency's
  `#if canImport(…)`, because SwiftPM builds all modules into one folder. As a result:
  - `canImport(ObjectiveC)` is true on Android. Check `_runtime(_ObjC)` for the Objective-C runtime.
  - swift-syntax's SwiftSyntaxBuilder can pick up AndroidKit's `os`. That's why no test target depends directly on a
    `.macro` target: macros live in a `…MacrosCore` library that tests import.
  - swift-crypto is capped below 5.0, because 5.x re-exports any visible `CryptoKit` and creates a cycle.

  Before adding a module named like an Apple framework, search `.build/*/checkouts` for `canImport(<Name>)`.
- **Dependencies:** crypto comes from swift-crypto (`CryptoKit`, `Security`), and macros use swift-syntax. Combine and
  every other framework are implemented here. AndroidKit uses no Maven libraries itself: Java goes in `Android/java`,
  and bridges to Google's libraries, compiled only into apps that list them, in `Android/java-play`. Ask before adding
  a dependency.
- **Main-actor isolation:** UIKit types are `@MainActor`, as on iOS. Android's main thread runs Android's looper, not a
  `RunLoop`, so `DispatchQueue.main` and `@MainActor` work but spinning `RunLoop.main` doesn't.
- **Generated stubs trap** with "<Framework>: <symbol> is not implemented on Android". When a test or the app hits
  one, implement the member, or mark it unavailable, and regenerate.
- **More than one device:** if a physical device is attached as well as the emulator, pass `DEVICE=<serial>` to
  `make` and `-s <serial>` to `adb`.
- **Behind a TLS-inspecting proxy**, Docker can't fetch packages until it trusts the proxy's root certificates. See
  [Toolchain setup](docs/getting-started.md#toolchain-setup-macos). Never turn off TLS verification.

## Writing tests

Tests are how a change proves it matches iOS. A coverage number is a by-product, not the goal: a test that only
reaches a line proves nothing an app can see. `make lint-tests` (and CI's checks job) flags the mechanical
signs of the rules below in what a change adds or modifies.

- **Test behavior an iOS app can observe**, through public API, with the values iOS gives. Name the file and the
  test after that behavior (`TableReloadKeepsSelection`), never after coverage (no Coverage, LLVM, Residual,
  ServicePath, Reachability or SecondPass in names).
- **Don't weaken an existing expectation to get a change through.** Don't remove one, loosen it (`==` to `<=`,
  a wider tolerance or bound), or wrap it in `#if os(...)`. If the behavior really differs on a platform, fix the
  code or document the difference in the limits, and keep a check that still means something there. When a
  change like that is right, say why in the file: `// lint-allow: <rule>: <reason>`.
- **No assertions on `description` or `debugDescription` text** unless the format is iOS API. Check the
  properties.
- **Keep internals out of assertions.** A test whose expectations are mostly on `_`-prefixed members tests the
  implementation; `@testable` is for setup, not for what's asserted. Don't widen `private` to reach code from a
  test: add a seam (an injected clock, scheduler or parser) when one is needed.
- **No linker `--wrap` or symbol interposition** in any package: it breaks silently when a name changes. Fault
  injection goes through a seam or a fake service.
- **Don't test what iOS doesn't expose**: internal initializers, defaults no app can reach, strings the
  implementation made up. Don't enumerate every overload or default without a behavior to check.
- **No fixed sleeps.** Wait for a condition with a deadline, or step a fake clock. A test that passes alone and
  fails in the full run is a bug in the test.
- **Fixes and test infrastructure go in separate commits.** A source change made while adding tests is its own
  `fix(<scope>)` commit with a test that fails without it.
- **Screenshot baselines come from the architecture CI renders on** (x86_64): compare locally recorded ones with a
  CI run's captures before merging them.
- **New CI jobs run on a branch first**, including a pull request from a fork, before they're required.

## Common tasks

<details>
<summary>Implementing a missing iOS API</summary>

1. Find the member's stub in `Sources/<Module>/Generated` to see its exact iOS signature, availability and
   constant values.
2. Implement it in hand-written code: `Sources/UIKit/Implemented/<Area>/`, or the framework's own folder. Use the
   same signature.
3. Add tests in the module's test target, inside `SharedStateTests` if it touches UIKit's state.
4. Regenerate with `make stubs MODULES=<Module>` (or `make stubs` for UIKit) so the stub goes away. If you wrote a
   whole placeholder type by hand, mark it `handWritten` in `Tools/UIKitStubGen/Sources/UIKitStubGen/Config.swift`.
5. Document any behavior that differs from iOS in the module's limits.
6. Run `make test FILTER=…` and `make build-android`. If it's visible, add or extend a demo in HelloUIKit and check
   it on the emulator.

</details>

<details>
<summary>Fixing a rendering or behavior difference from iOS</summary>

1. Reproduce it in HelloUIKit (or a test) with plain UIKit or SwiftUI code, never with an app's code.
2. Find the hand-written type in `Sources/UIKit/Implemented` or `Sources/SwiftUI`. Themes' values and drawing are in
   `Sources/UIKit/Implemented/Theme`, and the optional presets in `UIKitThemes`. Material is the default, and the iOS look is `THEME=iOS`.
3. Add a test that pins the behavior (layout frames, colors, the order of calls). Use a tolerance or fake clock for
   timing.
4. Check on the emulator: `make run`, `make screenshot`.

</details>

<details>
<summary>Adding a framework module</summary>

1. Add the target and its product in `Package.swift`. Re-export what the iOS module re-exports, checked against the
   SDK's Swift interfaces.
2. Add a `Tests/ReexportTests` file that imports only the module, and a test target (or a suite in a shared one, as
   CONTRIBUTING says).
3. Add it to the stub generator's config, and generate its stubs.
4. Add a docs page in `docs/frameworks/`, a row in the README's modules table, its line in the products list of
   [docs/getting-started.md](docs/getting-started.md), and a demo on HelloUIKit's Frameworks screen.
5. Run the name-collision check above.

</details>

<details>
<summary>Changing the migration tools</summary>

ObjCMigrate writes what the ObjectiveC macros read (`@SelectorTarget(preconcurrency:)`, `@SelectorName(sameAs:)`,
`@objc(name:)` kept inside `#if`), and rewrites outlets as IBCodegen's `OutletStripper` does. Change them together,
and test with small made-up before-and-after snippets. When the tools' options or behavior change, update
[docs/frameworks/objectivec.md](docs/frameworks/objectivec.md), [docs/uikit/interface-builder.md](docs/uikit/interface-builder.md)
and the porting skill under `Tools/ObjCMigrate/skills/`.

</details>

## Before you finish

- The checks for what you changed pass, or you say which didn't run and why.
- Nothing under a `Generated` folder was edited by hand.
- New differences from iOS are in the limits, and `python3 Scripts/check-docs.py` passes.
- `git status` shows only the files you meant to change. No `Package.resolved`, build output, core dumps or APKs.
- Your summary says what changed, how you checked it, and what's left.
