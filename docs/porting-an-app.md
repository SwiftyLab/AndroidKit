[AndroidKit](../README.md)

# Porting an app with an agent

[Tools/ObjCMigrate/skills/port-ios-app-to-android](../Tools/ObjCMigrate/skills/port-ios-app-to-android) is an
[agent skill](https://agentskills.io): instructions a coding agent follows to port an iOS app to Android with
AndroidKit. The iOS sources keep building for iOS. The skill works in phases:

1. Survey the app.
2. Set up the toolchain.
3. Add an Android build beside the Xcode project.
4. Migrate Objective-C interop at build time with ObjCMigrate.
5. Compile storyboards and xibs with IBCodegen.
6. Fix build errors module by module.
7. Add stand-ins for third-party SDKs.
8. Package the resources into `Bundle.main`.
9. Compare the app on the emulator with iOS.

It ends with a report: what was changed, what does nothing on Android, and which AndroidKit gaps it found.

On this page:

- [Installing the skill](#installing-the-skill)
- [What's in it](#whats-in-it)

## Installing the skill

Copy the skill's folder to where your agent looks for skills. For Claude Code, that's the app repository's
`.claude/skills/` folder, for that project only, or `~/.claude/skills/` for every project:

```sh
cp -R Tools/ObjCMigrate/skills/port-ios-app-to-android <app repository>/.claude/skills/
```

Other agents that read the Agent Skills format take the same folder, in their own skills folder. Then ask the agent
to port the app, for example "port this app to Android with AndroidKit". It picks the skill up from its description.

<details>
<summary>Keeping it up to date, and using it without skill support</summary>

The skill links to AndroidKit's docs on `main`, so its links follow the docs as they change. Copy the folder again
after updating AndroidKit, so the steps match the tools you build. A symbolic link to the folder in your AndroidKit
clone keeps it current:

```sh
ln -s "$PWD/Tools/ObjCMigrate/skills/port-ios-app-to-android" ~/.claude/skills/port-ios-app-to-android
```

An agent without skill support can still use it: point the agent at `SKILL.md` and ask it to follow the file.

</details>

## What's in it

| File | What it holds |
| --- | --- |
| `SKILL.md` | The ground rules (the iOS build keeps working, migration happens at build time, nothing generated is committed) and the nine phases, each with a check to pass before the next. |
| `references/build-setup.md` | Templates for the app's `Android/` folder: `Package.swift`, the scripts that migrate the Swift and generate the Interface Builder code, `AndroidManifest.xml`, `Makefile` and `.gitignore`. |
| `references/fixing-build-errors.md` | Each kind of build error and its fix: build setup, unavailable API, missing API, the Objective-C runtime, Swift on Linux and Android. |
| `references/third-party-sdks.md` | How to replace a binary iOS SDK with a stand-in module of the same name: one that calls the vendor's Android SDK, does the work in Swift, or does nothing. |
| `references/verifying-on-device.md` | Running the app on the emulator, reading its log, driving it with `adb`, and sorting differences from iOS. |
| `scripts/survey.py` | Counts an app's framework imports, Objective-C interop, Interface Builder files, resources and third-party dependencies. It needs only Python 3 and changes nothing. |

<details>
<summary>Running the survey by hand</summary>

```sh
python3 Tools/ObjCMigrate/skills/port-ios-app-to-android/scripts/survey.py <app repository>
python3 Tools/ObjCMigrate/skills/port-ios-app-to-android/scripts/survey.py <app repository> --json
```

It lists:
- the AndroidKit products the app needs;
- the modules it imports that aren't AndroidKit's: its own, third-party ones, and Apple frameworks AndroidKit
  lacks;
- the counts of what [ObjCMigrate](frameworks/objectivec.md#migrating-objective-c-code) rewrites;
- each use of the Objective-C runtime it can't rewrite, by file and line;
- the resources, flagging string catalogs and vector image sets, which need converting first.

</details>
