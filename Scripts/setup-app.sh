#!/usr/bin/env bash
# Sets an iOS app up for porting to Android with AndroidKit, in one command. Run it in the app's repository:
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/SwiftyLab/AndroidKit/main/Scripts/setup-app.sh)
#   <AndroidKit>/Scripts/setup-app.sh            (from a clone)
#
# It checks the toolchain and offers to install what's missing (Homebrew's colima and Docker, the Android SDK's
# platform tools and NDK r30), gets AndroidKit, builds its containers, surveys the app, writes the app's Android/
# folder with Tools/AppSetup, installs the port-ios-app-to-android skill for the AI coding agents you pick, and
# builds the first module. Then an agent, with the skill, does the rest of the port. It asks before each install or
# long step; --yes takes the defaults without asking. Running it again keeps what's there.
#
# Options:
#   --repo <folder>        the app's repository (default: the current folder)
#   --androidkit <folder>  an AndroidKit clone to use (default: the one this script is in, or a clone it makes in
#                          $ANDROIDKIT_HOME, ~/.androidkit by default)
#   --ref <ref>            the branch or tag to clone (default: main)
#   --project <path>       the .xcodeproj, when the repository has more than one with an app
#   --app <target>         the app target, when the project has more than one
#   --skills <list>        where to install the skill, without asking: comma-separated claude-project, claude-user,
#                          codex, agents, a folder, or none
#   --copy | --link        copy the skill, or link it to AndroidKit's clone so it stays current (default: link)
#   --ca-bundle <pem>      root certificates for a TLS-inspecting proxy, for downloads in the containers
#                          (default: $CA_BUNDLE). Kept in Android/local.mk, which git ignores.
#   --skip-toolchain       don't check or install the toolchain
#   --no-build             don't build the first module
#   --force                replace the Android/ files the setup wrote before
#   --yes                  take every default without asking
set -euo pipefail

ANDROIDKIT_URL=https://github.com/SwiftyLab/AndroidKit.git
NDK_VERSION=30.0.16248370
SWIFT_RELEASE=6.4.3
SKILL=port-ios-app-to-android

repo=$PWD
androidkit=
ref=main
project=
app=
skills=
skill_mode=
ca_bundle=${CA_BUNDLE:-}
skip_toolchain=
no_build=
force=
yes=

usage() {
  sed -n '2,/^set -euo/p' "$0" 2>/dev/null | sed -e '$d' -e 's/^# \{0,1\}//' | grep . \
    || echo "The options are at the top of Scripts/setup-app.sh in AndroidKit."
}

while [ $# -gt 0 ]; do
  case $1 in
    --repo) repo=$2; shift ;;
    --androidkit) androidkit=$2; shift ;;
    --ref) ref=$2; shift ;;
    --project) project=$2; shift ;;
    --app) app=$2; shift ;;
    --skills) skills=$2; shift ;;
    --copy) skill_mode=copy ;;
    --link) skill_mode="link" ;;
    --ca-bundle) ca_bundle=$2; shift ;;
    --skip-toolchain) skip_toolchain=1 ;;
    --no-build) no_build=1 ;;
    --force) force=1 ;;
    --yes|-y) yes=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "setup-app.sh: unknown option $1 (--help lists them)" >&2; exit 2 ;;
  esac
  shift
done

# --- Output and questions ------------------------------------------------------------------------------------

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
step() { printf '\n\033[1;34m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
ok() { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die() { printf '\033[31msetup-app.sh: %s\033[0m\n' "$*" >&2; exit 1; }

# Questions read the terminal, so they work when the script itself comes through a pipe. Without one, and
# without --yes, the default answer is taken.
tty_in=
if [ -r /dev/tty ] && { : </dev/tty; } 2>/dev/null; then tty_in=/dev/tty; fi

# ask <question> <default answer>: prints the answer.
ask() {
  local answer=
  if [ -n "$yes" ] || [ -z "$tty_in" ]; then printf '%s\n' "$2"; return; fi
  printf '  %s [%s] ' "$1" "$2" >/dev/tty
  read -r answer <"$tty_in" || answer=
  printf '%s\n' "${answer:-$2}"
}

# confirm <question> <y|n>: succeeds for yes.
confirm() {
  local hint=y/N
  [ "$2" = y ] && hint=Y/n
  case $(ask "$1 ($hint)" "$2") in [yY]*) return 0 ;; *) return 1 ;; esac
}

have() { command -v "$1" >/dev/null 2>&1; }

# --- The app's repository ------------------------------------------------------------------------------------

