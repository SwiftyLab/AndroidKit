#!/usr/bin/env python3
"""Surveys an iOS app's repository for a port to Android with AndroidKit.

Prints, by top-level folder:
- the Apple frameworks the Swift imports;
- the Objective-C interop objc-migrate rewrites, and what it only reports;
- the Interface Builder documents and resources;
- the third-party dependencies (CocoaPods, Carthage, SwiftPM, vendored binaries).

Reads files only, and changes nothing.
Usage: survey.py <app repository> [--json]
"""
import json
import os
import re
import sys
from collections import Counter, defaultdict

SKIP_DIRS = {".git", ".build", ".swiftpm", "DerivedData", "Pods", "Carthage", "build", "node_modules", ".generated"}

# Imports that are Swift's, Foundation's or the toolchain's, not frameworks AndroidKit provides.
TOOLCHAIN = {"Foundation", "Swift", "Dispatch", "Observation", "Synchronization", "XCTest", "Testing",
             "FoundationNetworking", "FoundationEssentials", "FoundationXML", "RegexBuilder", "Distributed",
             "_Concurrency", "UniformTypeIdentifiers", "CoreGraphics", "QuartzCore", "Darwin", "Glibc"}

# Apple frameworks AndroidKit has a module for (README's modules table, and the ones UIKit brings).
ANDROIDKIT = {"UIKit", "SwiftUI", "Combine", "OSLog", "os", "CryptoKit", "ObjectiveC", "CommonCrypto", "zlib",
              "Compression", "GLKit", "OpenGLES", "CoreText", "CoreData", "LinkPresentation", "CoreLocation",
              "MapKit", "UserNotifications", "UserNotificationsUI", "AppIntents", "Intents", "WidgetKit",
              "CoreSpotlight", "Messages", "Security", "LocalAuthentication", "WebKit", "SafariServices", "PassKit",
              "MessageUI", "StoreKit", "Contacts", "ContactsUI", "EventKit", "EventKitUI", "CoreImage",
              "CoreMedia", "AVFoundation", "AVKit", "Photos", "PhotosUI", "Network", "CoreTelephony",
              "DeviceCheck", "AppTrackingTransparency", "AdSupport", "MetricKit", "DeclaredAgeRange",
              "Accessibility", "UIKitThemes"}

# Swift patterns: objc-migrate rewrites the first group, and reports the second for edits by hand.
MIGRATED = {
    "@objc": re.compile(r"@objc\b(?!Members)"),
    "@objcMembers": re.compile(r"@objcMembers\b"),
    "#selector": re.compile(r"#selector\s*\("),
    "#keyPath": re.compile(r"#keyPath\s*\("),
    "@IBOutlet": re.compile(r"@IBOutlet\b"),
    "@IBAction": re.compile(r"@IBAction\b"),
    "optional requirement": re.compile(r"^\s*@objc\s+optional\b|^\s*optional\s+(func|var)\b", re.M),
    "@objc dynamic": re.compile(r"@objc\s+dynamic\b|dynamic\s+var\b"),
    "canImport(ObjectiveC)": re.compile(r"canImport\s*\(\s*ObjectiveC\s*\)"),
}
BY_HAND = {
    "swizzling": re.compile(r"method_exchangeImplementations|class_replaceMethod|class_addMethod"),
    "runtime introspection": re.compile(r"class_copy(Property|Method|Ivar)List|NSClassFromString|object_getClass"),
    "selector from string": re.compile(r"\bSelector\s*\(\s*\"|NSSelectorFromString"),
    "perform result used": re.compile(r"=\s*[\w.?]*perform\s*\(\s*#selector"),
    "@NSManaged": re.compile(r"@NSManaged\b"),
    "@convention(block)": re.compile(r"@convention\s*\(\s*block\s*\)"),
    "KVO observe": re.compile(r"\.observe\s*\(\s*\\|addObserver\s*\([^)]*forKeyPath"),
}
IMPORT = re.compile(r"^\s*(?:@_?\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:class|struct|enum|protocol|func|var|let|typealias)\s+)?([A-Za-z_][\w]*)", re.M)


def top_folder(root, path):
    rel = os.path.relpath(path, root)
    return rel.split(os.sep, 1)[0] if os.sep in rel else "."


def walk(root):
    for dirpath, dirnames, filenames in os.walk(root):
        keep = []
        for d in dirnames:
            if d in SKIP_DIRS or d.startswith("."):
                continue
            full = os.path.join(dirpath, d)
            ext = os.path.splitext(d)[1]
            # Bundles that are a single resource: count them, don't descend.
            if ext in (".xcassets", ".lproj", ".xcframework", ".framework", ".bundle", ".xcodeproj",
                       ".xcworkspace", ".xcdatamodeld", ".playground"):
                yield full, True
                if ext == ".xcassets":
                    keep.append(d)   # descend, to count vector image sets
                continue
            keep.append(d)
        dirnames[:] = keep
        for f in filenames:
            yield os.path.join(dirpath, f), False


