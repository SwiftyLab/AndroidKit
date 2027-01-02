#!/usr/bin/env bash
# Runs on the host. Builds a signed APK from a manifest, a folder of native libraries and an optional
# assets folder, with the Android SDK's aapt2, d8, zipalign and apksigner (no Gradle).
# Usage: package-apk.sh <AndroidManifest.xml> <libs dir> <assets dir or -> <out.apk>
# Resources: AndroidKit's Android/res (Theme.UIKit), plus the app's own res folder in RES, if any.
# Java: unless the manifest says android:hasCode="false", AndroidKit's Android/java (the accessibility
# bridge TalkBack needs and the text input bridge the keyboard connects through) plus the app's own Java
# sources in JAVA_SRC, if any, are compiled with the host's javac against android.jar and dexed with d8 into
# classes.dex. Nothing is shrunk or obfuscated.
# Notices: THIRD_PARTY_NOTICES.txt goes in as assets/AndroidKit/THIRD_PARTY_NOTICES.txt, as the licences of the
# libraries in the APK ask.
# Theme: THEME (a theme's name) or THEME_FILE (a JSON file) goes in as assets/AndroidKit/theme.json, which UIKit reads
# at launch. See theme-asset.sh. With Material, and no colors of the file's own, the window has the device's surface
# color until UIKit draws, on Android 14 and later, which has it as a resource. Otherwise it's white or black.
# EXTRA_LIBS: more .so files to package (space-separated), e.g. the Vulkan validation layer. DEBUGGABLE=1
# marks the app debuggable, which Android wants before it loads layers from the APK.
# TARGET_SDK defaults to 35, where Android draws apps edge to edge: UIKit keeps content out from under the
# system bars and cutout with the insets AndroidJNIServices reads through JNI. An app that turns those
# services off (NDKPlatform.servicesFactory = nil) has no insets at 35 and should build with TARGET_SDK=34.
set -euo pipefail
manifest=$1
libs=$2
assets=$3
out=$4
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
sdk=${sdk/#\~/$HOME}
tools=$(ls -d "$sdk"/build-tools/* | sort -V | tail -1)
platform=$(ls -d "$sdk"/platforms/android-* | sort -V | tail -1)
keystore=${KEYSTORE:-$HOME/.android/debug.keystore}

if [ ! -f "$keystore" ]; then
  mkdir -p "$(dirname "$keystore")"
  keytool -genkeypair -keystore "$keystore" -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000 >/dev/null
fi

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$stage/assets/AndroidKit"
cp "$root/THIRD_PARTY_NOTICES.txt" "$stage/assets/AndroidKit/"
bash "$root/Scripts/theme-asset.sh" "$stage/assets/AndroidKit/theme.json"
asset_args=(-A "$stage/assets")
[ "$assets" != "-" ] && [ -d "$assets" ] && asset_args+=(-A "$assets")
theme_res=
# Without a theme of its own the app has the default one, Material.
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
res_args=()
for res in "$root/Android/res" ${theme_res:+"$theme_res"} ${RES:+"$RES"}; do
  zip="$stage/res-$(echo "$res" | shasum | cut -c1-8).zip"
  "$tools/aapt2" compile --dir "$res" -o "$zip"
  res_args+=(-R "$zip")
done
debug_args=()
[ -n "${DEBUGGABLE:-}" ] && debug_args=(--debug-mode)
"$tools/aapt2" link -o "$stage/base.apk" --manifest "$manifest" -I "$platform/android.jar" --auto-add-overlay \
  "${debug_args[@]+"${debug_args[@]}"}" \
  --min-sdk-version 30 --target-sdk-version "${TARGET_SDK:-35}" "${res_args[@]}" "${asset_args[@]}"
if ! grep -q 'android:hasCode="false"' "$manifest"; then
  java_files=()
  while IFS= read -r f; do java_files+=("$f"); done < <(find "$root/Android/java" ${JAVA_SRC:+"$JAVA_SRC"} -name '*.java' | sort)
  mkdir -p "$stage/classes" "$stage/dex"
  javac --release 11 -Xlint:all,-options -Werror -classpath "$platform/android.jar" -d "$stage/classes" "${java_files[@]}"
  class_files=()
  while IFS= read -r f; do class_files+=("$f"); done < <(find "$stage/classes" -name '*.class' | sort)
  "$tools/d8" --release --min-api 30 --lib "$platform/android.jar" --output "$stage/dex" "${class_files[@]}"
  (cd "$stage/dex" && zip -q ../base.apk classes*.dex)
fi
case ${ANDROID_ARCH:-aarch64} in
  aarch64) abi=arm64-v8a ;;
  x86_64) abi=x86_64 ;;
  *) echo "Unsupported Android architecture: $ANDROID_ARCH" >&2; exit 1 ;;
esac
mkdir -p "$stage/lib/$abi"
cp "$libs"/*.so "$stage/lib/$abi/"
for lib in ${EXTRA_LIBS:-}; do cp "$lib" "$stage/lib/$abi/"; done
# Libraries stored uncompressed and page-aligned load straight from the APK.
(cd "$stage" && zip -q -0 -r base.apk lib)
"$tools/zipalign" -P 16 -f 4 "$stage/base.apk" "$stage/aligned.apk"
mkdir -p "$(dirname "$out")"
"$tools/apksigner" sign --ks "$keystore" --ks-pass pass:android --key-pass pass:android \
  --out "$out" "$stage/aligned.apk"
rm -f "$out.idsig"
echo "Wrote $out ($(du -h "$out" | cut -f1))"
