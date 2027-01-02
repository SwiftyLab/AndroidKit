#!/usr/bin/env bash
# Installs an APK, launches it, and checks it comes up and keeps running: the app's "launched" and "linked" log lines
# must appear and its process must still be alive 20 seconds later, with no crash in the log. For the all-frameworks
# release build of HelloUIKit, which links every framework (make smoke-run).
#
# Usage: Scripts/smoke-launch.sh DEVICE APK PACKAGE
set -euo pipefail

device=$1 apk=$2 package=$3
adb="${ANDROID_HOME:?set ANDROID_HOME}/platform-tools/adb"
run() { "$adb" -s "$device" "$@"; }
out=build/smoke
mkdir -p "$out"

run install -r "$apk" >/dev/null
run shell pm clear "$package" >/dev/null
run logcat -c
run shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
pid=""
for _ in $(seq 60); do
    pid=$(run shell pidof -s "$package" | tr -d '\r' || true)
    [ -n "$pid" ] && break
    sleep 1
done
if [ -z "$pid" ]; then echo "$package didn't start" >&2; exit 1; fi
ok=0
for _ in $(seq 60); do
    run logcat -d --pid="$pid" >"$out/logcat.txt" || true
    if grep -q "launch INFO launched" "$out/logcat.txt" && grep -q "linked PASS" "$out/logcat.txt"; then ok=1; break; fi
    if grep -q "linked FAIL" "$out/logcat.txt"; then break; fi
    sleep 1
done
sleep 20
run logcat -d >"$out/logcat-all.txt" || true
run exec-out screencap -p >"$out/screen.png" || true
if [ "$ok" != 1 ]; then echo "$package didn't report its launch and linked frameworks:" >&2; tail -40 "$out/logcat.txt" >&2; exit 1; fi
if [ "$(run shell pidof -s "$package" | tr -d '\r' || true)" != "$pid" ]; then
    echo "$package stopped running after launch:" >&2
    grep -E "FATAL|Fatal|crash|SIGSEGV|SIGABRT" "$out/logcat-all.txt" | tail -40 >&2 || true
    exit 1
fi
echo "$package launched and kept running with every framework linked"
