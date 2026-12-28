#!/usr/bin/env bash
# Run the SwiftPM test executable under Android's shell. Activity/JNI tests run separately in EmulatorTests.
set -euo pipefail
device=$1
bundle=$2
binary=AndroidKitPackageTests.xctest
results=build/api-results
adb_device() { "$ANDROID_HOME/platform-tools/adb" -s "$device" "$@"; }

if [[ $(adb_device shell getprop ro.kernel.qemu) != 1 ]]; then
  echo "Use an Android emulator for the package tests" >&2
  exit 1
fi
mkdir -p "$results"
remote=$(adb_device shell mktemp -d /data/local/tmp/androidkit.XXXXXXXX)
[[ $remote =~ ^/data/local/tmp/androidkit\.[a-zA-Z0-9]+$ ]] || exit 1
trap 'adb_device shell rm -rf "$remote"' EXIT
adb_device push "$bundle/." "$remote/"
adb_device shell "cd $remote && chmod 755 $binary && mkdir -p build/fonts tmp &&
  ln -s /system/fonts/Roboto-Regular.ttf build/fonts/ &&
  ln -s /system/fonts/NotoColorEmoji.ttf build/fonts/"

# Modern system images use outline emoji. Also exercise bitmap strikes when the host
# has the same optional CBDT fixture used by TextEngineTests.
bitmap_font=build/fonts/NotoColorEmoji-CBDT.ttf
if [[ -f "$bitmap_font" ]]; then
  adb_device push "$bitmap_font" "$remote/$bitmap_font"
fi

status=0
run_suite() {
  local suite=$1 arguments=$2 summary=$3 log="$results/$1.log"
  local extra=""
  if [[ "$suite" == jni-lifecycle || "$suite" == jni-main ]]; then extra="ANDROIDKIT_ISOLATED_JNI_TESTS=1"; fi
  echo "Running $suite on $device"
  if adb_device shell "cd $remote && export LD_LIBRARY_PATH=$remote TMPDIR=$remote/tmp HOME=$remote CFFIXED_USER_HOME=$remote LLVM_PROFILE_FILE=$remote/$suite.profraw $extra &&
      timeout 600 ./$binary $arguments" >"$log" 2>&1 && grep -Eq "$summary" "$log"; then
    tail -n 4 "$log"
  else
    status=1
    grep -E 'error:|recorded an issue|failed' "$log" || true
    tail -n 20 "$log"
  fi
  adb_device pull "$remote/$suite.profraw" "$results/" || status=1
}

run_suite xctest '' 'Executed [1-9][0-9]* tests?'
run_suite swift-testing '--testing-library swift-testing --no-parallel --skip IsolatedServiceLifecycleTests' 'Test run with [1-9][0-9]* tests? .*passed'
# JNI class references are cached for the lifetime of the process. Keep the fixture
# VM and all its references out of the ordinary package test process.
run_suite jni-lifecycle '--testing-library swift-testing --no-parallel --filter IsolatedServiceLifecycleTests' 'Test run with [1-9][0-9]* tests? .*passed'
run_suite jni-main 'AndroidJNIServicesTests.IsolatedConnectivityTests/testRejectedSubscriptionLookupCachesTheNegativeAnswer' 'Test Case .*testRejectedSubscriptionLookupCachesTheNegativeAnswer.* passed'
if [[ $status != 0 ]]; then exit "$status"; fi

bash Scripts/report-device-coverage.sh "$bundle" "$results"