repo=$(cd "$repo" 2>/dev/null && pwd) || die "no folder $repo"
[ -n "$(find "$repo" -maxdepth 2 -name '*.xcodeproj' -not -path '*/Pods/*' -print -quit)" ] \
  || die "$repo has no Xcode project: run this in the iOS app's repository, or give --repo"
bold "Setting up $(basename "$repo") for Android with AndroidKit"

# --- The toolchain -------------------------------------------------------------------------------------------

os=$(uname -s)
android_home=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
if [ -z "$android_home" ]; then
  if [ "$os" = Darwin ]; then android_home=$HOME/Library/Android/sdk; else android_home=$HOME/Android/Sdk; fi
fi

brew_install() {
  # brew_install <what it's for> <formula or --cask name>...
  local why=$1; shift
  if ! have brew; then
    warn "$why: install it, or Homebrew (https://brew.sh) and run this again"
    return 1
  fi
  if confirm "Install $* with Homebrew, for $why?" y; then brew install "$@"; else return 1; fi
}

sdkmanager_path() {
  local candidate
  for candidate in "$android_home/cmdline-tools/latest/bin/sdkmanager" "$android_home"/cmdline-tools/*/bin/sdkmanager; do
    [ -x "$candidate" ] && { printf '%s\n' "$candidate"; return; }
  done
  have sdkmanager && command -v sdkmanager
}

java17_home() {
  if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; then printf '%s\n' "$JAVA_HOME"; return; fi
  if [ "$os" = Darwin ] && /usr/libexec/java_home -v 17+ >/dev/null 2>&1; then /usr/libexec/java_home -v 17+; return; fi
  local brewed
  for brewed in /opt/homebrew/opt/openjdk@17 /usr/local/opt/openjdk@17; do
    [ -x "$brewed/bin/java" ] && { printf '%s\n' "$brewed/libexec/openjdk.jdk/Contents/Home"; return; }
  done
  return 1
}

check_toolchain() {
  step "Checking the toolchain"
  have git || die "git is missing: install Xcode's command line tools (xcode-select --install)"
  ok "git"
  have swift || die "Swift is missing: install Xcode, or its command line tools (xcode-select --install)"
  ok "Swift on this computer ($(swift --version 2>/dev/null | head -1 | sed 's/.*version \([0-9.]*\).*/\1/'))"
  have python3 && ok "python3" || warn "python3 is missing: the survey is skipped (xcode-select --install has it)"

  if [ "$os" = Darwin ]; then
    if ! have docker || ! have colima; then
      brew_install "the build containers" colima docker || die "AndroidKit builds in Docker: install colima and docker"
    fi
    if ! docker info >/dev/null 2>&1; then
      if have colima && confirm "Docker isn't running. Start colima (8 CPUs, 16 GB of memory)?" y; then
        colima start --cpu 8 --memory 16
      else
        die "Docker isn't running: start it (colima start --cpu 8 --memory 16)"
      fi
    fi
  else
    have docker || die "Docker is missing: install it (https://docs.docker.com/engine/install/)"
    docker info >/dev/null 2>&1 || die "Docker isn't running, or this user can't reach it"
  fi
  ok "Docker"

  local java
  java=$(java17_home) || java=
  if [ -z "$java" ] && [ "$os" = Darwin ]; then
    brew_install "the Android SDK's tools" openjdk@17 && java=$(java17_home) || java=
  fi
  [ -n "$java" ] && ok "a JDK ($java)" || warn "no JDK 17 or newer: the Android SDK's sdkmanager needs one"

  local sdkmanager
  sdkmanager=$(sdkmanager_path) || sdkmanager=
  if [ ! -d "$android_home/platforms" ] || [ ! -d "$android_home/ndk/$NDK_VERSION" ] || [ ! -d "$android_home/platform-tools" ]; then
    if [ -z "$sdkmanager" ] && [ "$os" = Darwin ]; then
      brew_install "the Android SDK" --cask android-commandlinetools && sdkmanager=$(sdkmanager_path) || sdkmanager=
    fi
    if [ -n "$sdkmanager" ] && [ -n "$java" ] \
        && confirm "Install the Android SDK's platform tools, build tools, a platform and NDK $NDK_VERSION into $android_home?" y; then
      mkdir -p "$android_home"
      local packages=(platform-tools "platforms;android-36" "build-tools;36.0.0" "ndk;$NDK_VERSION")
      if [ -n "$yes" ]; then
        # --yes: the licenses are accepted as sdkmanager shows them.
        yes | JAVA_HOME=$java "$sdkmanager" --sdk_root="$android_home" --licenses >/dev/null
      fi
      JAVA_HOME=$java "$sdkmanager" --sdk_root="$android_home" "${packages[@]}"
    fi
  fi
  [ -d "$android_home/platforms" ] && ok "the Android SDK ($android_home)" \
    || warn "no Android SDK platform in $android_home: install one with Android Studio, or set ANDROID_HOME"
  [ -d "$android_home/ndk/$NDK_VERSION" ] && ok "NDK $NDK_VERSION" \
    || die "no NDK $NDK_VERSION in $android_home/ndk: install it with Android Studio's SDK Manager, or set ANDROID_HOME"
  [ -x "$android_home/platform-tools/adb" ] && ok "adb" || warn "no platform tools (adb): installing and running the app needs them"
}

