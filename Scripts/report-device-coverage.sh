#!/usr/bin/env bash
# The standalone test binary links the same framework objects as the activity, plus the package tests.
# Use its coverage maps once, and combine the matching instrumented function counts from both processes.
set -euo pipefail
bundle=$1
results=$2
binary=AndroidKitPackageTests.xctest
tools=("$ANDROID_NDK"/toolchains/llvm/prebuilt/*/bin)
llvm=${tools[0]}
if [[ ! -x $llvm/llvm-cov ]]; then
  echo "report-device-coverage: no llvm-cov in the NDK at ${ANDROID_NDK:-(ANDROID_NDK unset)}" >&2
  exit 1
fi
# The package suites' profiles, where run-device-tests.sh pulls them; <results> is where the report goes.
package_results=build/api-results
profiles=("$package_results"/{xctest,swift-testing,jni-lifecycle,jni-main}.profraw)
mode=package
if [[ $# -gt 2 ]]; then
  profiles+=("${@:3}")
  mode=combined
fi

mkdir -p "$results"
"$llvm/llvm-profdata" merge -sparse "${profiles[@]}" -o "$results/tests.profdata"
source_options=("$bundle/$binary" -instr-profile="$results/tests.profdata" -path-equivalence="/src,$PWD"
                -ignore-filename-regex='(/Tests/|/\.build/|/Generated/|/freetype/|/harfbuzz/)')
"$llvm/llvm-cov" report "${source_options[@]}" -show-instantiation-summary > "$results/coverage.txt"
"$llvm/llvm-cov" show "${source_options[@]}" -format=html -output-dir="$results/html"
tail -n 1 "$results/coverage.txt"
"$llvm/llvm-cov" export "$bundle/$binary" -summary-only -instr-profile="$results/tests.profdata" \
  -ignore-filename-regex='(/\.build/|/Generated/|/freetype/|/harfbuzz/)' \
  | python3 Scripts/device-coverage.py "$mode" | tee "$results/targets.txt"
if [[ $mode == combined ]]; then
  lcov=$(mktemp)
  trap 'rm -f "$lcov"' EXIT
  "$llvm/llvm-cov" export "${source_options[@]}" -format=lcov -skip-branches > "$lcov"
  python3 Scripts/device-coverage.py gaps "$results/uncovered-functions.txt" "$results/instantiations.txt" < "$lcov" > "$results/uncovered.txt"
  # With -show-instantiation-summary, column 9 is LLVM's "Missed Insts." total.
  expected=$(awk '$1 == "TOTAL" {print $9}' "$results/coverage.txt")
  actual=$(awk 'END {print NR}' "$results/uncovered-functions.txt")
  if [[ "$actual" != "$expected" ]]; then
    echo "LCOV listed $actual missed instantiations, but llvm-cov report counted $expected" >&2
    exit 1
  fi
  expected_counts=$(awk '$1 == "TOTAL" {print ($8 - $9) "/" $8}' "$results/coverage.txt")
  actual_counts=$(awk '$1 == "TOTAL" {print $NF}' "$results/instantiations.txt")
  if [[ "$actual_counts" != "$expected_counts" ]]; then
    echo "LCOV reached $actual_counts instantiations, but llvm-cov report counted $expected_counts" >&2
    exit 1
  fi
  python3 Scripts/device-api.py report "$bundle/public-api.json.gz" "$results" < "$lcov"
  cat "$results/public-api.txt"
  # Codecov matches source files against the checkout, outside the build container. A line count llvm-cov
  # derived by subtracting counters can come out negative, from counters that threads bumped at once, and is
  # printed wrapped to near 2^64. Codecov reads counts as signed 64-bit and drops the whole report for one,
  # so such a line counts as not run. Codecov gets line records only: the function records, Swift's mangled
  # names, are 14 of the report's 16 MB, and Codecov's processing never finished with them. Functions stay in
  # coverage.txt and the HTML report.
  sed 's|^SF:/src/|SF:|' "$lcov" \
    | awk -F'[:,]' '/^FN/ {next} /^DA:/ && length($3) >= 19 && $3 > 9223372036854775807 {print "DA:" $2 ",0"; next} {print}' \
    > "$results/coverage.lcov"
fi
