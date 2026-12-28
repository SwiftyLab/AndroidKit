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
  # Codecov matches source files against the checkout, outside the build container.
  sed 's|^SF:/src/|SF:|' "$lcov" > "$results/coverage.lcov"
fi