def survey(root):
    imports = defaultdict(Counter)          # folder -> module -> files
    migrated = defaultdict(Counter)
    by_hand = defaultdict(Counter)
    by_hand_sites = defaultdict(list)
    swift_files = Counter()
    resources = defaultdict(Counter)
    vector_sets = Counter()
    binaries = []
    package_files = []

    for path, is_bundle in walk(root):
        folder = top_folder(root, path)
        name = os.path.basename(path)
        ext = os.path.splitext(name)[1]
        if is_bundle:
            if ext in (".xcframework", ".framework"):
                binaries.append(os.path.relpath(path, root))
            elif ext in (".xcassets", ".lproj", ".bundle", ".xcdatamodeld"):
                resources[folder][ext] += 1
            elif ext == ".xcodeproj":
                package_files.append(os.path.relpath(path, root))
            continue
        if name in ("Podfile", "Cartfile", "Package.swift", "Package.resolved") or name.endswith(".podspec"):
            package_files.append(os.path.relpath(path, root))
        if ext in (".storyboard", ".xib", ".xcstrings", ".strings", ".stringsdict", ".ttf", ".otf"):
            resources[folder][ext] += 1
        if name == "Info.plist":
            resources[folder]["Info.plist"] += 1
        if name == "Contents.json" and path.split(os.sep)[-2].endswith(".imageset"):
            folder_files = os.listdir(os.path.dirname(path))
            if any(f.lower().endswith((".pdf", ".svg")) for f in folder_files):
                vector_sets[folder] += 1
        if ext != ".swift":
            continue
        try:
            with open(path, encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except OSError:
            continue
        swift_files[folder] += 1
        for module in set(IMPORT.findall(text)):
            imports[folder][module] += 1
        for key, pattern in MIGRATED.items():
            n = len(pattern.findall(text))
            if n:
                migrated[folder][key] += n
        for key, pattern in BY_HAND.items():
            for match in pattern.finditer(text):
                by_hand[folder][key] += 1
                line = text.count("\n", 0, match.start()) + 1
                by_hand_sites[key].append(f"{os.path.relpath(path, root)}:{line}")

    return {
        "swift_files": dict(swift_files),
        "imports": {f: dict(c) for f, c in imports.items()},
        "objc_migrated": {f: dict(c) for f, c in migrated.items()},
        "objc_by_hand": {f: dict(c) for f, c in by_hand.items()},
        "objc_by_hand_sites": {k: v[:20] for k, v in by_hand_sites.items()},
        "resources": {f: dict(c) for f, c in resources.items()},
        "vector_image_sets": dict(vector_sets),
        "binary_frameworks": sorted(binaries),
        "project_and_package_files": sorted(package_files),
    }


def print_report(result):
    def section(title):
        print(f"\n== {title} ==")

    section("Swift files by folder")
    for folder, n in sorted(result["swift_files"].items(), key=lambda kv: -kv[1]):
        print(f"  {folder}: {n}")

    section("Imports (files that import each module)")
    total = Counter()
    for counts in result["imports"].values():
        total.update(counts)
    apple = {m: n for m, n in total.items() if m in ANDROIDKIT}
    other = {m: n for m, n in total.items() if m not in ANDROIDKIT and m not in TOOLCHAIN}
    print("  AndroidKit products:")
    for m, n in sorted(apple.items(), key=lambda kv: -kv[1]):
        print(f"    {m}: {n}")
    print("  Toolchain modules (no product needed):",
          ", ".join(sorted(m for m in total if m in TOOLCHAIN)) or "none")
    print("  Other modules (the app's own, third-party, or Apple frameworks AndroidKit lacks):")
    for m, n in sorted(other.items(), key=lambda kv: -kv[1]):
        print(f"    {m}: {n}")

    section("Objective-C interop that objc-migrate rewrites")
    total = Counter()
    for counts in result["objc_migrated"].values():
        total.update(counts)
    for k, n in sorted(total.items(), key=lambda kv: -kv[1]):
        print(f"  {k}: {n}")

    section("Objective-C runtime use to fix by hand")
    if not result["objc_by_hand_sites"]:
        print("  none")
    for k, sites in result["objc_by_hand_sites"].items():
        print(f"  {k}:")
        for s in sites:
            print(f"    {s}")

    section("Resources")
    total = Counter()
    for counts in result["resources"].values():
        total.update(counts)
    for k, n in sorted(total.items()):
        print(f"  {k}: {n}")
    if total.get(".xcstrings"):
        print("  ! String catalogs aren't packaged: export them to .strings and .stringsdict.")
    vectors = sum(result["vector_image_sets"].values())
    if vectors:
        print(f"  ! {vectors} image sets are PDF or SVG: rasterize the staged copies to PNG.")

    section("Third-party dependencies")
    for p in result["project_and_package_files"]:
        print(f"  {p}")
    for b in result["binary_frameworks"]:
        print(f"  binary: {b}")
    if not result["project_and_package_files"] and not result["binary_frameworks"]:
        print("  none found")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1 or not os.path.isdir(args[0]):
        sys.exit("usage: survey.py <app repository> [--json]")
    result = survey(os.path.abspath(args[0]))
    if "--json" in sys.argv:
        json.dump(result, sys.stdout, indent=2, sort_keys=True)
        print()
    else:
        print_report(result)


if __name__ == "__main__":
    main()
