#!/usr/bin/env bash
# Runs a command in the Android build container, after linking the NDK mounted at /ndk into the
# Swift Android SDK (the container is throwaway, so this runs every time; it only makes symlinks).
set -euo pipefail
export ANDROID_NDK_HOME=${ANDROID_NDK_HOME:-/ndk}
for bundle in "$HOME"/.swiftpm/swift-sdks/*_android.artifactbundle; do
  if [ -d "$bundle" ] && [ ! -e "$bundle/swift-android/ndk-sysroot/usr/include" ]; then
    bash "$bundle/swift-android/scripts/setup-android-sdk.sh" >/dev/null
  fi
done
exec "$@"
