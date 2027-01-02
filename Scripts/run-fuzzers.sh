#!/usr/bin/env bash
# Builds Fuzz/'s libFuzzer targets with the fuzzer and address sanitizers and runs each for SECONDS (default 60),
# starting from Fuzz/Corpus. New inputs go to build/fuzz/corpus, crashes to build/fuzz/crashes. Runs in the build
# container (make fuzz). Fails if any target crashes.
#
# Usage: Scripts/run-fuzzers.sh [SECONDS]
set -euo pipefail

seconds=${1:-60}
root=$(cd "$(dirname "$0")/.." && pwd)
out="$root/build/fuzz"
mkdir -p "$out/crashes"
# swiftc keeps only the last -sanitize= it's given, and SwiftPM passes --sanitize=fuzzer and --sanitize=address as
# two, which leaves Swift code without coverage: the combined flag goes last so the fuzzer sees what each input reaches.
flags=(--package-path "$root/Fuzz" --build-system native --scratch-path "$root/.build/fuzz" -c debug
    --sanitize=fuzzer --sanitize=address -Xswiftc "-sanitize=fuzzer,address")
swift build "${flags[@]}"
bin=$(swift build "${flags[@]}" --show-bin-path)
status=0
for pair in FuzzInterfaceBuilder:interface-builder FuzzStringTables:string-tables FuzzNetworkParsers:network-parsers; do
    target=${pair%%:*} corpus=${pair#*:}
    mkdir -p "$out/corpus/$corpus"
    echo "== $target for ${seconds}s"
    # Leaks aren't checked: Foundation on Linux leaks the errors it makes when XML or a property list doesn't parse.
    # Swift's backtracer is off so the sanitizer reports a crash itself (the backtracer trips the sanitizer).
    if ! env ASAN_OPTIONS=detect_leaks=0 SWIFT_BACKTRACE=enable=no "$bin/$target" -max_total_time="$seconds" -timeout=10 -rss_limit_mb=4096 -detect_leaks=0 -artifact_prefix="$out/crashes/$target-" \
        "$out/corpus/$corpus" "$root/Fuzz/Corpus/$corpus"; then
        echo "$target found a crash: see $out/crashes" >&2
        status=1
    fi
done
exit $status