[ -n "$skip_toolchain" ] || check_toolchain

# --- AndroidKit ----------------------------------------------------------------------------------------------

step "Getting AndroidKit"
is_androidkit() { [ -f "$1/Package.swift" ] && [ -d "$1/Tools/AppSetup" ] && grep -q '"UIKit"' "$1/Package.swift"; }
if [ -z "$androidkit" ]; then
  here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd) || here=
  if [ -n "$here" ] && is_androidkit "$here"; then
    androidkit=$here
  else
    androidkit=${ANDROIDKIT_HOME:-$HOME/.androidkit}/AndroidKit
    if [ ! -d "$androidkit/.git" ]; then
      confirm "Clone AndroidKit ($ref) into $androidkit?" y || die "AndroidKit is needed: clone it, and give --androidkit"
      mkdir -p "$(dirname "$androidkit")"
      git clone --branch "$ref" "$ANDROIDKIT_URL" "$androidkit"
    fi
  fi
fi
androidkit=$(cd "$androidkit" 2>/dev/null && pwd) || die "no folder $androidkit"
is_androidkit "$androidkit" || die "$androidkit isn't an AndroidKit clone with Tools/AppSetup"
ok "AndroidKit at $androidkit ($(git -C "$androidkit" rev-parse --short HEAD 2>/dev/null || echo 'not a git clone'))"

make_args=(ANDROID_HOME="$android_home")
[ -n "$ca_bundle" ] && make_args+=(CA_BUNDLE="$ca_bundle")

if [ -z "$skip_toolchain" ]; then
  if ! docker image inspect "androidkit-builder:$SWIFT_RELEASE" >/dev/null 2>&1; then
    if confirm "Build AndroidKit's build container (downloads Swift's Android SDK, about 10 minutes)?" y; then
      make -C "$androidkit" builder "${make_args[@]}"
    else
      warn "no build container: make -C $androidkit builder builds it"
    fi
  fi
  if ! docker image inspect "androidkit-gradle:$SWIFT_RELEASE" >/dev/null 2>&1 \
      && docker image inspect "androidkit-builder:$SWIFT_RELEASE" >/dev/null 2>&1; then
    if confirm "Build the Gradle packaging container, for the app's APK (a few minutes)?" y; then
      make -C "$androidkit" gradle-builder "${make_args[@]}"
    else
      warn "no packaging container: make -C $androidkit gradle-builder builds it"
    fi
  fi
  docker image inspect "androidkit-builder:$SWIFT_RELEASE" >/dev/null 2>&1 && ok "the build containers"
fi

# --- The app's Android folder --------------------------------------------------------------------------------

step "Writing Android/"
mkdir -p "$repo/Android/.generated"
survey=$androidkit/Tools/ObjCMigrate/skills/$SKILL/scripts/survey.py
if have python3 && [ -f "$survey" ]; then
  python3 "$survey" "$repo" </dev/null >"$repo/Android/.generated/survey.txt" 2>&1 \
    && ok "surveyed the app: Android/.generated/survey.txt" || warn "the survey failed: see Android/.generated/survey.txt"
fi
setup_args=(--repo "$repo" --androidkit "$androidkit")
[ -n "$project" ] && setup_args+=(--project "$project")
[ -n "$app" ] && setup_args+=(--app "$app")
[ -n "$ca_bundle" ] && setup_args+=(--ca-bundle "$ca_bundle")
[ -n "$force" ] && setup_args+=(--force)
# Commands that don't ask anything read /dev/null, so they don't take answers typed ahead for the questions.
swift build -c release --package-path "$androidkit/Tools/AppSetup" --product app-setup </dev/null >/dev/null \
  || die "Tools/AppSetup didn't build: swift build --package-path $androidkit/Tools/AppSetup shows why"
setup_output=$("$(swift build -c release --package-path "$androidkit/Tools/AppSetup" --show-bin-path)/app-setup" "${setup_args[@]}" </dev/null) \
  || die "the setup couldn't write Android/ (above)"
