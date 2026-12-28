#!/usr/bin/env bash
# Runs in the build container. Builds libFoundationEssentials.so for Android from the swift-foundation source
# of the SDK's Swift release with AndroidKit's patches (Docker/foundation/*.patch), with the flags of swift-foundation's
# own CMake build, linked to the SDK's own _FoundationCShims and _FoundationCollections. The SDK's
# FoundationEssentials.swiftmodule still builds the apps; only the library in the APK changes, so the patches may only
# change what functions do, never a declaration the SDK's other libraries or an app could see. Before writing the
# library, the script checks that it exports every symbol the SDK's library does and needs nothing from libraries the
# SDK's one doesn't, so an incompatible build fails here instead of on a device.
# Usage: build-foundation.sh <source .tar.gz> <patch dir> <out dir>
set -euo pipefail
src_archive=$1
patch_dir=$2
out=$3
sdk=$(echo "$HOME"/.swiftpm/swift-sdks/*_android.artifactbundle/swift-android)
arch=${ANDROID_ARCH:-aarch64}
case $arch in aarch64|x86_64) ;; *) echo "$(basename "$0"): ANDROID_ARCH must be aarch64 or x86_64, not $arch" >&2; exit 1 ;; esac
res=$sdk/swift-resources/usr/lib/swift-$arch
static=$sdk/swift-resources/usr/lib/swift_static-$arch/android
original=$res/android/libFoundationEssentials.so
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

tar -xzf "$src_archive" -C "$work" --strip-components 1
for patch in "$patch_dir"/*.patch; do
  git -C "$work" apply "$(cd "$(dirname "$patch")" && pwd)/$(basename "$patch")"
done

# The API level the SDK's library was built for, the first word of its Android ELF note, so the new one needs no
# newer libc.
word=$(llvm-objdump -s -j .note.android.ident "$original" | awk '/Andr/ { getline; print $3; exit }')
[[ $word =~ ^[0-9a-f]{8}$ ]] || { echo "build-foundation: can't read the API level of $original" >&2; exit 1; }
api=$((16#${word:6:2}${word:4:2}${word:2:2}${word:0:2}))

# swift-foundation's CMake flags for FoundationEssentials (Sources/FoundationEssentials/CMakeLists.txt and the
# availability macros of the top-level CMakeLists.txt).
flags=()
for feature in VariadicGenerics Lifetimes AddressableTypes BuiltinModule AccessLevelOnImport StrictConcurrency; do
  flags+=(-enable-experimental-feature "$feature")
done
flags+=(-enable-upcoming-feature InferSendableFromCaptures -enable-upcoming-feature MemberImportVisibility)
versions=$(sed -n '/list(APPEND _SwiftFoundation_versions/,/)/p' "$work/CMakeLists.txt" | grep -o '"[0-9.]*"' | tr -d '"')
base=$(sed -n 's/^set(_SwiftFoundation_BaseAvailability "\(.*\)")$/\1/p' "$work/CMakeLists.txt")
[ -n "$versions" ] && [ -n "$base" ] || { echo "build-foundation: can't read the availability macros" >&2; exit 1; }
for version in $versions; do
  flags+=(-Xfrontend -enable-experimental-feature -Xfrontend "AvailabilityMacro=FoundationPreview $version:$base")
done

# The SDK's static _FoundationCShims and _FoundationCollections, which FoundationEssentials.swiftmodule links by name,
# in a folder of their own so the linker finds no other static library.
mkdir -p "$work/out" "$work/link"
ln -s "$static/lib_FoundationCShims.a" "$static/lib_FoundationCollections.a" "$work/link/"
# Quoted, as some file names have spaces.
find "$work/Sources/FoundationEssentials" -name '*.swift' | sort | sed 's/.*/"&"/' > "$work/sources.txt"
# The linker flags are the SDK's (swift-toolset.json) with its clang resources (the NDK's, linked by
# setup-android-sdk.sh).
swiftc -target "$arch-unknown-linux-android$api" -sdk "$sdk/ndk-sysroot" -resource-dir "$res" \
  -Xclang-linker -fuse-ld=lld -Xclang-linker -resource-dir -Xclang-linker "$sdk/swift-resources/usr/lib/swift/clang" \
  -Xlinker -z -Xlinker max-page-size=16384 -L "$work/link" \
  -module-name FoundationEssentials -package-name SwiftFoundation -parse-as-library -O -wmo -num-threads 3 \
  -I "$res/_FoundationCShims" -Xcc -D_GNU_SOURCE "${flags[@]}" \
  -emit-library -o "$work/out/libFoundationEssentials.so" -module-cache-path "$work/cache" \
  -Xlinker -soname=libFoundationEssentials.so -Xlinker -z -Xlinker defs -no-toolchain-stdlib-rpath -Xlinker -rpath -Xlinker '$ORIGIN' \
  -suppress-warnings \
  -l_FoundationCShims -l_FoundationCollections @"$work/sources.txt"
lib=$work/out/libFoundationEssentials.so

symbols() { llvm-objdump -T "$1" | awk '$1 ~ /^[0-9a-f]+$/ && !/\*UND\*/ { print $NF }' | sort -u; }
needed() { llvm-objdump -p "$1" | awk '/NEEDED/ { print $2 }' | sort -u; }
missing=$(comm -23 <(symbols "$original") <(symbols "$lib"))
if [ -n "$missing" ]; then
  echo "build-foundation: the new library lacks $(echo "$missing" | wc -l) of the SDK's symbols, such as:" >&2
  echo "$missing" | head -20 >&2
  exit 1
fi
extra=$(comm -13 <(needed "$original") <(needed "$lib"))
if [ -n "$extra" ]; then
  echo "build-foundation: the new library needs libraries the SDK's doesn't: $extra" >&2
  exit 1
fi
mkdir -p "$out"
cp "$lib" "$out/libFoundationEssentials.so.part"
mv "$out/libFoundationEssentials.so.part" "$out/libFoundationEssentials.so"
echo "build-foundation: $out/libFoundationEssentials.so (API $api, $(comm -13 <(symbols "$original") <(symbols "$lib") | wc -l) new symbols)"
