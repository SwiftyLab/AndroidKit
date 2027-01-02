#!/usr/bin/env bash
# Runs Tests/UIKitTests/Parity's scenarios on the iOS simulator and writes what iOS gives to
# Tests/UIKitTests/Parity/IOSParityValues.swift, which IOSParityTests compares AndroidKit with.
#
# Usage: Scripts/record-ios-parity.sh [--check] [SIMULATOR]
#   --check     fail if iOS gives other values than the file holds, without changing it (CI)
#   SIMULATOR   a booted simulator's UDID or name (default: the first booted one)
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
check=0
if [ "${1:-}" = "--check" ]; then check=1; shift; fi
device=${1:-booted}
output="$root/Tests/UIKitTests/Parity/IOSParityValues.swift"
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT

app="$work/Parity.app"
mkdir -p "$app"
cp "$root/Scripts/ios-parity/Info.plist" "$app/Info.plist"
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
arch=$(uname -m)
env -u SDKROOT xcrun --sdk iphonesimulator swiftc -module-name Parity -sdk "$sdk" -target "$arch-apple-ios17.0-simulator" \
    -swift-version 5 "$root/Tests/UIKitTests/Parity/ParityScenarios.swift" "$root/Scripts/ios-parity/main.swift" -o "$app/Parity"

xcrun simctl install "$device" "$app"
# The simulator's console carries the app's output; the scenarios end the app when they're done.
xcrun simctl launch --console-pty --terminate-running-process "$device" dev.androidkit.parity >"$work/console.txt" 2>&1 || true
tr -d '\r' <"$work/console.txt" >"$work/lines.txt"
if ! grep -q '^PARITY-END' "$work/lines.txt"; then
    echo "The scenarios didn't finish on the simulator:" >&2
    tail -40 "$work/lines.txt" >&2
    exit 1
fi
version=$(sed -n 's/^PARITY-BEGIN //p' "$work/lines.txt" | head -1)

python3 - "$work/lines.txt" "$work/IOSParityValues.swift" "$version" <<'PY'
import sys
lines, target, version = sys.argv[1], sys.argv[2], sys.argv[3]
scenarios = {}
for line in open(lines):
    if not line.startswith("PARITY "):
        continue
    _, name, rest = line.rstrip("\n").split(" ", 2)
    scenarios.setdefault(name, []).append(rest)
def literal(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'
out = ["// Written by Scripts/record-ios-parity.sh from the iOS simulator. Don't edit: record again.", "",
       "enum IOSParityValues {", f"    static let systemVersion = {literal(version)}", "",
       "    static let recorded: [String: [String]] = ["]
for name in sorted(scenarios):
    out.append(f"        {literal(name)}: [")
    out += [f"            {literal(v)}," for v in scenarios[name]]
    out.append("        ],")
out += ["    ]", "}", ""]
open(target, "w").write("\n".join(out))
PY

if [ "$check" = 1 ]; then
    # The iOS version isn't compared: a newer simulator that gives the same values passes.
    if ! diff -u <(grep -v systemVersion "$output") <(grep -v systemVersion "$work/IOSParityValues.swift"); then
        echo "iOS $version gives other values than $output holds: record again and review the change." >&2
        exit 1
    fi
    echo "iOS $version gives the recorded values."
else
    cp "$work/IOSParityValues.swift" "$output"
    echo "Recorded iOS $version's values in $output"
fi
