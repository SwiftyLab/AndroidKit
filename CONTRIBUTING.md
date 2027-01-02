# Contributing Guidelines

This document contains information and guidelines about contributing to this project.
Please read it before you start participating.

_See also: [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md)_

## Submitting Pull Requests

You can contribute by fixing bugs, filling in missing behavior or porting more iOS APIs. For larger changes:

1. Discuss the change in our [GitHub issues](https://github.com/SwiftyLab/AndroidKit/issues) first.
2. Read [How it works](docs/how-it-works.md) in the docs.
3. Submit your pull request with tests.

Write commit messages as [Conventional Commits](https://www.conventionalcommits.org), e.g. `feat: ...` or `fix: ...`.

### Setting up

The package builds for Linux and Android only, in a Docker container. Follow
[Toolchain setup](docs/getting-started.md#toolchain-setup-macos) once, then use the Makefile; `make` lists every task.

| Check | Command |
| --- | --- |
| Linux tests | `make test` (`FILTER=<suite or test>` picks some) |
| Android build | `make build-android` |
| Example app on an emulator or device | `make run` |
| [Package API tests and coverage on Android](docs/examples.md#emulator-tests) | `make api-tests` on an API 36 emulator |
| [Emulator checks and UI snapshots](docs/examples.md#emulator-tests) | `make e2e` on an API 36 emulator |
| [Combined device coverage](docs/examples.md#emulator-tests) | `make e2e-coverage` after both emulator runs |
| [The emulator checks under a right-to-left language, dark mode and the largest text, and at API 30](docs/examples.md#emulator-tests), if you change traits, layout direction or Dynamic Type (the nightly workflow runs them) | `make e2e-environments` on an API 36 emulator; `make e2e-run NO_SNAPSHOTS=1` on an API 30 one |
| [The all-frameworks release APK launches](docs/examples.md#whats-here), if you add a framework or change packaging | `make apk CONFIG=release`, then `make smoke-run` |
| [UIKit's values against the iOS simulator](docs/testing.md#comparing-with-ios), if you change layout, scrolling or view controller containment (macOS with Xcode) | `make ios-parity` (`RECORD=1` after adding a scenario) |
| [Public API breaking changes](docs/testing.md#api-breaking-changes) against the base branch | `make api-breakage` |
| [Sanitizers, benchmarks and fuzzers](docs/testing.md), if you change threading, a hot path or a parser (the nightly workflow runs them) | `make test SANITIZE=thread` (or `address`), `make bench`, `make fuzz` |
| Test changes that weaken tests or chase coverage, if you change tests (see [Writing tests](AGENTS.md#writing-tests)) | `make lint-tests` |
| Bundle packer tests | `make test-tools` |
| JNI lookups match the Java, if you change `Android/java` or a JNI call (needs a JDK and the Android SDK) | `make check-jni` |
| The Play library bridges compile and the Swift calls to them match, if you change `Android/java-play`, `PlayLibraries` or a call to a bridge (needs a JDK, the Android SDK and network) | `make check-play-bridges` |
| The other frameworks on an emulator or device, if you change one that goes through Java | `make run`, open Checks (or `adb shell am start -d hellouikit://run/<check>`), then `adb logcat -s HelloUIKit` |
| Gradle packaging, if you change it, `Android/gradle` or `Bundle.main` | `make apk PACKAGING=gradle` (after `make gradle-builder`), then `make run PACKAGING=gradle` |
| Stub generator tests (macOS) | `swift test --package-path Tools/UIKitStubGen` |
| Interface Builder codegen tests (macOS or Linux; they also check that `make ib-fixtures` is up to date) | `swift test --package-path Tools/IBCodegen` |
| Links, paths, file names, `make` targets and products the README, this file and the docs mention, if you change any | `Scripts/check-docs.py` (on the Mac, with python3) |
| Objective-C migration tool tests (macOS or Linux), if you change it, `OutletStripper` or the ObjectiveC macros | `swift test --package-path Tools/ObjCMigrate` |
| App setup tests (macOS), if you change `Tools/AppSetup` or the build setup templates | `swift test --package-path Tools/AppSetup` |

For pull requests targeting `main`, GitHub Actions runs the Linux tests, the Android builds, emulator checks and
snapshots, and the stub generator and Interface Builder codegen tests. Run the others yourself when your change touches what they
cover. If a change affects what's drawn, input or anything that goes through Java, try it in HelloUIKit too.

### Conventions

- Hand-written types live in `Sources/UIKit/Implemented`. Never edit a `Generated` folder (`Sources/UIKit/Generated`,
  or `Sources/<Module>/Generated` of any other framework): implement the member and run `make stubs` (macOS with
  Xcode; `make stubs MODULES=<Module>` for one framework), which leaves it out of the generated code. To mark API
  Android can't support at all, list it in `Tools/UIKitStubGen/Unavailable/<Module>.tsv` (see its
  [README](Tools/UIKitStubGen/Unavailable/README.md)) instead of editing the stub. When you write a placeholder module's type by hand, mark it `handWritten` in the stub generator's
  [Config.swift](Tools/UIKitStubGen/Sources/UIKitStubGen/Config.swift), so that `make stubs` stops writing it.
- Put new UIKit test suites inside `extension SharedStateTests`, as UIKit has one app, window and keyboard per
  process (see [SharedStateTests.swift](Tests/UIKitTests/SharedStateTests.swift)). SwiftUI suites go inside
  `extension SwiftUISharedStateTests`. All test targets run in one process: a suite in another target that drives
  UIKit (makes windows, views or view controllers, or changes the platform) takes `_SharedStateLock` around each
  test with a `.sharedState` trait, as those two parents and MapKitTests do.
- Tests check what an iOS app can observe, through public API, with the values iOS gives. Don't loosen,
  remove or platform-gate an existing expectation to make a change pass, don't assert on `description` strings,
  and don't interpose symbols with linker `--wrap`. `make lint-tests` flags these; see
  [Writing tests](AGENTS.md#writing-tests).
- Don't copy Apple's code, documentation or artwork, including SF Symbols.
- When behavior differs from iOS, say so in the docs: for UIKit in [Limits](docs/uikit/limits.md), for the other
  frameworks in the limits on their module's page under [Other frameworks](docs/frameworks/README.md).
- Keep the README short: details go in `docs/`. Each doc keeps a short summary visible and puts long details, tables
  and lists in `<details>` blocks (a blank line after `<summary>` and before `</details>`, and no nesting); a
  module's limits go in a collapsed "Limits (N items)" block.
- Frameworks other than UIKit are modules of their own, each with its own product. Those that don't need UIKit
  (`OSLog`, `CryptoKit`, `Combine`, `ObjectiveC`, `CommonCrypto`, `zlib`, `Security`, `CoreLocation`,
  `UserNotifications`, `Contacts`, `EventKit`, `CoreImage`, `CoreMedia`, the system frameworks) don't depend on it;
  those whose types are views or view controllers (`SwiftUI`, `MapKit`, `WebKit`, `AVFoundation`, `Photos`, …) do.
  Their tests go in a test target of their own, or a shared one for small modules (`SystemAppsTests` for the values
  of the frameworks over Android's other apps, `SystemFrameworksTests` for the system frameworks), except where the
  suites need UIKit's one app per process: those go in `UIKitTests` (WebKit and SafariServices, AVFoundation, AVKit,
  Photos and PhotosUI, UserNotificationsUI, and the system apps' controllers).
- A framework module re-exports what its iOS counterpart does (Foundation, with FoundationNetworking and
  UIKitFoundationShims, and UIKit for the frameworks whose iOS module brings it; check the SDK's Swift interfaces and
  module maps), and gets a file in `Tests/ReexportTests` that imports only it (see
  [Imports and re-exports](docs/frameworks/README.md#imports-and-re-exports)).
- AndroidKit itself depends on no Android library from Maven: what it needs from Java goes in `Android/java` and
  is called through JNI. Apps add their own libraries with `DEPENDENCIES` (see
  [Packaging with Gradle](docs/uikit/packaging.md#packaging-with-gradle)). Don't put a library in an example app unless it shows
  something the packaging needs.
- A module named like one of Apple's (`os`, `CryptoKit`, …) is seen by every dependency's `#if canImport(...)`,
  since SwiftPM builds all modules into one folder. Before adding one, search the dependencies' checkouts
  (`.build/*/checkouts`) for `canImport(<Name>)` and see what they then use: `os` has `os_unfair_lock` because
  swift-java picks it that way.
- Anything BundlePacker lists in `AndroidKit/Bundle.index` must reach the APK: Gradle's default excludes and the
  Android Gradle plugin's asset filter are turned off for all but hidden files in `Android/gradle`, and
  `package-gradle.sh` fails if a listed file is missing. Keep BundlePacker's own filters in step with them.
- [ObjCMigrate](Tools/ObjCMigrate) writes what the ObjectiveC macros read (`@SelectorTarget(preconcurrency:)`,
  `@SelectorName(sameAs:)`, `@objc(name:)` kept inside `#if`) and the outlets as `OutletStripper` does, and widens a
  nested target's `private` to `fileprivate` because the macro's extension is at file scope. Change them together,
  and keep its tests' before-and-after snippets small and made up: never paste an app's code into them.

## License

By contributing you agree that your contribution is licensed under the [Mozilla Public License 2.0](LICENSE).

## Developer's Certificate of Origin 1.1

By making a contribution to this project, I certify that:

<ol type='a'>
  <li id='cert-a'>
  The contribution was created in whole or in part by me and I have the right to submit it under the open source license indicated in the file; or
  </li>
  <li id='cert-b'>
  The contribution is based upon previous work that, to the best of my knowledge, is covered under an appropriate open source license and I have the right under that license to submit that work with modifications, whether created in whole or in part by me, under the same open source license (unless I am permitted to submit under a different license), as indicated in the file; or
  </li>
  <li id='cert-c'>
  The contribution was provided directly to me by some other person who certified <a href="#cert-a">(a)</a>, <a href="#cert-b">(b)</a> or <a href="#cert-c">(c)</a> and I have not modified it.
  </li>
  <li id='cert-d'>
  I understand and agree that this project and the contribution are public and that a record of the contribution (including all personal information I submit with it, including my sign-off) is maintained indefinitely and may be redistributed consistent with this project or the open source license(s) involved.
  </li>
</ol>
