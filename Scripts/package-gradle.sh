#!/usr/bin/env bash
# Runs in the Gradle container (Docker/Dockerfile.gradle, `make gradle-builder`). Builds a signed APK with Gradle and
# the Android Gradle plugin, from a manifest, a folder of native libraries and an optional assets folder, like
# package-apk.sh, and also packages Maven and AAR dependencies and the app's iOS resources.
# Usage: package-gradle.sh <AndroidManifest.xml> <libs dir> <assets dir or -> <out.apk>
# Takes package-apk.sh's settings (RES, JAVA_SRC, THEME or THEME_FILE, EXTRA_LIBS, DEBUGGABLE, TARGET_SDK, KEYSTORE),
# plus:
# DEPENDENCIES: a file listing the app's Android libraries, one a line: `group:name:version`, or
#   `<configuration> group:name:version` (`runtimeOnly group:name:version`), or a path to an .aar or .jar (relative to
#   the file). `#` starts a comment.
# MAVEN_REPOS: more Maven repositories (space-separated URLs) besides Google's and Maven Central.
# GRADLE_EXTRA: a Gradle (Kotlin) script of the app's own, applied after AndroidKit's build file.
# RESOURCES: the app's iOS resources (space-separated paths: folders to search, .lproj and .xcassets folders, files).
#   Tools/BundlePacker packs them, with INFO_PLIST (the app's iOS Info.plist), into the assets where Bundle.main and
#   UIImage(named:) find them on Android. Without them the bundle still has an Info.plist with the APK's identity.
# ANDROID_SDK: the Android SDK (default /android-sdk, where the Makefile mounts the host's), for android.jar.
# AGP_VERSION: the Android Gradle plugin's version (default in Android/gradle/settings.gradle.kts).
# GRADLE_USER_HOME (default .build/gradle) keeps Gradle's downloads between runs of the throwaway container.
set -euo pipefail
manifest=$1
libs=$2
assets=$3
out=$4
root=$(cd "$(dirname "$0")/.." && pwd)
sdk=${ANDROID_SDK:-/android-sdk}
[ -d "$sdk/platforms" ] || { echo "No Android SDK at $sdk: mount one there or set ANDROID_SDK" >&2; exit 1; }
platform=$(ls -d "$sdk"/platforms/android-* | sort -V | tail -1)
compile_sdk=${platform##*android-}
build_tools=$(ls "$sdk/build-tools" 2>/dev/null | sort -V | tail -1 || true)
keystore=${KEYSTORE:-$HOME/.android/debug.keystore}
export GRADLE_USER_HOME=${GRADLE_USER_HOME:-$root/.build/gradle}

if [ ! -f "$keystore" ]; then
  mkdir -p "$(dirname "$keystore")"
  keytool -genkeypair -keystore "$keystore" -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000 >/dev/null 2>&1
fi

name=$(basename "$out" .apk)
stage=$root/.build/gradle-stage/$name
rm -rf "$stage"
mkdir -p "$stage/assets/AndroidKit" "$stage/jniLibs/arm64-v8a"
cp "$root/Android/gradle/settings.gradle.kts" "$root/Android/gradle/build.gradle.kts" "$stage/"

# The manifest, without what the Android Gradle plugin wants in the build file instead (the package, which is the
# namespace and application ID, and the version).
attribute() { sed -n "s/.*$1=\"\([^\"]*\)\".*/\1/p" "$manifest" | head -1; }
package=$(attribute package)
[ -n "$package" ] || { echo "$manifest has no package attribute" >&2; exit 1; }
version_code=$(attribute 'android:versionCode')
version_name=$(attribute 'android:versionName')
label=$(attribute 'android:label')
sed -E 's/[[:space:]](package|android:versionCode|android:versionName)="[^"]*"//g' "$manifest" > "$stage/AndroidManifest.xml"

# Assets: the notices, the theme, and the app's bundle (see package-apk.sh for the first two).
cp "$root/THIRD_PARTY_NOTICES.txt" "$stage/assets/AndroidKit/"
bash "$root/Scripts/theme-asset.sh" "$stage/assets/AndroidKit/theme.json"
theme_res=
if [ ! -s "$stage/assets/AndroidKit/theme.json" ] || python3 -c '
import json, sys
theme = json.load(open(sys.argv[1], encoding="utf-8"))
sys.exit(not (str(theme.get("base", "material")).lower() == "material" and not {"seed", "colors"} & theme.keys()))
' "$stage/assets/AndroidKit/theme.json"; then
  theme_res="$stage/theme-res"
  for mode in light dark; do
    values="$theme_res/values$([ "$mode" = dark ] && echo -night || true)-v34"
    mkdir -p "$values"
    echo "<resources><color name=\"uikit_window_background\">@android:color/system_surface_$mode</color></resources>" > "$values/colors.xml"
  done
fi
packer_args=(--assets "$stage/assets" --bundle-id "$package")
[ -n "$version_name" ] && packer_args+=(--version-name "$version_name")
[ -n "$version_code" ] && packer_args+=(--version-code "$version_code")
[ -n "$label" ] && [[ $label != @* ]] && packer_args+=(--name "$label")
[ -n "${INFO_PLIST:-}" ] && packer_args+=(--info-plist "$INFO_PLIST")
# shellcheck disable=SC2206 # RESOURCES is a space-separated list.
resources=(${RESOURCES:-})
# Quiet unless it fails: SwiftPM prints compile errors on standard output.
packer_log=$stage/bundlepacker-build.log
# One build folder per path the checkout is mounted at: Clang's module cache records its absolute path, so a build
# from another mount (`make test-tools` mounts the checkout at /src) can't reuse it.
packer_scratch=$root/.build/bundlepacker-$(printf %s "$root" | cksum | cut -d' ' -f1)
swift build -c release --package-path "$root/Tools/BundlePacker" --scratch-path "$packer_scratch" \
  --product BundlePacker >"$packer_log" 2>&1 || { cat "$packer_log" >&2; echo "Couldn't build Tools/BundlePacker" >&2; exit 1; }
"$packer_scratch/release/BundlePacker" "${packer_args[@]}" "${resources[@]+"${resources[@]}"}"

cp "$libs"/*.so "$stage/jniLibs/arm64-v8a/"
for lib in ${EXTRA_LIBS:-}; do cp "$lib" "$stage/jniLibs/arm64-v8a/"; done

join() { local IFS=:; echo "$*"; }
res_dirs=("$root/Android/res")
[ -n "$theme_res" ] && res_dirs+=("$theme_res")
[ -n "${RES:-}" ] && res_dirs+=("$RES")
asset_dirs=("$stage/assets")
[ "$assets" != "-" ] && [ -d "$assets" ] && asset_dirs+=("$assets")
java_dirs=()
if ! grep -q 'android:hasCode="false"' "$manifest"; then
  java_dirs+=("$root/Android/java")
  [ -n "${JAVA_SRC:-}" ] && java_dirs+=("$JAVA_SRC")
  # The bridges to Play and Firebase libraries (Android/java-play/<bridge>) are compiled only when the app depends on
  # their library; Android/java-play/dependencies.txt lists which library each needs.
  if [ -n "${DEPENDENCIES:-}" ]; then
    while read -r bridge coordinate; do
      case $bridge in ''|'#'*) continue ;; esac
      if grep -vE '^[[:space:]]*#' "$DEPENDENCIES" | grep -qE "(^|[[:space:]])${coordinate//./\\.}:"; then
        java_dirs+=("$root/Android/java-play/$bridge")
        echo "Play library bridge: $bridge ($coordinate)"
        # A bridge's manifest.xml holds what it adds to <application> (a service, an activity).
        fragment="$root/Android/java-play/$bridge/manifest.xml"
        if [ -f "$fragment" ]; then
          python3 - "$stage/AndroidManifest.xml" "$fragment" <<'PY'
import sys
manifest, fragment = sys.argv[1], open(sys.argv[2]).read().strip()
text = open(manifest).read()
if "</application>" not in text:
    sys.exit(manifest + " has no <application> for a Play library bridge's components")
open(manifest, "w").write(text.replace("</application>", fragment + "\n    </application>", 1))
PY
        fi
      fi
    done < <(sed -nE 's/^#[[:space:]]*bridge[[:space:]]+([a-z]+)[[:space:]]+([^[:space:]]+).*/\1 \2/p' "$root/Android/java-play/dependencies.txt")
  fi
fi

properties=(
  -Pandroidkit.projectName="$name"
  -Pandroidkit.namespace="$package"
  -Pandroidkit.applicationId="$package"
  -Pandroidkit.compileSdk="$compile_sdk"
  -Pandroidkit.targetSdk="${TARGET_SDK:-35}"
  -Pandroidkit.manifest="$stage/AndroidManifest.xml"
  -Pandroidkit.keystore="$keystore"
  -Pandroidkit.resDirs="$(join "${res_dirs[@]}")"
  -Pandroidkit.assetDirs="$(join "${asset_dirs[@]}")"
  -Pandroidkit.jniLibDirs="$stage/jniLibs"
  -Pandroidkit.javaDirs="$(join "${java_dirs[@]+"${java_dirs[@]}"}")"
)
[ -n "$build_tools" ] && properties+=(-Pandroidkit.buildTools="$build_tools")
[ -n "$version_code" ] && properties+=(-Pandroidkit.versionCode="$version_code")
[ -n "$version_name" ] && properties+=(-Pandroidkit.versionName="$version_name")
[ -n "${DEPENDENCIES:-}" ] && properties+=(-Pandroidkit.dependencies="$(cd "$(dirname "$DEPENDENCIES")" && pwd)/$(basename "$DEPENDENCIES")")
[ -n "${MAVEN_REPOS:-}" ] && properties+=(-Pandroidkit.repositories="$MAVEN_REPOS")
[ -n "${GRADLE_EXTRA:-}" ] && properties+=(-Pandroidkit.extraScript="$(cd "$(dirname "$GRADLE_EXTRA")" && pwd)/$(basename "$GRADLE_EXTRA")")
[ -n "${AGP_VERSION:-}" ] && properties+=(-Pandroidkit.agpVersion="$AGP_VERSION")
variant=Release
[ -n "${DEBUGGABLE:-}" ] && variant=Debug

echo "sdk.dir=$sdk" > "$stage/local.properties"
(cd "$stage" && gradle --no-daemon --console=plain -q -Pandroid.useAndroidX=true "${properties[@]}" "assemble$variant")
lower=$(echo "$variant" | tr '[:upper:]' '[:lower:]')
apk=$stage/build/outputs/apk/$lower/$name-$lower.apk
# Every file the bundle's index lists must be in the APK: at launch, one that's missing is left out of Bundle.main.
python3 - "$apk" "$stage/assets/AndroidKit/Bundle.index" <<'PY'
import sys, zipfile
names = set(zipfile.ZipFile(sys.argv[1]).namelist())
listed = open(sys.argv[2], encoding="utf-8").read().splitlines()[2:]
missing = [path for path in listed if path and "assets/AndroidKit/Bundle/" + path not in names]
if missing:
    sys.exit("The APK lacks bundle files its index lists (left out by the Android Gradle plugin?): " + ", ".join(missing))
PY
mkdir -p "$(dirname "$out")"
cp "$apk" "$out"
[ -n "${KEYSTORE:-}" ] || echo "Signed with the debug key ($keystore): set KEYSTORE to sign with your own"
echo "Wrote $out ($(du -h "$out" | cut -f1))"
