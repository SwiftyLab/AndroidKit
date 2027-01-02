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

- [Setting up in one command](#setting-up-in-one-command)
- [Installing the skill](#installing-the-skill)
- [What's in it](#whats-in-it)

## Setting up in one command

In the app's repository, run:

```sh
bash <(curl -fsSL https://raw.githubusercontent.com/SwiftyLab/AndroidKit/main/Scripts/setup-app.sh)
```

or `<AndroidKit clone>/Scripts/setup-app.sh` from a clone. It does phases 1 to 3, and installs the skill:

1. **Checks the toolchain** and offers to install what's missing: colima and Docker, a JDK, the Android SDK's
   platform tools and NDK r30. It starts colima if Docker isn't running.
2. **Gets AndroidKit**: the clone the script is in, or a clone in `~/.androidkit` (`ANDROIDKIT_HOME`). It builds
   the build and Gradle containers if they're missing.
3. **Surveys the app** with the skill's `survey.py`, into `<app>/Android/.generated/survey.txt`.
4. **Writes `Android/`** with [Tools/AppSetup](../Tools/AppSetup), from the Xcode project. Then it reads the app target,
   the framework targets it depends on and their build settings, and the `Info.plist`. It writes each file of
   `references/build-setup.md`, filled in:
   - a target per module, with the AndroidKit products its imports need;
   - the manifest's ID, versions, URL schemes, queried schemes and permissions;
   - `dependencies.txt`, with Google's libraries for what the code uses (Play Billing for StoreKit purchases, say);
   - empty stand-ins for the third-party modules, in `<app>/Android/StandIns`.

   `<app>/Android/setup-report.md` lists what it found, what it left out and what's left to do.
5. **Installs the skill** for the agents you pick: Claude Code for the repository or for all projects, Codex,
   `.agents/skills`, or another folder. A link keeps it current with the AndroidKit clone; a copy can be committed.
6. **Builds the lowest module** once, which also builds AndroidKit. That takes 20 minutes or more.

Then ask the agent to port the app. The skill starts from the report. The script asks before each install or long
step, and running it again keeps the files that are there.

<details>
<summary>Its options</summary>

| Option | What it does |
| --- | --- |
| `--yes` | Takes every default without asking. |
| `--skills <list>` | Where to install the skill: `claude-project`, `claude-user`, `codex`, `agents`, a folder, or `none`, separated by commas. |
| `--copy`, `--link` | Copies the skill, or links to the clone (the default). |
| `--androidkit <folder>`, `--ref <ref>` | An AndroidKit clone to use, or the branch or tag to clone. |
| `--project <path>`, `--app <target>` | The Xcode project and app target, when there's more than one. |
| `--ca-bundle <pem>` | Root certificates for a TLS-inspecting proxy (default `$CA_BUNDLE`), kept in the git-ignored `<app>/Android/local.mk`. |
| `--skip-toolchain`, `--no-build` | Skips the toolchain checks, or the first build. |
| `--force` | Replaces the `Android/` files the setup wrote before. |

Tools/AppSetup also runs on its own:
`swift run --package-path <AndroidKit>/Tools/AppSetup app-setup --androidkit <AndroidKit> --repo <app repository>`.

</details>

## Installing the skill

The [one-command setup](#setting-up-in-one-command) installs it. By hand, copy the skill's folder to where your agent looks for skills. For Claude Code, that's the app repository's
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
