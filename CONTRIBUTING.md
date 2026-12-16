# Contributing Guidelines

This document contains information and guidelines about contributing to this project.
Please read it before you start participating.

_See also: [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md)_

## Submitting Pull Requests

You can contribute by fixing bugs, filling in missing behavior or porting more iOS APIs. For larger changes:

1. Discuss the change in our [GitHub issues](https://github.com/SwiftyLab/AndroidKit/issues) first.
2. Read [How it works](README.md#how-it-works) in the README.
3. Submit your pull request with tests.

Write commit messages as [Conventional Commits](https://www.conventionalcommits.org), e.g. `feat: ...` or `fix: ...`.

### Setting up

The package builds for Linux and Android only, in a Docker container. Follow
[Toolchain setup](README.md#toolchain-setup-macos) once, then use the Makefile; `make` lists every task.

| Check | Command |
| --- | --- |
| Linux tests | `make test` (`FILTER=<suite or test>` picks some) |
| Android build | `make build-android` |
| Example app on an emulator or device | `make run` |
| Stub generator tests (macOS) | `swift test --package-path Tools/UIKitStubGen` |

GitHub Actions runs all of these except the example app on a device for pull requests targeting `main`. If a
change affects what's drawn, input or anything that goes through Java, try it in HelloUIKit too.

### Conventions

- Hand-written types live in `Sources/UIKit/Implemented`. Never edit `Sources/UIKit/Generated`: implement the member
  and run `make stubs` (macOS with Xcode), which leaves it out of the generated code.
- Put new UIKit test suites inside `extension SharedStateTests`, as UIKit has one app, window and keyboard per
  process (see [SharedStateTests.swift](Tests/UIKitTests/SharedStateTests.swift)).
- Don't copy Apple's code, documentation or artwork, including SF Symbols.
- When behavior differs from iOS, say so in the README.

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
