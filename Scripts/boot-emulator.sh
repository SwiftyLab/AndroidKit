#!/usr/bin/env bash
# Creates and boots a headless emulator as CI's emulator jobs do: a plain 1080 x 2400 screen at 420 dpi on port
# 5554, with KVM. Waits for it to finish booting, or shows its log and fails. Needs ANDROID_HOME with sdkmanager on
# PATH; sets ANDROID_AVD_HOME in GITHUB_ENV when there is one.
#
# Usage: Scripts/boot-emulator.sh API ABI [TAG]   e.g. Scripts/boot-emulator.sh 30 x86_64 google_apis
set -euo pipefail

api=$1 abi=$2 tag=${3:-google_apis}
image="system-images;android-$api;$tag;$abi"
log=build/emulator-tests/emulator.log
mkdir -p build/emulator-tests
if [ -e /dev/kvm ]; then
    sudo chgrp "$(id -gn)" /dev/kvm
    sudo chmod g+rw /dev/kvm
fi
sdkmanager "emulator" "$image" >/dev/null
export ANDROID_AVD_HOME="$HOME/.android/avd"
if [ -n "${GITHUB_ENV:-}" ]; then echo "ANDROID_AVD_HOME=$ANDROID_AVD_HOME" >>"$GITHUB_ENV"; fi
mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd -f -n tests -k "$image"
printf '%s\n' hw.lcd.width=1080 hw.lcd.height=2400 hw.lcd.density=420 >>"$ANDROID_AVD_HOME/tests.avd/config.ini"
"$ANDROID_HOME/emulator/emulator" -avd tests -port 5554 -no-window -no-audio -no-boot-anim -no-snapshot \
    -gpu swiftshader_indirect -memory 4096 -partition-size 8192 -cores 4 >"$log" 2>&1 &
emulator=$!
for _ in $(seq 480); do
    if ! kill -0 "$emulator" 2>/dev/null; then cat "$log"; exit 1; fi
    [ "$(timeout 5 adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && exit 0
    sleep 1
done
tail -50 "$log"
exit 1