printf '%s\n' "$setup_output" | sed 's/^/  /'
first=$(printf '%s\n' "$setup_output" | sed -n 's/^Lowest module: //p')

# --- The porting skill for AI coding agents ------------------------------------------------------------------

step "Installing the $SKILL skill for your AI coding agents"
skill_source=$androidkit/Tools/ObjCMigrate/skills/$SKILL
codex_home=${CODEX_HOME:-$HOME/.codex}

if [ -z "$skills" ]; then
  default=
  [ -d "$HOME/.claude" ] && default=1
  [ -d "$codex_home" ] && default="${default:+$default }3"
  echo "  The skill tells an agent how to port the app, phase by phase. Where should it go?"
  echo "    1) Claude Code, for this repository   $repo/.claude/skills"
  echo "    2) Claude Code, for all your projects ~/.claude/skills"
  echo "    3) Codex                              ${codex_home/#$HOME/~}/skills"
  echo "    4) Other agents that read .agents     $repo/.agents/skills"
  echo "    5) Another folder"
  echo "    0) Nowhere"
  choice=$(ask "Numbers, separated by spaces:" "${default:-0}")
  skills=
  for n in $choice; do
    case $n in
      1) skills+=claude-project, ;;
      2) skills+=claude-user, ;;
      3) skills+=codex, ;;
      4) skills+=agents, ;;
      5) skills+="$(ask "Folder to put the skill in:" "$repo/.skills")," ;;
      0) ;;
      *) warn "no choice $n" ;;
    esac
  done
fi

rest=${skills//none/}
if [ -z "$skill_mode" ] && [ -n "${rest//,/}" ]; then
  echo "  A link follows AndroidKit's clone as it updates, but points into this computer's folders. Copy it to commit"
  echo "  it with the repository."
  case $(ask "Link or copy? (l/c)" l) in [cC]*) skill_mode=copy ;; *) skill_mode="link" ;; esac
fi

install_skill() {
  local folder=$1 dest=$1/$SKILL
  mkdir -p "$folder"
  if [ -L "$dest" ]; then
    rm "$dest"
  elif [ -e "$dest" ]; then
    if confirm "$dest is there. Replace it?" n; then rm -rf "$dest"; else warn "kept $dest"; return; fi
  fi
  if [ "$skill_mode" = copy ]; then cp -R "$skill_source" "$dest"; else ln -s "$skill_source" "$dest"; fi
  ok "$skill_mode: $dest"
}

agents=
add_agent() { case ", $agents, " in *", $1, "*) ;; *) agents=${agents:+$agents or }$1 ;; esac; }
IFS=, read -r -a picked <<<"$skills"
for pick in "${picked[@]}"; do
  case $pick in
    '' | none) ;;
    claude-project) install_skill "$repo/.claude/skills"; add_agent "Claude Code" ;;
    claude-user) install_skill "$HOME/.claude/skills"; add_agent "Claude Code" ;;
    codex) install_skill "$codex_home/skills"; add_agent Codex ;;
    agents) install_skill "$repo/.agents/skills"; add_agent "your agent" ;;
    *) install_skill "${pick/#\~/$HOME}"; add_agent "your agent" ;;
  esac
done
[ -n "$agents" ] || warn "not installed: $skill_source is the skill, for any agent that reads skills"

# --- The first build -----------------------------------------------------------------------------------------

if [ -z "$no_build" ] && [ -n "$first" ] && docker image inspect "androidkit-builder:$SWIFT_RELEASE" >/dev/null 2>&1; then
  step "Building $first, the lowest module"
  if confirm "Build it now? The first build compiles AndroidKit too, and takes 20 minutes or more." y; then
    log=$repo/Android/.generated/first-build.log
    if make -C "$repo/Android" build TARGET="$first" "${make_args[@]}" </dev/null >"$log" 2>&1; then
      ok "$first builds for Android"
    else
      warn "$first didn't build yet: errors in the app's code are the port's to fix. The log: Android/.generated/first-build.log"
      grep -m 5 'error:' "$log" | sed 's/^/    /' || true
    fi
  fi
fi

# --- What's next ---------------------------------------------------------------------------------------------

step "Done"
echo "  Android/setup-report.md says what the setup found and wrote, and what's left."
if [ -n "$agents" ]; then
  echo "  Next: open $agents in this repository, and ask it to port the app to Android with the $SKILL skill."
else
  echo "  Next: give an AI coding agent $skill_source, and ask it to port the app to Android."
fi
echo "  By hand: make -C Android generate, then make -C Android build TARGET=<module> (AndroidKit's docs/porting-an-app.md)."
