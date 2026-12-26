#!/usr/bin/env bash
# Runs in the build container. Copies the app's shared library to <out>/libmain.so (NativeActivity's
# default name) along with every library it needs from the Swift Android SDK and the NDK (libc++_shared),
# following DT_NEEDED entries. System libraries (libc, libandroid, libvulkan, …) stay on the device. A library
# `make foundation` rebuilt with AndroidKit's patches (Docker/cache/foundation-<release>) replaces the SDK's.
# Usage: collect-libs.sh <app shared object> <out dir> [strip]
set -euo pipefail
app=$1
out=$2
strip=${3:-}
sdk=$(echo "$HOME"/.swiftpm/swift-sdks/*_android.artifactbundle/swift-android/swift-resources/usr/lib/swift-aarch64/android)
ndk=$(echo /ndk/toolchains/llvm/prebuilt/*/sysroot/usr/lib/aarch64-linux-android)
release=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -1)
patched=$(cd "$(dirname "$0")/.." && pwd)/Docker/cache/foundation-$release
if [ ! -f "$patched/libFoundationEssentials.so" ]; then
  echo "collect-libs: no $patched/libFoundationEssentials.so, so Locale.current will be en_001: run make foundation in AndroidKit" >&2
fi
rm -rf "$out"
mkdir -p "$out"
cp "$app" "$out/libmain.so"
queue=("$out/libmain.so")
seen=" "
while ((${#queue[@]})); do
  file=${queue[0]}
  queue=("${queue[@]:1}")
  for lib in $(llvm-objdump -p "$file" | awk '/NEEDED/ { print $2 }'); do
    [[ $seen == *" $lib "* ]] && continue
    seen+="$lib "
    for dir in "$patched" "$sdk" "$ndk"; do
      if [ -f "$dir/$lib" ]; then
        cp "$dir/$lib" "$out/"
        queue+=("$out/$lib")
        break
      fi
    done
  done
done
if [ -n "$strip" ]; then
  for f in "$out"/*.so; do llvm-objcopy --strip-debug "$f"; done
fi
chmod 644 "$out"/*.so
ls -1 "$out"
